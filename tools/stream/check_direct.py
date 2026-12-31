"""Verify manual signaling using the actual player ZIP and local Godot guests."""
import argparse
import asyncio
import base64
import gzip
import json
from zipfile import ZipFile

from aiohttp import ClientSession
from playwright.async_api import async_playwright

from check_room import STATS, TURN, confirm_id
from direct import decode_request
from package_player import PACKAGE, build
from start import OUT, run


async def check(room):
    work = PACKAGE.parent
    with ZipFile(PACKAGE) as package:
        package.extract("player.html", work)
    player = work / "player.html"
    auth = {"Authorization": "Bearer " + room.admin}
    async with ClientSession(base_url=room.origin) as api, async_playwright() as pw:
        async def accept(code, seat=1):
            return await api.post("/control", headers=auth, json=dict(action="accept", seat=seat, request=code))
        assert (await api.post("/offer", json={})).status == 404
        assert (await api.get("/play")).status == 404
        assert (await api.post("/control", json={})).status == 403
        assert (await accept("HYM1.invalid")).status == 400
        assert (await accept("HYM1." + base64.urlsafe_b64encode(gzip.compress(b"A"*40000)).decode().rstrip("="))).status == 400
        browser = await pw.chromium.launch(channel="chrome", args=["--disable-renderer-backgrounding",
            "--disable-background-timer-throttling", "--disable-backgrounding-occluded-windows"])
        admin = await browser.new_page()
        await admin.goto(room.origin + "/host#" + room.admin)
        await admin.wait_for_selector("#p1 .request")
        await admin.screenshot(path=work / "host.png")
        players = [await browser.new_page() for _ in room.seats]
        pages = list(zip(room.seats, players))
        for i, page in pages:
            await page.goto(player.as_uri())
            if i == 1:
                await page.screenshot(path=work / "entrance.png")
            await page.click("#join")

        requests, answers = [], []
        for i, page in pages:
            await page.wait_for_selector("#requestCode", timeout=18000)
            request = await page.input_value("#requestCode")
            _, offer = decode_request(request)
            assert "a=end-of-candidates" not in offer
            print("Request", i, len(request), "chars, public candidate", "a=candidate:" in offer)
            if i == 1:
                expired = json.loads(gzip.decompress(base64.urlsafe_b64decode(request[5:]+"===")))
                expired["created"] -= 400000
                raw = gzip.compress(json.dumps(expired).encode())
                assert (await accept("HYM1." + base64.urlsafe_b64encode(raw).decode().rstrip("="))).status == 400
            requests.append(request)
            await admin.fill(f"#p{i} .request", request)
            await admin.click(f"#p{i} .accept")
        for i, page in pages:
            await admin.wait_for_selector(f"#p{i} .reply", timeout=23000)
            code = await admin.input_value(f"#p{i} .reply")
            assert code.startswith("HYM2.")
            answers.append(code)
            print("Answer", i, len(code), "chars")
        await players[0].fill("#replyCode", answers[1])
        await players[0].click("#applyReply")
        await players[0].wait_for_function("document.querySelector('#status').textContent.includes('不匹配')")
        # Longer than the regular localhost handshake deadline.
        await asyncio.sleep(23)
        for i, page in pages:
            await page.fill("#replyCode", answers[i - 1])
            await page.click("#applyReply")
        await asyncio.gather(*(confirm_id(page, i) for i, page in pages))
        for i, page in pages:
            await page.wait_for_function("document.querySelector('video').videoWidth === 1280")
            assert await page.inner_text("#seat") == f"P{i}"
            for _ in range(3):
                await page.keyboard.press("1")
                await asyncio.sleep(.2)
        await asyncio.sleep(2)
        for i, page in pages:
            stats = await page.evaluate(STATS)
            assert stats["height"] == 720 and stats["energy"] > 0 and stats["frames"] > 20, stats
            assert room.seats[i].inputs > 5
            print("P", i, stats["frames"], "frames and audio received")
            await page.screenshot(path=work / f"P{i}.png")
        await admin.screenshot(path=work / "connected.png")
        turns = await asyncio.gather(*(page.evaluate(TURN, 490 if i == 1 else 0) for i, page in pages))
        print("Turn detection", turns)
        assert turns[0] and not any(turns[1:])
        for action in ("revoke", "renew"):
            assert (await api.post("/control", headers=auth, json=dict(action=action, seat=1))).status == 200
        await players[0].wait_for_selector("#join", state="visible")
        assert (await accept(requests[0])).status == 409
        assert await players[1].is_visible("#screen")
        await browser.close()
        for name in ["host"] + [f"P{i}" for i in room.seats]:
            assert "ERROR:" not in (OUT / (name + ".stdout")).read_text("utf8", errors="replace")
        print("PASS manual pairing, seat isolation, revoke, expiry, replay, audio and video")


async def browser_test(room):
    await asyncio.to_thread(asyncio.run, check(room))


if __name__ == "__main__":
    build()
    parser = argparse.ArgumentParser()
    parser.add_argument("--players", type=int, choices=[2, 3, 4], default=2)
    parser.set_defaults(direct=True, play=False, auto=True, minutes=5, port=8788)
    asyncio.run(run(parser.parse_args(), browser_test), loop_factory=asyncio.SelectorEventLoop)

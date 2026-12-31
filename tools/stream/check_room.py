"""Real Chrome and Godot smoke test. Run with the stream venv and Playwright."""
import argparse
import asyncio
import json
import time

from aiohttp import ClientSession
from playwright.async_api import async_playwright

from start import OUT, run
from room import valid_identity, valid_input

# Observe the first large scene change after a camera turn through the real
# input channel. Use a strip under the scoreboard, away from the local HUD.
TURN = """async dx => {
 const c = document.createElement("canvas");
 c.width = 64; c.height = 12;
 const ctx = c.getContext("2d", {willReadFrequently:true});
 const read = () => {
   ctx.drawImage(video,0,85,1280,240,0,0,64,12);
   return ctx.getImageData(0,0,64,12).data;
 };
 const before = read();
 const started = performance.now();
 if(dx) channel.send(JSON.stringify({keys:[],buttons:0,bits:0,pad:[0,0,0,0],dx,dy:0}));
 return new Promise(resolve => {
   const sample = () => {
     const now = read(), elapsed = performance.now() - started;
     const diff = now.reduce((sum, value, i) => sum + Math.abs(value-before[i]), 0) / now.length;
     if(diff > 15) resolve(Math.round(elapsed));
     else if(elapsed > 1200) resolve(null);
     else video.requestVideoFrameCallback(sample);
   };
   video.requestVideoFrameCallback(sample);
 });
}"""

STATS = """async () => {
 const list = [...(await pc.getStats()).values()];
 const inbound = kind => list.find(s => s.type === "inbound-rtp" && s.kind === kind);
 const v = inbound("video"), a = inbound("audio");
 return {width:v.frameWidth,height:v.frameHeight,frames:v.framesDecoded,bytes:v.bytesReceived+a.bytesReceived,
         audio:a.packetsReceived, energy:a.totalAudioEnergy, dropped:v.framesDropped,
         jitterDelay:v.jitterBufferDelay, emitted:v.jitterBufferEmittedCount,
         rtt:list.find(x => x.type==="candidate-pair" && x.state==="succeeded")?.currentRoundTripTime};
}"""


async def confirm_id(page, number):
    await page.wait_for_selector("#identity")
    assert await page.input_value("#playerId") == f"玩家{number}"
    assert await page.is_hidden("#stage")
    if number == 1:
        for invalid in ("　 ", "12345678901", "A\u200b"):
            await page.fill("#playerId", invalid)
            await page.click("#confirmId")
            assert await page.is_visible("#identity") and await page.is_hidden("#stage")
        await page.fill("#playerId", "  猫队长  ")
    await page.click("#confirmId")


async def check(room):
    assert valid_identity({"player_id": "玩家1"})
    for invalid in ("", " ", 12, "A\u200b", "01234567890", "\u0301"):
        assert not valid_identity({"player_id": invalid})
    assert not valid_identity({"player_id": "玩家1", "seat": 2})
    state = dict(keys=["KeyW"], dx=0, dy=0, pad=[0] * 4, buttons=0, bits=0)
    assert valid_input(state)
    for extra in (dict(stream=True), dict(keys=["F8"]), dict(keys=[{}]), dict(bits=-1), dict(pad=[9]*4),
                  dict(dx=float("nan")), dict(buttons=256), dict(seat=3)):
        assert not valid_input(state | extra)

    async with ClientSession(base_url=room.origin) as client, async_playwright() as pw:
        first = next(iter(room.seats.values()))
        auth = {"Authorization": "Bearer " + room.admin}
        assert (await client.post("/control", json={})).status == 403
        assert (await client.post("/offer", json={"token": "wrong"})).status == 403
        assert (await client.get("/play", headers={"Origin": "https://example.org"})).status == 403
        assert (await client.get("/HeadsOffParty.pck")).status == 404
        assert (await client.get("/project.godot")).status == 404
        admin = await (await client.post("/control", headers=auth, json={})).json()
        assert len(admin["seats"]) == len(room.seats)
        browser = await pw.chromium.launch(channel="chrome", args=["--disable-background-timer-throttling",
            "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows"])
        pages = []

        async def join(seat):
            p = await browser.new_page(viewport={"width": 1280, "height": 800})
            p.on("pageerror", lambda e: print("Page error", e))
            await p.goto(room.origin + "/play#" + seat.token)
            if seat == first:
                await p.screenshot(path=OUT / "gate.png")
            await p.click("#join")
            try:
                await confirm_id(p, seat.number)
                await p.wait_for_function("document.querySelector('video').videoWidth === 1280", timeout=30000)
            except Exception:
                print(seat.number, await p.inner_text("body"))
                raise
            assert await p.inner_text("#seat") == f"P{seat.number}"
            return p

        pages = await asyncio.gather(*(join(s) for s in room.seats.values()))
        assert (await client.post("/offer", json={"token": first.token})).status == 409
        print("Connected", list(room.seats), flush=True)
        for _ in range(600):
            if "playing seats" in (OUT / "host.stdout").read_text("utf8", errors="replace"):
                break
            await asyncio.sleep(.1)
        else:
            raise AssertionError("Host did not enter the match")
        await asyncio.sleep(1)
        for n in range(3):
            await asyncio.gather(*(p.keyboard.press(str(1 + i % 3)) for i, p in enumerate(pages)))
            await asyncio.sleep(.45)
        await pages[0].click("#screen")
        await pages[0].mouse.move(650, 350)
        await pages[0].mouse.move(815, 360, steps=8)
        await pages[0].keyboard.down("w")
        await asyncio.sleep(1)
        await pages[0].keyboard.up("w")
        for i, p in zip(room.seats, pages):
            await p.screenshot(path=OUT / f"P{i}.png")
        await asyncio.sleep(4)
        turns = []
        for index in range(len(pages)):
            turns.append(await asyncio.gather(*(p.evaluate(TURN, 490 if i == index else 0)
                                                for i, p in enumerate(pages))))
        print("turn to visible frame (ms)", turns, flush=True)
        simultaneous = await asyncio.gather(*(p.evaluate(TURN, -490) for p in pages))
        print("all turn (ms)", simultaneous, flush=True)
        panel = await browser.new_page(viewport={"width": 1220, "height": 740})
        await panel.goto(room.origin + "/host#" + room.admin)
        await panel.wait_for_selector("#seats .live")
        await panel.screenshot(path=OUT / "host.png")
        # Keep every camera moving during the bitrate sample.
        await asyncio.gather(*(p.evaluate("""() => {
            window.motion = setInterval(() => { dx += 9; }, 16);
        }""") for p in pages))
        start = time.monotonic()
        before = await asyncio.gather(*(p.evaluate(STATS) for p in pages))
        samples = []
        for _ in range(6):
            await asyncio.sleep(2)
            sample = [(s.fps, s.rate, s.inputs) for s in room.seats.values()]
            print("send fps/Mbps/inputs", sample, flush=True)
            samples.append(sample)
        after = await asyncio.gather(*(p.evaluate(STATS) for p in pages))
        elapsed = time.monotonic() - start
        await asyncio.gather(*(p.evaluate("clearInterval(window.motion)") for p in pages))
        report = []
        for i, a, b in zip(room.seats, before, after):
            report.append(dict(seat=i, fps=round((b["frames"]-a["frames"])/elapsed, 1),
                               mbps=round(8*(b["bytes"]-a["bytes"])/elapsed/1e6, 2),
                               audio=b["audio"]-a["audio"], energy=b["energy"], rtt=b["rtt"],
                               dropped=b["dropped"]-a["dropped"],
                               jitter_ms=round(1000*(b["jitterDelay"]-a["jitterDelay"])/max(1,b["emitted"]-a["emitted"]), 1)))
        print(report, flush=True)
        (OUT / "measure.json").write_text(json.dumps(dict(seconds=elapsed, stats=report, send=samples,
                                          turns=turns, simultaneous=simultaneous), indent=2), "ascii")
        for b, stats in zip(after, report):
            assert (b["width"], b["height"]) == (1280, 720)
            assert stats["fps"] > 0 and stats["audio"] > 0 and stats["energy"] > 0
        assert all(s.inputs > 10 for s in room.seats.values())
        old, mark = first.token, first.mark
        for action in ("revoke", "renew"):
            response = await client.post("/control", headers=auth, json=dict(action=action, seat=first.number))
            assert response.status == 200
            assert (await client.post("/offer", json={"token": old})).status == 403
        assert first.mark != mark
        await pages[0].wait_for_selector("#join", state="visible", timeout=10000)
        replacement = await join(first)
        await replacement.click("#leave")
        await asyncio.sleep(1)
        assert first.pc is None
        room.expires = time.monotonic() - 1
        assert (await client.post("/offer", json={"token": first.token})).status == 403
        await browser.close()
        for name in ["host"] + [f"P{i}" for i in room.seats]:
            log = (OUT / (name + ".stdout")).read_text("utf8", errors="replace")
            assert "ERROR:" not in log, log[-1500:]
        print("PASS WebRTC, audio, input, access, revoke, renew, disconnect, expiry")


async def browser_test(room):
    # Playwright's subprocess needs a Proactor loop, unlike the UDP service.
    await asyncio.to_thread(asyncio.run, check(room))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--players", type=int, default=4)
    parser.add_argument("--play", action="store_true")
    parser.set_defaults(auto=True, minutes=5, port=8788)
    asyncio.run(run(parser.parse_args(), browser_test), loop_factory=asyncio.SelectorEventLoop)

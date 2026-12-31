"""Local-only WebRTC signaling and private, time-limited browser seats."""
import asyncio
import json
import secrets
import socket
import time
import unicodedata
from pathlib import Path

from aiohttp import web
from aiortc import RTCConfiguration, RTCIceServer, RTCPeerConnection, RTCRtpSender, RTCSessionDescription

from direct import STUN, REPLY_SECONDS, decode_request, encode_answer
from media_stream import Audio, Video, receive, send

PAGES = Path(__file__).parent
H264 = [c for c in RTCRtpSender.getCapabilities("video").codecs if c.mimeType == "video/H264"]
KEYS = {"Key" + k for k in "WASDRCEQF"} | {"Space", "Digit1", "Digit2", "Digit3"}


def valid_identity(data):
    if not isinstance(data, dict) or data.keys() != {"player_id"}:
        return False
    name = data["player_id"]
    return (isinstance(name, str) and 1 <= len(name) <= 10 and name == name.strip()
            and all(unicodedata.category(c) not in {"Zl", "Zp"} and not unicodedata.category(c).startswith("C") for c in name)
            and any(unicodedata.category(c)[0] in "LNPS" for c in name))


def valid_input(data):
    if not isinstance(data, dict) or data.keys() != {"keys", "buttons", "dx", "dy", "pad", "bits"}:
        return False
    keys, pad = data["keys"], data["pad"]
    return (isinstance(keys, list) and len(keys) <= len(KEYS)
            and all(isinstance(k, str) and k in KEYS for k in keys)
            and type(data["buttons"]) is int and 0 <= data["buttons"] <= 31
            and type(data["bits"]) is int and 0 <= data["bits"] <= 65535
            and isinstance(pad, list) and len(pad) == 4
            and all(type(v) in (int, float) and -1 <= v <= 1 for v in pad)
            and all(type(data[k]) in (int, float) and abs(data[k]) <= 8192 for k in ("dx", "dy")))


class Seat:
    def __init__(self, number):
        self.number = number
        self.token = secrets.token_urlsafe(32)
        self.mark = secrets.token_hex(3).upper()
        self.disconnected = asyncio.Event()
        self.sock = self.pc = self.video = self.audio = None
        self.fps = self.rate = self.inputs = 0

    async def attach(self, listener):
        loop = asyncio.get_running_loop()
        self.sock, _ = await asyncio.wait_for(loop.sock_accept(listener), 40)
        self.sock.settimeout(None)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.receiver = asyncio.create_task(asyncio.to_thread(receive, self.sock, loop, self))

    async def release(self, pc):
        if pc is None or pc is not self.pc:
            return
        self.pc = self.video = self.audio = None
        self.fps = self.rate = 0
        if not self.disconnected.is_set():
            try:
                send(self.sock, {"stream": False})
            except OSError:
                self.disconnected.set()
        await pc.close()

    async def close(self):
        await self.release(self.pc)
        if self.sock:
            try:
                self.sock.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            self.sock.close()
            await self.receiver

    async def monitor(self, pc, timeout):
        start = last = time.monotonic()
        previous_bytes = previous_frames = 0
        while self.pc is pc:
            await asyncio.sleep(2)
            stats = (await pc.getStats()).values()
            if self.pc is not pc:
                return
            now = time.monotonic()
            if pc.connectionState != "connected" and now - start > timeout:
                await self.release(pc)
                return
            total = sum(s.bytesSent for s in stats if s.type == "transport")
            self.rate = round(8 * (total - previous_bytes) / (now - last) / 1e6, 2)
            self.fps = round((self.video.count - previous_frames) / (now - last), 1)
            previous_frames, previous_bytes, last = self.video.count, total, now
            # Browser RTCP reports fractionLost in units of 1/256. Step down
            # quickly on sustained loss and recover only after a clean interval.
            for s in stats:
                if s.type == "remote-inbound-rtp" and s.kind == "video":
                    if s.fractionLost >= 8:
                        self.video.mbps = max(3, self.video.mbps - 2)
                        start = now
                    elif s.fractionLost == 0 and now - start > 10:
                        self.video.mbps = min(8, self.video.mbps + 1)
                        start = now

    async def accept(self, sdp, direct=False):
        servers = [RTCIceServer(urls=STUN)] if direct else []
        pc = self.pc = RTCPeerConnection(RTCConfiguration(iceServers=servers))
        self.video, self.audio = Video(), Audio()
        channel = None

        @pc.on("connectionstatechange")
        async def state():
            if self.pc is not pc:
                return
            if pc.connectionState in ("failed", "closed"):
                await self.release(pc)

        @pc.on("datachannel")
        def on_channel(dc):
            nonlocal channel
            if channel or dc.label != "input":
                dc.close()
                return
            channel = dc
            dc.on("close", lambda: asyncio.create_task(self.release(pc)))
            window, count = time.monotonic(), 0
            confirmed = False

            @dc.on("message")
            def input_message(msg):
                nonlocal window, count, confirmed
                if self.pc is not pc or not isinstance(msg, str) or len(msg) > 1024:
                    return
                now = time.monotonic()
                if now - window >= 1:
                    window, count = now, 0
                count += 1
                if count > 180:
                    return
                try:
                    data = json.loads(msg)
                    if not confirmed and valid_identity(data):
                        send(self.sock, {"stream": True, "mark": self.mark, "player_id": data["player_id"]})
                        confirmed = True
                    elif confirmed and valid_input(data):
                        send(self.sock, data)
                        self.inputs += 1
                except (ValueError, RecursionError):
                    pass
                except OSError:
                    self.disconnected.set()

        try:
            async with asyncio.timeout(15 if direct else 10):
                pc.addTransceiver(self.video, direction="sendonly").setCodecPreferences(H264)
                pc.addTransceiver(self.audio, direction="sendonly")
                await pc.setRemoteDescription(RTCSessionDescription(sdp=sdp, type="offer"))
                tracks = pc.getTransceivers()
                if sorted(t.kind for t in tracks) != ["audio", "video"] or pc.sctp is None:
                    raise ValueError("Unexpected tracks")
                await pc.setLocalDescription(await pc.createAnswer())
                if self.pc is not pc:
                    raise ValueError("Seat revoked")
                self.monitor_task = asyncio.create_task(self.monitor(pc, REPLY_SECONDS if direct else 20))
                return pc.localDescription.sdp
        except BaseException:
            await self.release(pc)
            raise


class Room:
    def __init__(self, numbers, port, minutes, direct=False):
        self.direct = direct
        self.used_requests = set()
        self.seats = {i: Seat(i) for i in numbers}
        self.origin = f"http://127.0.0.1:{port}"
        self.admin = secrets.token_urlsafe(32)
        self.expires = time.monotonic() + 60 * minutes
        self.stop = asyncio.Event()

    def application(self):
        @web.middleware
        async def local_only(request, handler):
            if "http://" + request.host != self.origin or request.headers.get("Origin", self.origin) != self.origin:
                raise web.HTTPForbidden()
            response = await handler(request)
            response.headers.update({"Cache-Control": "no-store", "Referrer-Policy": "no-referrer",
                                     "X-Frame-Options": "DENY", "X-Content-Type-Options": "nosniff"})
            return response

        app = web.Application(middlewares=[local_only], client_max_size=65536)
        for page in (("host",) if self.direct else ("play", "host")):
            content = (PAGES / ("player.html" if page == "play" else "host.html")).read_text("utf-8")
            async def html(request, body=content):
                return web.Response(text=body, content_type="text/html")
            app.router.add_get("/" + page, html)
        if not self.direct:
            app.router.add_post("/offer", self.offer)
        app.router.add_post("/control", self.control)
        return app

    async def offer(self, request):
        try:
            data = await request.json()
        except (ValueError, web.HTTPBadRequest):
            data = None
        if not isinstance(data, dict) or not data.get("token") or self.stop.is_set() or time.monotonic() >= self.expires:
            return web.json_response({"error": "邀请无效或已过期"}, status=403)
        seat = next((s for s in self.seats.values() if s.token == data["token"]), None)
        if not seat:
            return web.json_response({"error": "邀请无效或已撤销"}, status=403)
        if seat.pc:
            return web.json_response({"error": "该席位已连接，请先退出原页面"}, status=409)
        if data.get("type") != "offer" or not isinstance(data.get("sdp"), str):
            return web.json_response({"error": "浏览器请求格式错误"}, status=400)
        try:
            answer = await seat.accept(data["sdp"])
            return web.json_response({"seat": seat.number, "type": "answer", "sdp": answer})
        except Exception:
            return web.json_response({"error": "无法协商音视频，请使用新版 Chrome 或 Edge"}, status=400)

    async def direct_answer(self, data):
        seat = self.seats.get(data.get("seat"))
        if self.stop.is_set() or time.monotonic() >= self.expires or not seat or not seat.token:
            return web.json_response({"error": "房间已结束或席位已撤销"}, status=403)
        if seat.pc:
            return web.json_response({"error": "席位正在连接或使用中，请先撤销再重新签发"}, status=409)
        try:
            key, offer = decode_request(data.get("request"))
        except ValueError as exc:
            return web.json_response({"error": str(exc)}, status=400)
        if key in self.used_requests:
            return web.json_response({"error": "请求码已使用，请让玩家重新生成"}, status=409)
        self.used_requests.add(key)
        try:
            answer = await seat.accept(offer, direct=True)
        except Exception:
            return web.json_response({"error": "无法生成回复，请检查网络并让玩家重新生成请求码"}, status=400)
        return web.json_response(encode_answer(key, seat.number, answer))

    async def control(self, request):
        if request.headers.get("Authorization") != "Bearer " + self.admin:
            raise web.HTTPForbidden()
        data = await request.json()
        if self.direct and data.get("action") == "accept":
            return await self.direct_answer(data)
        if data.get("action") == "stop":
            self.stop.set()
        elif data.get("action") in ("revoke", "renew"):
            s = self.seats.get(data.get("seat"))
            if not s:
                raise web.HTTPBadRequest()
            s.token = secrets.token_urlsafe(32) if data["action"] == "renew" else None
            if s.token:
                s.mark = secrets.token_hex(3).upper()
            await s.release(s.pc)
        return web.json_response({
            "direct": self.direct,
            "remaining": max(0, int(self.expires - time.monotonic())),
            "seats": [{"seat": s.number, "mark": s.mark, "token": bool(s.token) if self.direct else s.token,
                       "fps": s.fps, "rate": s.rate,
                       "state": s.pc.connectionState if s.pc else "idle"} for s in self.seats.values()]
        })

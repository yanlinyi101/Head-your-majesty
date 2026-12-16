"""One Godot window -> one browser. Never capture the Windows desktop or system audio."""
import asyncio
import json
import socket
import struct
import time
from fractions import Fraction

import av
from aiortc import AudioStreamTrack, VideoStreamTrack
from aiortc.mediastreams import MediaStreamError

WIDTH, HEIGHT = 1280, 720
CLOCK = Fraction(1, 90000)


def nvenc(mbps):
    codec = av.CodecContext.create("h264_nvenc", "w")
    codec.width, codec.height = WIDTH, HEIGHT
    codec.pix_fmt = "nv12"
    codec.time_base = CLOCK
    codec.framerate = Fraction(60)
    codec.bit_rate = mbps * 1_000_000
    codec.max_b_frames = 0
    codec.gop_size = 60
    codec.options = {
        "preset": "p2", "tune": "ull", "profile": "baseline", "rc": "vbr",
        "zerolatency": "1", "delay": "0", "maxrate": f"{mbps}M", "bufsize": "500k",
    }
    codec.open()
    return codec


class Video(VideoStreamTrack):
    def __init__(self):
        super().__init__()
        self.frames = asyncio.Queue(1)
        self.count = 0
        self.mbps = 8
        self.codec = None
        self.started = time.monotonic()

    def submit(self, frame):
        # Drop stale images instead of building a queue behind a slow encoder.
        if self.frames.full():
            self.frames.get_nowait()
        frame.pts = int((time.monotonic() - self.started) * 90000)
        frame.time_base = CLOCK
        self.frames.put_nowait(frame)

    def encode(self, frame):
        if self.codec is None or self.codec.bit_rate != self.mbps * 1_000_000:
            self.codec = nvenc(self.mbps)
        return self.codec.encode(frame.reformat(format="nv12"))

    async def recv(self):
        while self.readyState == "live":
            frame = await self.frames.get()
            packets = await asyncio.to_thread(self.encode, frame)
            if packets:
                self.count += 1
                return packets[0]
        raise MediaStreamError


class Audio(AudioStreamTrack):
    def __init__(self):
        super().__init__()
        self.resampler = av.AudioResampler(format="s16", layout="stereo", rate=48000, frame_size=960)
        self.frames = asyncio.Queue(3)
        self.started = None
        self.samples = 0

    def submit(self, data):
        frame = av.AudioFrame(format="flt", layout="stereo", samples=len(data) // 8)
        frame.sample_rate = 44100
        frame.planes[0].update(data)
        for pcm in self.resampler.resample(frame):
            if self.frames.full():
                self.frames.get_nowait()
            self.frames.put_nowait(pcm)

    async def recv(self):
        # Godot can stall during a scene change. Keep the Opus clock running
        # so the browser doesn't delay video to match missing audio samples.
        if self.started is None:
            self.started = time.monotonic()
        due = self.started + self.samples / 48000
        await asyncio.sleep(max(0, due - time.monotonic()))
        if self.frames.empty():
            pcm = av.AudioFrame(format="s16", layout="stereo", samples=960)
            pcm.sample_rate = 48000
            pcm.planes[0].update(bytes(3840))
        else:
            pcm = self.frames.get_nowait()
        pcm.pts = self.samples
        pcm.time_base = Fraction(1, 48000)
        self.samples += pcm.samples
        return pcm


def read_exact(sock, buffer):
    view = memoryview(buffer).cast("B")
    while view:
        n = sock.recv_into(view)
        if not n:
            raise EOFError
        view = view[n:]


def receive(sock, loop, room_seat):
    # Read directly into a PyAV frame on a dedicated thread. Four RGB streams
    # at 60 Hz would otherwise copy >600 MB/s through the signaling event loop.
    header = bytearray(5)
    try:
        while True:
            read_exact(sock, header)
            kind, size = struct.unpack("<BI", header)
            if kind == 1 and size == WIDTH * HEIGHT * 3:
                frame = av.VideoFrame(WIDTH, HEIGHT, "rgb24")
                read_exact(sock, frame.planes[0])
                if room_seat.video:
                    loop.call_soon_threadsafe(room_seat.video.submit, frame)
            elif kind == 2 and 0 < size <= 44100 * 8 and size % 8 == 0:
                data = bytearray(size)
                read_exact(sock, data)
                if room_seat.audio:
                    loop.call_soon_threadsafe(room_seat.audio.submit, data)
            else:
                raise ValueError(f"Invalid Godot frame {kind}, {size}")
    except (OSError, EOFError):
        pass
    finally:
        loop.call_soon_threadsafe(room_seat.disconnected.set)


def send(sock, payload):
    sock.sendall(json.dumps(payload, separators=(",", ":"), allow_nan=False).encode() + b"\n")


def listen():
    sock = socket.socket()
    sock.bind(("127.0.0.1", 0))
    sock.listen(1)
    sock.setblocking(False)
    return sock

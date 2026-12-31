"""Start the local game host, Godot guests, and browser room as one unit."""
import argparse
import asyncio
import shutil
import subprocess
import time
import webbrowser
from pathlib import Path

from aiohttp import web

from media_stream import listen, nvenc
from room import Room

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "artifacts" / "stream-local"


class Games:
    def __init__(self):
        self.processes = {}
        self.engine = shutil.which("Godot_v4.6.2-stable_win64.exe")
        if not self.engine:
            raise RuntimeError("请先将 Godot 4.6.2 的 Windows 可执行文件目录加入 PATH。")

    def launch(self, name, flags, args):
        cmd = [self.engine, "--path", str(ROOT), "--resolution", "1280x720", "--disable-vsync",
               "--max-fps", "60", "--log-file", str(OUT / (name + ".log")), *flags, "--", *args]
        with (OUT / (name + ".stdout")).open("wb") as log:
            self.processes[name] = subprocess.Popen(cmd, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                                    creationflags=subprocess.CREATE_NO_WINDOW)

    def ended(self):
        return next((role for role, p in self.processes.items() if p.poll() is not None), None)

    async def start(self, room, play, auto):
        OUT.mkdir(parents=True, exist_ok=True)
        args = [f"--stream-{'play' if play else 'host'}={len(room.seats)}"]
        if auto:
            args.append("--stream-auto")
            if play:
                args.append("--stream-test-id=玩家1")
        self.launch("host", ["--position", "32,48"] if not auto else ["--position", "31000,0", "--audio-driver", "Dummy"], args)
        for _ in range(300):
            if b"room opened" in (OUT / "host.stdout").read_bytes():
                break
            if self.ended():
                raise RuntimeError("房主启动失败，请查看 host.stdout，检查 UDP 27615 是否已占用。")
            await asyncio.sleep(.1)
        else:
            raise TimeoutError("房主启动超时，请查看 host.stdout。")
        listeners = []
        try:
            for seat in room.seats.values():
                sock = listen()
                listeners.append(sock)
                self.launch(f"P{seat.number}", ["--audio-driver", "Dummy", "--position", "31000,0"],
                            [f"--stream-guest={seat.number}", f"--stream-port={sock.getsockname()[1]}",
                             f"--stream-mark={seat.mark}"])
            await asyncio.gather(*(s.attach(sock) for s, sock in zip(room.seats.values(), listeners)))
        finally:
            for sock in listeners:
                sock.close()

    def shutdown(self):
        for p in self.processes.values():
            if p.poll() is None:
                p.terminate()
            p.wait(5)


async def run(args, test=None):
    nvenc(8)  # Fail before launching any game process if the encoder is unavailable.
    first = 2 if args.play else 1
    room = Room(range(first, first + args.players), args.port, args.minutes, getattr(args, "direct", False))
    games = Games()
    runner = web.AppRunner(room.application(), access_log=None)
    await runner.setup()
    try:
        await web.TCPSite(runner, "127.0.0.1", args.port).start()
        print("正在启动本地房间…", flush=True)
        await games.start(room, args.play, args.auto)
        admin = f"{room.origin}/host#{room.admin}"
        if test is not None:
            await test(room)
            return
        print("仅限房主使用，请勿转发管理地址", admin, flush=True)
        print("请先在管理页确认玩家连接，再回到游戏窗口开始比赛。按 Ctrl+C 结束。", flush=True)
        webbrowser.open(admin)
        while not room.stop.is_set() and time.monotonic() < room.expires:
            ended = games.ended()
            if ended or any(s.disconnected.is_set() for s in room.seats.values()):
                print("游戏进程已退出或断开", ended or "", OUT)
                break
            await asyncio.sleep(.25)
    finally:
        room.stop.set()
        await runner.cleanup()
        games.shutdown()
        await asyncio.wait_for(asyncio.gather(*(seat.close() for seat in room.seats.values())), 6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--players", choices=range(1, 5), type=int, help="浏览器席位数")
    parser.add_argument("--direct", action="store_true", help="玩家用本地播放器交换请求码和回复码")
    parser.add_argument("--play", action="store_true", help="房主使用本机键鼠参加，占用 P1")
    parser.add_argument("--minutes", type=int, default=120, choices=range(1, 481), metavar="1-480")
    parser.add_argument("--port", type=int, default=8787)
    options = parser.parse_args()
    if options.direct and options.players is None:
        print("私有直连 · 仅接受可信玩家。双方将通过 Cloudflare STUN 查询网络地址，并向彼此透露连接地址。")
        options.play = options.play or input("房主参加对战？输入 Y 参战，直接回车观战  ").strip().lower() == "y"
        limit = 3 if options.play else 4
        while True:
            count = input(f"受邀玩家人数 1–{limit}，直接回车选 1 人  ").strip() or "1"
            if count in [str(i) for i in range(1, limit + 1)]:
                options.players = int(count)
                break
    options.players = options.players or 4
    if options.play and options.players > 3:
        parser.error("房主参战时最多可再开 3 个浏览器席位")
    options.auto = False
    try:
        # Windows Proactor can miss UDP connection_lost while closing ICE
        # transports with queued sends. This service only needs socket I/O.
        asyncio.run(run(options), loop_factory=asyncio.SelectorEventLoop)
    except KeyboardInterrupt:
        pass

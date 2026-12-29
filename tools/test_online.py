"""Drive real Godot processes on loopback. No Steam account or test keys required."""
import argparse
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import time

root = Path(__file__).resolve().parents[1]
version = re.search(r'^config/version="([0-9.]+)"$', (root / "project.godot").read_text("utf-8"), re.M)[1]
build = root / "artifacts" / f"steam-playtest-{version}"
parser = argparse.ArgumentParser()
parser.add_argument("--players", type=int, choices=(2, 4, 6), default=2)
parser.add_argument("--team-size", type=int, choices=(1, 2, 3))
parser.add_argument("--graphics", action="store_true")
parser.add_argument("--pack", type=Path, nargs="?", const=build / "windows" / "HeadsOffParty.pck",
                    help="Load a specific Windows PCK (default: current project version)")
parser.add_argument("--impaired", action="store_true", help="Delay host messages 80 ms and discard every fourth world update")
args = parser.parse_args()
team_size = args.team_size or (3 if args.players == 6 else 2)
if args.players > 2 * team_size:
    parser.error("The selected team size cannot seat all players")
if args.pack:
    pack = args.pack.resolve()
    if not pack.is_file():
        parser.error(f"Missing PCK: {pack}")
    with pack.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    output = build / f"online-{digest[:12]}"
    project = ["--main-pack", str(pack)]
    print(f"PCK={pack} SHA256={digest}", flush=True)
else:
    output = build / "online-source"
    project = ["--path", str(root)]
output.mkdir(parents=True, exist_ok=True)
print(f"Logs: {output}", flush=True)
engine = shutil.which("Godot_v4.6.2-stable_win64_console.exe") or shutil.which("godot")
processes = {}


def start(role):
    log = output / f"{prefix}-{role}.log"
    flags = ["--resolution", "1280x720"] if args.graphics and role in ("host", "player1") else ["--headless"]
    cmd = [engine, *flags, *project, "--max-fps", "60", "--log-file", str(log),
           "--script", str(root / "tests" / "test_online_match.gd"), "--", role, str(args.players),
           f"--team-size={team_size}", f"--capture-dir={output}"]
    if args.impaired:
        cmd.append("impaired")
    with log.with_suffix(".stdout").open("wb") as stream:
        processes[role] = subprocess.Popen(cmd, cwd=root, stdout=stream, stderr=subprocess.STDOUT)


def read(role):
    return (output / f"{prefix}-{role}.stdout").read_text("utf-8", errors="replace")


def wait_for(role, marker):
    limit = time.monotonic() + 35
    while marker not in read(role):
        if time.monotonic() > limit or processes[role].poll() is not None:
            raise RuntimeError(f"{role} did not report {marker}")
        time.sleep(0.04)


prefix = f"{args.players}-{team_size}v{team_size}" + ("-impaired" if args.impaired else "")
try:
    start("host")
    wait_for("host", "ROOM READY")
    start("old")
    wait_for("old", "ONLINE PASS")
    for index in range(1, args.players):
        start(f"player{index}")
    if args.players == 2 * team_size:
        wait_for("host", "FULL ROOM")
        start("full")
    wait_for("host", "PLAYING NOW")
    start("late")
    if args.players >= 4:
        wait_for("host", "VACANCY")
        start("rotation")
    for role, process in processes.items():
        code = process.wait(timeout=45)
        log = read(role)
        if code or "ERROR:" in log or "ONLINE PASS " + role not in log:
            raise RuntimeError(f"{role} failed with exit {code}")
finally:
    for role, process in processes.items():
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=5)
        print(role, read(role)[-2000:])

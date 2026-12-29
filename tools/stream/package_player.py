"""Allowlist the standalone browser player and instructions only."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

HERE = Path(__file__).resolve().parent
PACKAGE = HERE.parents[1] / "artifacts/stream-direct/HeadsOffParty-Player.zip"
FILES = ("player.html", "玩家说明.txt")


def build():
    PACKAGE.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(PACKAGE, "w", ZIP_DEFLATED) as archive:
        for name in FILES:
            archive.write(HERE / name, name)
    with ZipFile(PACKAGE) as archive:
        assert tuple(archive.namelist()) == FILES
        for name in FILES:
            assert archive.read(name) == (HERE / name).read_bytes()
    print(PACKAGE, PACKAGE.stat().st_size, "bytes")


if __name__ == "__main__":
    build()

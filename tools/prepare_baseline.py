#!/usr/bin/env python3
"""Create a clean, hashed Godot project snapshot for the 2026-11-17 baseline."""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "artifacts" / "baseline-2026-11-17"
SNAPSHOT = OUTPUT / "project"
MANIFEST = OUTPUT / "manifest.json"
INCLUDED_DIRS = ("assets", "scenes", "scripts", "tests", "docs")
INCLUDED_FILES = ("project.godot", "README.md")
SOURCE_REFERENCES = (
    "art-library/characters/blue-golden-cat/source/blue-golden-cat.glb",
    "art-library/heads/king-head/source/king-head.glb",
    "art-library/characters/bald-eagle/source/bald-eagle.glb",
    "artifacts/blue-golden-cat-split/blue-golden-cat-split-preview.blend",
    "artifacts/blue-golden-cat-split/v2/blue-golden-cat-split-v2.blend",
    "artifacts/blue-golden-cat-split/v3/blue-golden-cat-oval-joints-v3.blend",
    "artifacts/blue-golden-cat-split/v4/blue-golden-cat-rounded-roots-v4.blend",
    "artifacts/blue-golden-cat-split/v4-rig/blue-golden-cat-v4-rig.blend",
    "artifacts/blue-golden-cat-split/v4-rig-fit/blue-golden-cat-v4-joint-follow.blend",
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def collect_project_files() -> list[Path]:
    files = [ROOT / name for name in INCLUDED_FILES if (ROOT / name).is_file()]
    for dirname in INCLUDED_DIRS:
        base = ROOT / dirname
        if base.exists():
            files.extend(p for p in base.rglob("*") if p.is_file() and ".godot" not in p.parts)
    return sorted(files, key=lambda p: p.relative_to(ROOT).as_posix().lower())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--replace", action="store_true", help="replace this exact baseline output directory")
    args = parser.parse_args()

    if OUTPUT.exists():
        if not args.replace:
            parser.error(f"{OUTPUT} exists; pass --replace to rebuild only this baseline directory")
        resolved = OUTPUT.resolve()
        if resolved.parent != (ROOT / "artifacts").resolve() or resolved.name != "baseline-2026-11-17":
            parser.error("refusing to remove an output directory outside the expected baseline path")
        shutil.rmtree(resolved)

    source_files = collect_project_files()
    original_entries = []
    for source in source_files:
        rel = source.relative_to(ROOT).as_posix()
        destination = SNAPSHOT / rel
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)
        original_entries.append({"path": rel, "size_bytes": source.stat().st_size, "sha256": sha256(source)})

    provenance = []
    for rel in SOURCE_REFERENCES:
        source = ROOT / Path(rel)
        provenance.append({
            "path": rel,
            "present": source.is_file(),
            "size_bytes": source.stat().st_size if source.is_file() else None,
            "sha256": sha256(source) if source.is_file() else None,
            "copied_into_snapshot": False,
        })

    manifest = {
        "format": "head-your-majesty-baseline-v1",
        "created_utc": datetime.now(timezone.utc).isoformat(),
        "workspace": str(ROOT),
        "snapshot": "project/",
        "included_roots": [*INCLUDED_FILES, *INCLUDED_DIRS],
        "excluded": [".git/", "**/.godot/", "art-library/**", "artifacts/**", "tools/**"],
        "files": original_entries,
        "asset_source_references": provenance,
        "provenance_limit": "Hashes identify observed files only. They do not establish which Blender source produced either game GLB or its export settings; no .blend file is included in this baseline.",
    }
    OUTPUT.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"SNAPSHOT_CREATED files={len(original_entries)} size_bytes={sum(item['size_bytes'] for item in original_entries)}")
    print(f"MANIFEST={MANIFEST.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

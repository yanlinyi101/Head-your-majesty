# Baseline verification — 2026-11-17

## Result

R01's recoverable runtime baseline is captured at `artifacts/baseline-2026-11-17/project/`. Its UTF-8 manifest is `artifacts/baseline-2026-11-17/manifest.json`; it records the SHA-256 and byte size of each copied source file and separately hashes source-asset candidates that are referenced but not copied. The runtime snapshot contains 105 files (28,838,406 bytes before Godot import), including project settings, README, scenes, scripts, tests, docs, game assets, and their `.import` settings. It excludes `.git`, `.godot` caches, `art-library/`, `artifacts/` source content, and `tools/`.

The snapshot was created from the current workspace as found on 2026-11-17. Dirty and untracked project files were included where they fall under the runtime/doc roots; no pre-existing content was reset. This verification note was written after the snapshot and is supplemental evidence, so it is not part of the snapshot. The only edit to a pre-existing workspace path for this task was appending the baseline output path to the untracked root `.gitignore`. The local helper and that single ignore rule keep this generated snapshot out of Git status.

## Reproduction and observed verification

From the project root:

```powershell
python tools/prepare_baseline.py
godot --headless --editor --import --quit --path artifacts/baseline-2026-11-17/project
godot --headless --path artifacts/baseline-2026-11-17/project --fixed-fps 60 --quit-after 18000 -s res://tests/test_main_scene.gd
```

Observed on Godot `4.6.2.stable.official.71f334935`:

- `python tools/prepare_baseline.py`: `SNAPSHOT_CREATED files=105 size_bytes=28838406`.
- Manifest JSON parse and structural check: `MANIFEST_JSON_PASS files=105 references=9`.
- Clean editor import: exit code `0`; both game GLBs imported (`blue-golden-cat.glb`, `king-head.glb`) without an existing `.godot` cache in the copied project.
- Main-scene smoke test: exit code `0`; natural 180-second simulation reached head loose and BOT pickup, with no player/BOT/head out-of-bounds; controlled grab/wear, scoring, drop, BOT pickup/reversal, and match completion passed. Terminal line: `MAIN SCENE TESTS PASSED`.

The smoke test is not a full-suite run and does not replace R02's full regression and three human-played matches. The snapshot proves that the captured current runtime project imports and passes this one entry point from a clean copy; it does not prove older history or a distributable export.

## Asset provenance boundary

The manifest includes hashes for the two shipped game GLBs and `.import` files as copied runtime files. It also records hashes for the three available raw source GLBs and six candidate cat `.blend` files without copying those larger source assets into the snapshot. The observed inventory does **not** establish which `.blend` generated `assets/characters/blue-golden-cat.glb`, nor the exact Blender/export settings; king-head source-to-game correspondence/settings likewise remain unproven. The eagle has only a source model in the recorded asset inventory, not a game GLB. These provenance questions remain open; a matching name or nearby file date is not sufficient evidence.

Therefore this is a clean, hash-verifiable runtime project snapshot, not a fully reproducible art-source/export pipeline. The manifest's `provenance_limit` field carries the same boundary alongside the source reference hashes.

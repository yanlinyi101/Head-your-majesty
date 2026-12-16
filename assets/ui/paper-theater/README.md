# Paper theater HUD assets

These are the scalable, text-free HUD art pieces for the French paper-theater
match HUD. Plaques are 512×128 SVGs with a broad empty center for stretchable
labels, a chamfered parchment/cardboard border, fine aged-gold inner line,
corner studs, and restrained paper hatch texture. The palette is navy
`#18324b`, parchment `#ead9b5`, aged gold `#cfa458`, coral `#c9614b`, and teal
`#277e79`.

`cat.png` and `eagle.png` are transparent 256×256 renders of the actual
`Cat_Head` and `Eagle_Head` meshes from the current game GLBs. The renderer
copies each mesh and its surface materials using the same AABB-centering
approach as `AnimalHead.set_visual`, then lights it in a warm three-point
portrait setup. The camera is slightly three-quarter from `-Z`, matching the
imported animals' authored forward direction.

Exact render command (Godot 4.6.2, from the project root):

```text
godot --rendering-method gl_compatibility --rendering-driver opengl3 --path . --script res://tools/render_hud_portraits.gd
```

The command writes the HUD-ready PNGs here and matching review copies under
`artifacts/paper-hud-2026-11-25/portraits/`. `ram.svg`, `crab.svg`, and `frog.svg` are
parchment silhouette placeholders only; they are reserved for future mapping
and are not final models or gameplay abilities.

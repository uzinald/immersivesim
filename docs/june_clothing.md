# June's 3D clothing

## What you provide

Put the files anywhere in the project (for example `art/3d/JuneSkyrim/`) or give the agent their paths.

| File | Required | Notes |
|---|---|---|
| `name_0.nif` | yes | Low-weight mesh, built for the 3BA female body |
| `name_1.nif` | yes | High-weight mesh. Same vertex count as `_0` |
| Diffuse texture (`_d.dds` or `.png`) | yes | The garment's colour |
| Normal map (`_n.dds` or `.png`) | no | Skyrim (DirectX) style |

Also tell the agent:

- The name to show in the wardrobe.
- What it is: top, bottom, dress, shoes, gloves or accessory.
- Whether June wears it at start.
- How it should move: tight, or which part hangs loose.

Best results come from BodySlide output built with the same preset as June's body, at both weights. Use one texture set per garment; split multi-texture outfits into separate items. Only add assets you have permission to use.

## Agent workflow

No code changes are needed. The body shape sliders apply to imported items automatically; build them with June's BodySlide preset. Run from the project root.

1. **Import** (Blender 4.4 with PyNifly):
   ```
   & 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --factory-startup --python-exit-code 1 --python tools\import_june_clothing.py -- --id JuneName --low <_0.nif> --high <_1.nif> --diffuse <d> --normal <n>
   ```
   Writes `art/june_clothes/JuneName.glb`. Body meshes inside the NIF are dropped by vertex count; remove others with `--skip <mesh name>` (names are printed as `MESH` lines). Texture warnings from PyNifly are expected.
2. **Register** one entry in [june_outfit.gd](../life_sim/june_outfit.gd):
   ```gdscript
   "JuneName": {"label": "Shown name", "category": "tops", "slot": "torso",
   	"file": "res://art/june_clothes/JuneName.glb",
   	"top": 0.0, "bottom": -1.0, "frequency": 20.0, "travel": 0.0, "lift": 0.01},
   ```
3. **Godot import:** `<godot> --headless --path . --import`
4. **Preview and check:**
   ```
   <godot> --path . --script res://tools/preview_june_clothing.gd -- JuneName <out.png>
   ```
   Look at the sheet: 0, 50 and 100% weight from front and side, then jump and walk. Open the wardrobe (E on June) if slots or labels changed.

| Field | Meaning |
|---|---|
| `category` | Wardrobe tab: `tops`, `bottoms`, ... as used by [clothing_menu.gd](../ui/clothing_menu.gd) |
| `slot` | Items sharing a slot replace each other (`torso`, `hips`, `feet`, `hands`) |
| `top`, `bottom` | Heights in metres. Cloth swings fully below `bottom`, not at all above `top`. Tight: `0` and `-1` |
| `travel`, `frequency` | Maximum swing in metres and spring speed. Tight: `travel` 0. Loose hem: about 0.01–0.05 |
| `lift` | Hides skin poking through from this close beneath. Keep at 0.015 or less |
| `worn` | `true` to wear at start (default `false`) |
| `legs` | `false` for gloves, so the knee adjustment skips them |

## Fixing problems

- **Skin shows through:** raise `lift` up to 0.015. Beyond that, rebuild the NIFs in BodySlide; never change June's body to fit clothing.
- **Wrong size or position:** the NIF was not built for the 3BA body.
- **Missing bones warning:** physics-only bones are dropped. If the cloth then stretches, reweight it in Outfit Studio.
- **Must sit differently as weight rises** (like the skirt under the belly): an import cannot do this; it needs a custom fit like [june_skirt.gd](../life_sim/june_skirt.gd).
- **Feet, shoes and boots:** June's feet are not hidden or reposed, so closed footwear and heels may clip.

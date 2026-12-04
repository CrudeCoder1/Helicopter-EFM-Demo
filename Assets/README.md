# Asset sources and export

An ordinary module build uses the selected runtime EDMs, textures and sounds
already in this repository. It does not require Blender or the EDM exporter.

`Source/` holds the final added display, keyboard and turret models, their
required inputs, the OFL-licensed B612 fonts and editable kneeboard artwork/copy.
The original aircraft's inherited meshes/textures are retained as runtime assets
where editable upstream source is unavailable. No missing source is fabricated
or inferred from renders.

## Default kneeboards

`Source/Kneeboard/Checklist.svg` is editable replacement artwork based on the
inherited checklist, with explicit start order and hot-start warnings. It is not
a recovered original authoring file. `Source/Kneeboard/pages.json` defines the
shared dark/high-contrast palette and all eight page mappings, including editable
ARGUS/Trimble instructions checked against their Lua implementation. See
[page contents and navigation limits](../Doc/Kneeboard.md).

The first page still loads `Cockpit/Textures/Avionics/AH6L_kneeboardPage1.dds`;
the seven existing navigation PNG names and all eight page loaders are retained.
White body copy, cyan headings and amber cautions meet at least 7:1 design-color
contrast against the page, callout and header backgrounds. Color supplements
explicit headings/warnings; it is not the only indication.

Optional re-rendering needs Pillow and locally installed Arial regular/bold fonts
(not redistributed); neither is required for an ordinary module build:

```powershell
py -3 -B Assets/Tools/render_kneeboard.py --output ../workdir/AH-6L/build/assets/kneeboards-01
```

Use `--font` / `--bold-font` if necessary. The renderer checks page bounds/text
wrapping and contrast, then emits all eight runtime textures, a checklist PNG
preview and a source/font/output hash receipt. Review and intentionally select
the DDS and seven PNGs as runtime assets; no automatic source overwrite occurs.
The first DDS retains a lossless RGBA mip chain. Outputs stay in a fresh external
build directory; no deployment occurs. Simulator/VR readability remains a native
visual check, not something offline rendering proves.

`reference_font_sha256` pins the fonts used for the selected reference images,
without redistributing them. Pixel-equivalence tests skip if optional Pillow or
those exact fonts are unavailable; different fonts need fresh visual review.

## Re-export the added equipment

Use **Blender 5.3** (Python 3.13) and a clean checkout of the official exporter:

```powershell
git clone https://github.com/EagleDynamics/Blender-EDM-Exporter.git ../workdir/AH-6L/tools/edm-exporter
git -C ../workdir/AH-6L/tools/edm-exporter checkout --detach 8562a71d07707a3194ddee4ad1fcf8e4a44ab50b
py -3 -B Build/export_assets.py --blender "D:/Tools/Blender/blender.exe" --exporter ../workdir/AH-6L/tools/edm-exporter
```

Keep the exporter outside this repository; its proprietary authoring binaries
are not redistributed here. Another Blender/Python version may require a
compatible exporter release and requalification.

The script exports both display heads, the keyboard and both turret LODs into a
fresh `../workdir/AH-6L/build/assets/` directory. Inputs are never overwritten; no Blender
preferences or DCS files are changed. Review the exports before intentionally
updating the selected runtime assets. New exports need native visual/input checks;
an offline exporter result alone does not qualify alignment, animation or VR.
Exports are not guaranteed byte-identical to the included runtime meshes.

Runtime shapes and Lua connector/control contracts must be updated together.
Retain the declared installation tilt, fold axes, mirrored placement and shared
sensor geometry. Do not alter aircraft placement to compensate for an export bug.

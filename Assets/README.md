# Asset sources and export

An ordinary module build uses the selected runtime EDMs, textures and sounds
already in this repository. It does not require Blender or the EDM exporter.

`Source/` holds only the final added display, keyboard and turret models, their
required inputs and the OFL-licensed B612 font sources. The original aircraft's
inherited meshes/textures are retained as runtime assets where editable upstream
source is unavailable. No missing source is fabricated or inferred from renders.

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

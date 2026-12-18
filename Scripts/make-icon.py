"""Writes Packaging/Seal.icon (Icon Composer format) from Seal's original launcher vector.

The vector is read from the last Android commit in git history, so the shapes match the original exactly.
"""
import json
import re
import subprocess

xml = subprocess.check_output(
    ["git", "show", "5a4f5fb9:app/src/main/res/drawable/ic_launcher_foreground.xml"]).decode()
paths = re.findall(r'android:pathData="([^"]+)"', xml)
assert len(paths) >= 5, len(paths)


def svg(ds):
    body = "".join(f'<path fill="#000000" d="{d}"/>' for d in ds)
    # The viewBox is the 72dp square Android shows out of its 108dp canvas, so the framing matches.
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="18 18 72 72">'
            f'<g transform="translate(29.7 29.7) scale(0.14127907)">{body}</g></svg>\n')


def group(name):
    return {
        "layers": [{"image-name": f"{name}.svg", "name": name, "glass": True,
                    "fill-specializations": [
                        {"appearance": "dark", "value": {"solid": "extended-gray:0.96000,1.00000"}}]}],
        "shadow": {"kind": "neutral", "opacity": 0.5},
        "specular": True,
        "translucency": {"enabled": True, "value": 0.35},
    }


open("Packaging/Seal.icon/Assets/seal.svg", "w").write(svg(paths[:1]))
open("Packaging/Seal.icon/Assets/face.svg", "w").write(svg(paths[1:]))
json.dump({
    "fill-specializations": [
        {"value": {"automatic-gradient": "display-p3:0.96000,0.96000,0.96000,1.00000"}},
        {"appearance": "dark", "value": {"automatic-gradient": "display-p3:0.11000,0.11000,0.11500,1.00000"}}],
    "groups": [group("face"), group("seal")],
    "supported-platforms": {"squares": ["macOS"]},
}, open("Packaging/Seal.icon/icon.json", "w"), indent=2)
print(len(paths), "paths")

#!/usr/bin/env python3
"""Capture a real sect worker. The engine only opens a copied project / user home.
Usage: python3 tools/chars/capture_life.py /tmp/life-new-folder
Requires an imported project, Godot 4.5, xvfb-run, and Pillow for the comparison sheet.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ['.godot', 'art', 'audio', 'core', 'data', 'fonts', 'icon.svg', 'icon.svg.import',
          'main.gd', 'main.gd.uid', 'main.tscn', 'models', 'project.godot', 'scenes', 'textures',
          'tests/scen/s1_v3.json', 'tools/chars/capture_life.gd']


def sheet(dest: Path, data: dict) -> None:
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        sys.path.append(str(ROOT / 'build/xm-opt-tools'))
        from PIL import Image, ImageDraw, ImageFont
    names = ['Walk', 'Settle / turn', 'Plant seed', 'Water', 'Harvest']
    font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 20)
    canvas = Image.new('RGB', (1116, 650), '#121e22')
    draw = ImageDraw.Draw(canvas)
    for i, (key, frame) in enumerate(sorted(data['frames'].items())):
        x, y = 12 + (i % 3) * 368, 12 + (i // 3) * 316
        with Image.open(dest / (key + '.png')) as pic:
            canvas.paste(pic.resize((356, 267), Image.Resampling.LANCZOS), (x, y))
        draw.text((x, y+273), f'{i+1:02}  {names[i]}  /  {frame / 60:.2f} s', font=font, fill='#f6e7be')
    draw.multiline_text((748, 409), 'FIELD DUTY\nSame disciple / same station\n60 Hz fixed simulation step', font=font, fill='#eaeadc', spacing=9)
    canvas.save(dest / 'comparison.png')


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('destination', type=Path, help='new or empty directory outside the runtime resources')
    args = p.parse_args()
    dest = args.destination.resolve()
    if dest.exists() and (not dest.is_dir() or any(dest.iterdir())):
        p.error('destination exists and is not an empty directory')
    if ROOT in dest.parents and ROOT / 'shots' not in dest.parents:
        p.error('use shots/ for in-project outputs')
    bundled = ROOT / 'build/xm-apk-tools/Godot_v4.7.2-stable_linux.x86_64'
    requested = os.environ.get('GODOT_EXE')
    godot = shutil.which(requested) if requested else (str(bundled) if os.access(bundled, os.X_OK) else shutil.which('godot'))
    xvfb = ROOT / 'build/xm-display/usr/bin'
    xvfb_run = shutil.which('xvfb-run', path=f'{xvfb}:{os.environ["PATH"]}')
    if not godot or not xvfb_run or not (ROOT / '.godot/imported').is_dir():
        p.error('requires Godot, xvfb-run, and the project import cache')
    with tempfile.TemporaryDirectory(prefix='xm-life-') as tmp:
        temp = Path(tmp).resolve()
        proj, out = temp / 'project', temp / 'out'
        out.mkdir()
        for name in ASSETS:
            src, target = ROOT / name, proj / name
            target.parent.mkdir(parents=True, exist_ok=True)
            (shutil.copytree if src.is_dir() else shutil.copy2)(src, target)
        env = dict(os.environ, HOME=tmp, TMPDIR=tmp, XDG_RUNTIME_DIR=tmp, XDG_DATA_HOME=tmp,
                   XDG_CONFIG_HOME=tmp, XDG_CACHE_HOME=tmp, XM_LIFE_TEMP=tmp,
                   LIBGL_ALWAYS_SOFTWARE='1', FUKONG_DAYFRAC='0.45', PATH=f'{xvfb}:{os.environ["PATH"]}')
        command = [xvfb_run, '-a', '-s', '-screen 0 1024x768x24 -nolisten tcp', godot,
                   '--path', str(proj), '--display-driver', 'x11', '--rendering-method', 'gl_compatibility',
                   '--audio-driver', 'Dummy', '--disable-vsync', '--fixed-fps', '60', '--disable-render-loop',
                   '--resolution', '800x600', '--quit-after', '2150', '--script', 'res://tools/chars/capture_life.gd']
        # Keep engine output until validation; report its errors on failure, not a partial set of images.
        res = subprocess.run(command, env=env, cwd=proj, text=True, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, timeout=180)
        issues = [s for s in res.stdout.splitlines() if 'ERROR:' in s and not re.match(r'^ERROR: Texture with GL ID of \d+: leaked \d+ bytes\.$', s)]
        if res.returncode or issues or 'LIFE_CAPTURE_OK' not in res.stdout.splitlines():
            raise SystemExit('\n'.join(issues) + '\n' + res.stdout[-3500:])
        (out / 'engine.log').write_text(res.stdout)
        data = json.loads((out / 'capture.json').read_text())
        data['snapshot_sha256'] = {n: hashlib.sha256((proj/n).read_bytes()).hexdigest() for n in [
            'core/disciple_anim.gd', 'models/chars/disciple_f.scn', 'models/chars/disciple_m.scn', 'scenes/sect.gd', 'tests/scen/s1_v3.json',
            'tools/chars/capture_life.gd'] if (proj/n).is_file()}
        (out / 'capture.json').write_text(json.dumps(data, indent=2) + '\n')
        sheet(out, data)
        dest.mkdir(parents=True, exist_ok=True)
        for src in out.iterdir(): shutil.copyfile(src, dest / src.name)
        print(dest / 'comparison.png')


if __name__ == '__main__':
    main()

"""CPU-only Stable Diffusion 1.5 concept art for the studio."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / 'build/xm-art-tools'
RUNTIME = TOOLS / 'runtime'
MODEL = TOOLS / 'sd15.gguf'
LORA = TOOLS / 'lora/lcm.safetensors'
DIGESTS = {MODEL: 'b8944e9fe0b69b36ae1b5bb0185b3a7b8ef14347fe0fa9af6c64c4829022261f',
           LORA: '8f90d840e075ff588a58e22c6586e2ae9a6f7922996ee6649a7f01072333afe4'}
PRESETS = {
    'landscape': (576, 384, 'a majestic ancient Chinese pagoda on a high cliff, long waterfalls cascading into a sea of clouds, layers of towering mountains, luminous peach sunrise, teal and gold, atmospheric Chinese landscape painting, fantasy environment concept art, intricate detail, cinematic lighting'),
    'portrait': (384, 512, 'portrait of an adult Chinese scholar with long dark hair, elegant embroidered teal hanfu robes, golden hair ornament, misty mountains, soft backlight, xianxia fantasy character illustration, intricate gouache painting'),
    'icon': (448, 448, 'one glowing translucent jade lotus flower, centered, luminous cyan and gold, deep navy background, fantasy game skill icon, digital illustration, dramatic rim light, highly detailed'),
    'tile': (448, 448, 'seamless repeating texture of ancient Chinese teal glazed ceramic roof tiles, orthographic close up, flat even lighting, hand painted game texture, fine details'),
}


def generate(out, style, seed, subject):
    if not out.is_absolute() or out.resolve() != out or any(out.iterdir()):
        raise ValueError('请指定独立空目录的绝对路径')
    if not 0 <= seed <= 999999 or (subject and not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9 ,.'-]{0,199}", subject)):
        raise ValueError('种子应为 0–999999；主题请用最多 200 字符的简短英文描述')
    for path, expected in DIGESTS.items():
        with path.open('rb') as stream:
            if hashlib.file_digest(stream, 'sha256').hexdigest() != expected:
                raise ValueError(f'权重校验不符：{path.name}')
    width, height, prompt = PRESETS[style]
    if subject:
        prompt = subject + ', ' + prompt.split(', ', 1)[1]
    image = out / (style + '.png')
    cmd = [RUNTIME / 'sd-cli', '-t', '2', '-m', MODEL, '--mmap', '--lora-model-dir', TOOLS / 'lora',
           '--vae-tiling', '--vae-tile-overlap', '0.2', '-W', str(width), '-H', str(height), '-s', str(seed),
           '--steps', '4', '--sampling-method', 'lcm', '--scheduler', 'lcm', '--cfg-scale', '1',
           '-p', prompt + ' <lora:lcm:1>', '-o', image]
    if style == 'tile':
        cmd.append('--circular')
    env = {'HOME': str(out), 'LD_LIBRARY_PATH': str(RUNTIME), 'LANG': 'C.UTF-8', 'PATH': '/usr/bin:/bin'}
    with (out / 'inference.log').open('xb') as log:
        result = subprocess.run(cmd, cwd=out, env=env, stdout=log, stderr=subprocess.STDOUT,
                                stdin=subprocess.DEVNULL, timeout=1080)
    if result.returncode or not image.is_file():
        raise RuntimeError(f'本地出图未完成（退出码 {result.returncode}），查看 inference.log')
    rgb = subprocess.check_output(['/usr/bin/ffmpeg', '-v', 'error', '-xerror', '-i', image, '-frames:v', '1',
                                   '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], timeout=20)
    if len(rgb) != width * height * 3 or max(rgb) - min(rgb) < 20:
        raise RuntimeError('图像解码尺寸或动态范围异常')
    meta = dict(model='Stable Diffusion v1.5 Q4_0 + LCM-LoRA', engine='stable-diffusion.cpp bb5af6a',
                prompt=prompt, seed=seed, style=style, width=width, height=height, steps=4, cfg=1,
                sampler='lcm', sha256=hashlib.sha256(image.read_bytes()).hexdigest())
    (out / 'recipe.json').write_text(json.dumps(meta, indent=2) + '\n')
    print(f'本地 AI 原画 {image.name} · {width}×{height} · 种子 {seed} · 参数 recipe.json')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('out', type=Path)
    parser.add_argument('style', choices=PRESETS, nargs='?', default='landscape')
    parser.add_argument('seed', type=int, nargs='?', default=81145)
    parser.add_argument('subject', nargs='?', default='')
    try:
        generate(**vars(parser.parse_args()))
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        sys.exit(f'绘图失败：{exc}')

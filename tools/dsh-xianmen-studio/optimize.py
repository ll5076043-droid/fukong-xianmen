"""浮空仙门：只读盘点源资源，并在空目录生成移动端贴图候选。

在项目根运行：/usr/bin/python3 -I -u tools/dsh-xianmen-studio/optimize.py 绝对输出目录 [512|1024|2048]
依赖：系统 NumPy 1.26；build/xm-opt-tools 下的 Pillow 13 和 opencv-python-headless 4.11 wheel。
"""

import base64
import hashlib
import io
import json
import os
from pathlib import Path
import re
import struct
import sys
from urllib.parse import unquote

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
ASSETS = ('art', 'models', 'textures')
IMAGES = {'.jpg', '.jpeg', '.png', '.webp', '.hdr'}
COMPONENT_SIZE = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
COMPONENTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def arguments(args):
    if len(args) not in (1, 2) or (len(args) == 2 and args[1] not in ('512', '1024', '2048')):
        raise ValueError('用法：optimize.py <已存在的空目录绝对路径> [512|1024|2048]')
    out = Path(args[0])
    if not out.is_absolute() or not out.is_dir() or out.is_symlink() or any(out.iterdir()):
        raise ValueError('输出必须是已存在的空目录绝对路径，不能是符号链接')
    out = out.resolve()
    if Path.cwd() != ROOT or not (ROOT / 'project.godot').is_file():
        raise ValueError('请从浮空仙门项目根目录运行')
    if any(out.is_relative_to(ROOT / name) for name in ASSETS):
        raise ValueError('输出不能位于源资源目录中')
    return out, int(args[1]) if len(args) == 2 else 1024


def inventory():
    files = []
    for folder in ASSETS:
        root = Path(folder)
        if not root.is_dir() or root.is_symlink():
            raise ValueError(f'缺失资源目录或目录为链接：{folder}')
        for path in root.rglob('*'):
            if path.is_symlink():
                raise ValueError(f'资源目录不接受符号链接：{path}')
            if path.is_file():
                files.append(path)
    return sorted(files)


def gltf(path):
    data = path.read_bytes()
    binary = b''
    if path.suffix.lower() == '.glb':
        magic, version, length = struct.unpack_from('<4sII', data)
        if magic != b'glTF' or version != 2 or length != len(data):
            raise ValueError('GLB 文件头或长度异常')
        offset = 12
        chunks = {}
        while offset < length:
            size, kind = struct.unpack_from('<I4s', data, offset)
            offset += 8
            if offset + size > length or size % 4:
                raise ValueError('GLB 数据块损坏')
            chunks[kind] = data[offset:offset + size]
            offset += size
        data, binary = chunks[b'JSON'], chunks.get(b'BIN\0', b'')
    doc = json.loads(data)
    if doc['asset']['version'] != '2.0':
        raise ValueError('仅支持 glTF 2.0')
    return doc, binary


def geometry(doc):
    # 每个网格定义计一次，重复实例不重复计；共用的 accessor 只计一次内存。
    accessors = doc.get('accessors', [])
    used = set()
    positions = set()
    triangles = primitives = 0
    for mesh in doc.get('meshes', []):
        for p in mesh['primitives']:
            primitives += 1
            pos = p['attributes']['POSITION']
            positions.add(pos)
            index = p.get('indices', pos)
            used.add(index)
            used.update(p['attributes'].values())
            count = accessors[index]['count']
            mode = p.get('mode', 4)
            if mode == 4:
                triangles += count // 3
            elif mode in (5, 6):
                triangles += max(0, count - 2)
    size = 0
    for i in used:
        a = accessors[i]
        size += a['count'] * COMPONENT_SIZE[a['componentType']] * COMPONENTS[a['type']]
    return dict(meshes=len(doc.get('meshes', [])), primitives=primitives, triangles=triangles,
                vertices=sum(accessors[i]['count'] for i in positions), geometry_bytes=size)


def data_uri(uri):
    header, payload = uri.split(',', 1)
    if not header.endswith(';base64'):
        raise ValueError('仅支持 base64 内嵌资源')
    return base64.b64decode(payload, validate=True)


def model_images(path, doc, binary, files):
    # 外部 URI 只能匹配本次盘点的本地文件，绝不请求网络或读取项目外路径。
    def local(uri):
        target = Path(os.path.normpath(path.parent / unquote(uri)))
        if target not in files:
            raise ValueError(f'外部资源缺失或超出扫描范围：{uri[:160]}')
        return target

    for i, image in enumerate(doc.get('images', [])):
        if 'uri' in image:
            uri = image['uri']
            if not uri.startswith('data:'):
                source = local(uri)
                if source.suffix.lower() not in IMAGES:
                    raise ValueError(f'不支持的贴图格式：{source}')
                yield source, None
                continue
            raw = data_uri(uri)
        else:
            view = doc['bufferViews'][image['bufferView']]
            uri = doc['buffers'][view['buffer']].get('uri')
            blob = binary
            if uri:
                blob = data_uri(uri) if uri.startswith('data:') else local(uri).read_bytes()
            start, size = view.get('byteOffset', 0), view['byteLength']
            if start < 0 or size <= 0 or start + size > len(blob):
                raise ValueError('内嵌贴图数据越界')
            raw = blob[start:start + size]
        with Image.open(io.BytesIO(raw)) as pic:
            suffix = {'JPEG': '.jpg', 'PNG': '.png', 'WEBP': '.webp'}[pic.format]
        yield Path('embedded') / path / f'{i}{suffix}', raw


def target_size(w, h, limit):
    ratio = min(1, limit / max(w, h))
    return max(1, round(w * ratio)), max(1, round(h * ratio))


def hdr_candidate(raw, limit):
    pixels = cv2.imdecode(np.frombuffer(raw, np.uint8), cv2.IMREAD_UNCHANGED)
    if pixels is None or pixels.dtype != np.float32 or pixels.ndim != 3:
        raise ValueError('无法解码 HDR 全景')
    h, w = pixels.shape[:2]
    target = target_size(w, h, limit)
    encoded = raw
    if (w, h) != target:
        pixels = cv2.resize(pixels, target, interpolation=cv2.INTER_AREA)
        ok, blob = cv2.imencode('.hdr', pixels)
        if not ok:
            raise ValueError('HDR 编码失败')
        encoded = blob.tobytes()
    return encoded, (w, h), target, 'RGBE', False, 'HDR 线性浮点'


def ldr_candidate(path, raw, limit):
    with Image.open(io.BytesIO(raw)) as original:
        original.load()
        size = original.size
        target = target_size(*size, limit)
        fmt = original.format
        alpha = 'A' in original.getbands() or 'transparency' in original.info
        normal = bool(re.search(r'(?:^|_)(?:nor|normal)(?:_|$)', path.stem.lower()))
        info = original.info
        icc = info.get('icc_profile')
        profile = 'ICC' if icc else ('sRGB' if 'srgb' in info else '未标记')
        pic = original
        if target != size:
            # Pillow 的 RGBA 缩放先预乘 Alpha，避免透明边缘出现色晕。
            if alpha or pic.mode == 'P':
                pic = pic.convert('RGBA' if alpha else 'RGB')
            pic = pic.resize(target, Image.Resampling.LANCZOS)
            if normal and pic.mode == 'RGB':
                vec = np.asarray(pic, dtype=np.float32) - 127.5
                vec *= 127.5 / np.maximum(np.linalg.norm(vec, axis=2, keepdims=True), 1e-6)
                pic = Image.fromarray(np.clip(np.rint(vec + 127.5), 0, 255).astype(np.uint8))
        options = {'icc_profile': icc} if icc else {}
        if fmt == 'PNG':
            meta = PngImagePlugin.PngInfo()
            if 'srgb' in info:
                meta.add(b'sRGB', bytes([info['srgb']]))
            if 'gamma' in info:
                meta.add(b'gAMA', struct.pack('>I', round(info['gamma'] * 100000)))
            options.update(optimize=True, pnginfo=meta)
        elif fmt == 'JPEG':
            # 法线、打包通道避免色度子采样；不进行 sRGB/线性转换。
            data_map = normal or any(k in path.stem.lower() for k in ('_arm', '_ao', '_rough'))
            # 高频法线编码可能超过 Pillow 为 optimize 模式预分配的单次缓冲区。
            options.update(quality=92 if data_map else 85, subsampling=0 if data_map else 2)
        elif fmt == 'WEBP':
            options.update(lossless=alpha or normal, exact=True, quality=85)
        else:
            raise ValueError(f'不支持的编码：{fmt}')
        buf = io.BytesIO()
        pic.save(buf, fmt, **options)
        encoded = buf.getvalue()
        if size == target and len(encoded) >= len(raw):
            encoded = raw
        return encoded, size, target, fmt, alpha, profile


def optimize_texture(path, raw, limit, out):
    encode = hdr_candidate(raw, limit) if path.suffix.lower() == '.hdr' else ldr_candidate(path, raw, limit)
    encoded, (w, h), (tw, th), fmt, alpha, profile = encode
    candidate = Path('candidates') / path
    dest = out / candidate
    dest.parent.mkdir(parents=True, exist_ok=True)
    with dest.open('xb') as file:
        file.write(encoded)
    bpp = 8 if fmt == 'RGBE' else 4
    return dict(source=str(path), candidate=str(candidate), format=fmt, alpha=alpha, color_profile=profile,
                width=w, height=h, candidate_width=tw, candidate_height=th, resized=(w, h) != (tw, th),
                bytes=len(raw), candidate_bytes=len(encoded), memory_bytes=w*h*bpp,
                candidate_memory_bytes=tw*th*bpp, changed=encoded != raw)


def scan(out, limit):
    files = inventory()
    models, textures, hashes = [], [], {}

    def add_texture(path, raw):
        digest = hashlib.sha256(raw).hexdigest()
        if digest not in hashes:
            record = optimize_texture(path, raw, limit, out)
            record.update(sha256=digest, aliases=[])
            textures.append(record)
            hashes[digest] = record
        elif str(path) not in hashes[digest]['aliases']:
            hashes[digest]['aliases'].append(str(path))
        return hashes[digest]['source']

    for path in files:
        if path.suffix.lower() in IMAGES:
            try:
                add_texture(path, path.read_bytes())
            except Exception as exc:
                raise ValueError(f'{path}：{exc}') from exc
    for path in files:
        if path.suffix.lower() not in ('.glb', '.gltf'):
            continue
        try:
            doc, binary = gltf(path)
            images = []
            for source, raw in model_images(path, doc, binary, files):
                if raw is None:
                    key = hashes[hashlib.sha256(source.read_bytes()).hexdigest()]['source']
                else:
                    key = add_texture(source, raw)
                images.append(dict(path=str(source), texture=key, embedded=raw is not None))
            models.append(dict(source=str(path), bytes=path.stat().st_size, images=images, **geometry(doc)))
        except Exception as exc:
            raise ValueError(f'{path}：{exc}') from exc
    if not models or not textures:
        raise ValueError('项目中没有可分析的模型或贴图')
    return models, textures


def mib(n):
    return f'{n / 2**20:.2f} MiB'


def report(out, limit, models, textures):
    models.sort(key=lambda m: -m['triangles'])
    textures.sort(key=lambda t: -t['bytes'])
    s = dict(models=len(models), triangles=sum(m['triangles'] for m in models),
             geometry_bytes=sum(m['geometry_bytes'] for m in models), textures=len(textures),
             embedded=sum(img['embedded'] for m in models for img in m['images']),
             aliases=sum(len(t['aliases']) for t in textures))
    for key in ('alpha', 'changed', 'resized', 'bytes', 'candidate_bytes', 'memory_bytes', 'candidate_memory_bytes'):
        s[key] = sum(t[key] for t in textures)
    s['saved_bytes'] = s['bytes'] - s['candidate_bytes']
    s['saved_percent'] = round(100 * s['saved_bytes'] / s['bytes'], 2)
    s['saved_memory_bytes'] = s['memory_bytes'] - s['candidate_memory_bytes']
    biggest = max(textures, key=lambda t: t['bytes'] - t['candidate_bytes'])
    recommendations = [
        f"优先对 {models[0]['source']}（{models[0]['triangles']:,} 三角形）检查远距 LOD 和实例合批。",
        f"先比对 {biggest['source']}（候选节省 {mib(biggest['bytes'] - biggest['candidate_bytes'])}）；确认重复平铺和近景细节。",
        '3D 贴图可测试 ETC2/ASTC 与 mipmap；法线、ARM 按非颜色数据导入，UI 保持无损并复查透明边缘。',
        'HDR 按场景加载；内嵌图与导出的相同文件只算一份，替换前核对模型导入引用。',
    ]
    assumptions = ('按 SHA-256 去重；三角形按网格定义计，不乘实例。几何为基础顶点属性和索引有效字节；'
                   '贴图按 RGBA8、HDR 按 8 字节/像素估算，不含 mipmap、GPU 压缩或运行时开销。')
    result = dict(schema_version=1, max_edge=limit, summary=s, assumptions=assumptions,
                  recommendations=recommendations, models=models, textures=textures)
    with (out / 'report.json').open('x', encoding='utf-8') as file:
        json.dump(result, file, ensure_ascii=False, indent=2)
        file.write('\n')
    lines = [f'# 浮空仙门 · 移动端贴图候选（长边 ≤ {limit} px）', '',
             f"{s['textures']} 张唯一贴图，含 Alpha {s['alpha']} 张；重编码 {s['changed']} 张，其中缩放 {s['resized']} 张。"
             f"内嵌图 {s['embedded']} 张，合并重复项 {s['aliases']} 个。", '',
             '| 贴图 | 源资源 | 候选 | 节省 |', '|---|---:|---:|---:|',
             f"| 文件体积 | {mib(s['bytes'])} | {mib(s['candidate_bytes'])} | {s['saved_percent']}% |",
             f"| 估算内存 | {mib(s['memory_bytes'])} | {mib(s['candidate_memory_bytes'])} | {mib(s['saved_memory_bytes'])} |", '',
             f"## 高面数模型（共 {s['models']} 个，{s['triangles']:,} 三角形，几何约 {mib(s['geometry_bytes'])}）", '']
    for m in models[:5]:
        lines.append(f"- `{m['source']}`：{m['triangles']:,} 三角形，{mib(m['geometry_bytes'])}")
    lines += ['', '## 大贴图（按源文件体积）', '']
    for t in textures[:5]:
        lines.append(f"- `{t['source']}`：{t['width']}×{t['height']} → {t['candidate_width']}×{t['candidate_height']}，"
                     f"{mib(t['bytes'])} → {mib(t['candidate_bytes'])}")
    lines += ['', '## 建议', '', *['- ' + r for r in recommendations], '', assumptions, '',
              '候选位于 `candidates/`，明细见 `report.json`。等比缩小不放大；JPEG 有损，PNG 无损编码，HDR 保留浮点范围。'
              '无需缩小且重编码无体积收益时保留原样。未替换原件或修改模型，数据不代表 APK、实机显存或帧率。', '']
    with (out / 'report.md').open('x', encoding='utf-8') as file:
        file.write('\n'.join(lines))
    print(f"资源优化完成（{limit}px）：{s['models']} 模型、{s['triangles']} 三角形；candidates/ 共 {s['textures']} 张，"
          f"重编码 {s['changed']}、缩放 {s['resized']}；体积 {mib(s['bytes'])} → {mib(s['candidate_bytes'])}"
          f"（节省 {s['saved_percent']}%），估算贴图内存节省 {mib(s['saved_memory_bytes'])}；报告 report.md、report.json。")


if __name__ == '__main__':
    try:
        output, max_edge = arguments(sys.argv[1:])
        sys.path.append(str(ROOT / 'build/xm-opt-tools'))
        import numpy as np
        from PIL import Image, PngImagePlugin
        import cv2
        cv2.setNumThreads(1)
        report(output, max_edge, *scan(output, max_edge))
    except Exception as error:
        print(f'资源优化失败：{error}', file=sys.stderr)
        sys.exit(1)

"""Local, offline entry point for the two procedural Blender assets."""
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
BLENDER = HERE.parents[1] / 'build/xm-blender/blender-4.5.3-linux-x64/blender'
EXE_SHA256 = '5e15447670804c855fef6033ac9b8fd82696b762095becf0df79b1c2f8034397'
KINDS = {'pavilion': '听澜仙亭', 'disciple': '云岫弟子'}


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def inspect_glb(path):
    """Check actual export, not the scene's pre-triangulation polygon count."""
    data = path.read_bytes()
    magic, ver, total, size, tag = struct.unpack_from('<4sIII4s', data)
    check((magic, ver, total, tag) == (b'glTF', 2, len(data), b'JSON'), 'GLB 头错误')
    doc = json.loads(data[20:20 + size])
    n, tag = struct.unpack_from('<I4s', data, 20 + size)
    blob = memoryview(data)[28 + size:]
    check(tag == b'BIN\0' and len(blob) == n and len(doc['buffers']) == 1
          and 'uri' not in doc['buffers'][0] and not doc.get('images'), 'GLB 非独立文件')
    access = doc['accessors']
    tris = parts = 0
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            count = access[p['indices']]['count']
            check(p.get('mode', 4) == 4 and count % 3 == 0 and 'material' in p
                  and 'COLOR_0' in p['attributes'], '缺少三角面、材质或顶点色')
            tris += count // 3
            parts += 1

    def values(index):
        a = access[index]
        view = doc['bufferViews'][a['bufferView']]
        check(a['componentType'] == 5126, '动画采样格式错误')
        fmt = '<' + {'SCALAR': 'f', 'VEC3': '3f', 'VEC4': '4f'}[a['type']]
        start = view.get('byteOffset', 0) + a.get('byteOffset', 0)
        stride = view.get('byteStride', struct.calcsize(fmt))
        return [struct.unpack_from(fmt, blob, start + i * stride) for i in range(a['count'])]

    clip, = doc['animations']
    moving = 0
    for ch in clip['channels']:
        s = clip['samplers'][ch['sampler']]
        times, samples = values(s['input']), values(s['output'])
        check(len(samples) == len(times) and abs(times[0][0]) < 1e-5
              and abs(times[-1][0] - 4) < 1e-5, '动画时长异常')
        def delta(v):
            return max(abs(x - y) for x, y in zip(samples[0], v))
        check(delta(samples[-1]) < 1e-4, '动画不闭合')
        moving += any(delta(v) > 1e-4 for v in samples)
    check(moving and tris and doc['materials'], '空模型或静止动画')
    return dict(triangles=tris, primitives=parts, materials=len(doc['materials']),
                clip=clip['name'], seconds=4, moving_channels=moving)


def main(args):
    check(1 <= len(args) <= 2, '用法：model.py <绝对已存在空输出目录> [pavilion|disciple]')
    kind = args[1] if len(args) == 2 else 'pavilion'
    check(kind in KINDS, '仅支持 pavilion / disciple')
    out = Path(args[0])
    check(out.is_absolute() and not out.is_symlink() and out.is_dir()
          and not any(out.iterdir()), '请指定已存在、非符号链接的绝对空目录')
    out = out.resolve(strict=True)
    check(BLENDER.is_file() and digest(BLENDER) == EXE_SHA256,
          '项目本地 Blender 缺失或校验失败，请按 MODEL.md 安装')
    with tempfile.TemporaryDirectory(dir=out, prefix='.work-') as temp:
        # Do not inherit system Python paths, user add-ons, desktop or rendering settings.
        env = dict.fromkeys(('HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'XDG_DATA_HOME',
                             'TMPDIR', 'TMP', 'TEMP', 'XDG_RUNTIME_DIR'), temp)
        env.update(PATH='/usr/bin:/bin', LANG='C.UTF-8', OMP_NUM_THREADS='2',
                   OPENBLAS_NUM_THREADS='1', PYTHONDONTWRITEBYTECODE='1')
        cmd = [str(BLENDER), '-b', '--factory-startup', '--disable-autoexec', '-t', '2',
               '--python-exit-code', '1', '--python', str(HERE / 'blender_scene.py'),
               '--', kind, temp]
        result = subprocess.run(cmd, env=env, cwd=temp, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=300)
        if result.returncode:
            print(result.stdout.decode(errors='replace')[-2500:], file=sys.stderr)
            raise ValueError(f'Blender 退出码 {result.returncode}')
        work = Path(temp)
        names = [kind + suffix for suffix in ('.blend', '.glb', '_lod.glb', '.png')]
        blend, full, lod, preview = [work / name for name in names]
        with blend.open('rb') as f:
            check(f.read(7) == b'BLENDER', '工程文件头错误')
        with preview.open('rb') as f:
            check(f.read(8) == b'\x89PNG\r\n\x1a\n', '预览文件头错误')
        hi, lo = inspect_glb(full), inspect_glb(lod)
        a, b = hi['triangles'], lo['triangles']
        check(b < a and b <= 10000 and lod.stat().st_size < full.stat().st_size,
              '移动版减面或体积未达标')
        report = dict(kind=kind, blender='4.5.3 LTS', full=hi, lod=lo, files={
            name: dict(bytes=(work / name).stat().st_size, sha256=digest(work / name))
            for name in names})
        (work / 'stats.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
        for name in [*names, 'stats.json']:
            # Publish only verified files; never overwrite an existing destination.
            os.link(work / name, out / name)
    print(f"{KINDS[kind]}：{names[0]}、{names[1]}（{a} 三角面）、{names[2]}（{b} 面）、"
          f"{names[3]}、stats.json；4 秒循环，校验通过。")


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except Exception as exc:
        print(f'生成失败：{exc}', file=sys.stderr)
        print('生成失败，请检查目录、参数及本地 Blender。')
        sys.exit(1)

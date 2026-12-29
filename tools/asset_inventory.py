#!/usr/bin/env python3
"""重制 M2：素材盘点。扫描 models/ art/ audio/ 下的资源，读 GLB/GLTF 头算三角形和贴图数，
按代码引用判断是否接入，按内容哈希找重复文件。输出 docs/asset_inventory.md（明细 csv 写到 INV_CSV，默认 /tmp）。只读，不改资源。"""
import os, re, json, struct, hashlib, csv, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXT_MODEL = ('.glb', '.gltf')
EXT_TEX = ('.png', '.jpg', '.jpeg', '.webp')
EXT_AUD = ('.ogg', '.wav', '.mp3')

def gltf_json(path):
    if path.endswith('.glb'):
        with open(path, 'rb') as f:
            h = f.read(12)
            if len(h) < 12 or h[:4] != b'glTF':
                return None
            ln, typ = struct.unpack('<II', f.read(8))
            return json.loads(f.read(ln))
    with open(path, 'rb') as f:
        return json.loads(f.read())

def tri_count(j):
    acc = j.get('accessors', [])
    t = 0
    for m in j.get('meshes', []):
        for p in m.get('primitives', []):
            mode = p.get('mode', 4)
            if mode != 4:
                continue
            if 'indices' in p:
                t += acc[p['indices']]['count'] // 3
            else:
                t += acc[p['attributes']['POSITION']]['count'] // 3
    return t

def main():
    code = ''
    for d, _, fs in os.walk(ROOT):
        if '/.godot' in d or '/build' in d or '/.git' in d:
            continue
        for f in fs:
            if f.endswith(('.gd', '.tscn', '.tres', '.gdshader', '.cfg')):
                try:
                    code += open(os.path.join(d, f), encoding='utf-8', errors='ignore').read() + '\n'
                except Exception:
                    pass
    rows = []
    hashes = {}
    for top in ('models', 'art', 'audio'):
        base = os.path.join(ROOT, top)
        for d, _, fs in os.walk(base):
            for f in sorted(fs):
                p = os.path.join(d, f)
                rel = os.path.relpath(p, ROOT)
                low = f.lower()
                if low.endswith('.import'):
                    continue
                kind = 'model' if low.endswith(EXT_MODEL) else 'texture' if low.endswith(EXT_TEX) else 'audio' if low.endswith(EXT_AUD) else ''
                if not kind:
                    continue
                size = os.path.getsize(p)
                h = hashlib.sha1(open(p, 'rb').read()).hexdigest()[:12]
                hashes.setdefault(h, []).append(rel)
                tris = texn = ''
                if kind == 'model':
                    try:
                        j = gltf_json(p)
                        if j:
                            tris = tri_count(j)
                            texn = len(j.get('images', []))
                    except Exception as e:
                        tris = 'ERR'
                stem = os.path.splitext(f)[0]
                res = 'res://' + rel
                used = (res in code) or (('"%s"' % stem) in code) or (rel.split('/')[-2] + '/' in code and top == 'models' and stem in code)
                if not used:
                    core = re.sub(r'_(diff|nor|rough|ao|arm|disp)$', '', stem)
                    pre = stem.rsplit('_', 1)[0] + '_' if '_' in stem else ''
                    if (len(core) > 4 and core in code) or (pre and ('"%s' % pre) in code):
                        used = 'dyn'
                # gltf 外部贴图：同目录 gltf/glb 被引用即算
                if not used and kind == 'texture' and top == 'models':
                    used = 'dyn'
                # 目录级动态加载（如 models/flora/%s/%s.gltf、seahill age 拼名）记为 dyn
                if not used and top == 'models':
                    parent = rel.split('/')[1] if rel.count('/') >= 2 else ''
                    if parent and ('res://models/%s/' % parent) in code:
                        used = 'dyn'
                rows.append({'path': rel, 'kind': kind, 'bytes': size, 'tris': tris, 'images': texn, 'used': 'yes' if used is True else (used or 'no'), 'sha': h})
    dup = {h: v for h, v in hashes.items() if len(v) > 1}
    for r in rows:
        r['dup_of'] = '' if r['sha'] not in dup else ';'.join(x for x in dup[r['sha']] if x != r['path'])
    os.makedirs(os.path.join(ROOT, 'docs'), exist_ok=True)
    # 明细写到仓库外（Godot 会把 docs/ 里的 csv 当翻译表导入）
    out_csv = os.environ.get('INV_CSV', '/tmp/asset_inventory.csv')
    with open(out_csv, 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader(); w.writerows(rows)
    def summ(kind):
        rs = [r for r in rows if r['kind'] == kind]
        return len(rs), sum(r['bytes'] for r in rs), sum(1 for r in rs if r['used'] != 'no'), sum(1 for r in rs if r['dup_of'])
    lines = ['# 素材盘点（自动生成，tools/asset_inventory.py）', '',
             '| 类型 | 文件数 | 体积 MB | 被引用（含目录动态加载） | 与其他文件内容相同 |', '|---|---|---|---|---|']
    for k in ('model', 'texture', 'audio'):
        n, b, u, d = summ(k)
        lines.append('| %s | %d | %.1f | %d | %d |' % (k, n, b / 1e6, u, d))
    lines += ['', '## 未被引用的文件（体积前 40）', '', '| 文件 | MB | 三角形 |', '|---|---|---|']
    for r in sorted([r for r in rows if r['used'] == 'no'], key=lambda r: -r['bytes'])[:40]:
        lines.append('| %s | %.2f | %s |' % (r['path'], r['bytes'] / 1e6, r['tris']))
    lines += ['', '## 三角形最多的模型（前 25）', '', '| 文件 | 三角形 | 贴图 | MB | 引用 |', '|---|---|---|---|---|']
    for r in sorted([r for r in rows if r['kind'] == 'model' and isinstance(r['tris'], int)], key=lambda r: -r['tris'])[:25]:
        lines.append('| %s | %d | %s | %.2f | %s |' % (r['path'], r['tris'], r['images'], r['bytes'] / 1e6, r['used']))
    lines += ['', '## 内容完全相同的文件组', '']
    for h, v in sorted(dup.items(), key=lambda x: -len(x[1]))[:30]:
        lines.append('- ' + '，'.join(v))
    open(os.path.join(ROOT, 'docs', 'asset_inventory.md'), 'w').write('\n'.join(lines) + '\n')
    print('INVENTORY rows=%d dup_groups=%d' % (len(rows), len(dup)))

if __name__ == '__main__':
    main()

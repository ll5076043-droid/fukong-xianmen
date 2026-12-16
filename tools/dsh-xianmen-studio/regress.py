#!/usr/bin/python3
"""项目根目录：/usr/bin/python3 -I -u tools/dsh-xianmen-studio/regress.py <空的绝对输出目录>"""
import ctypes as ct
import errno
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter
from dataclasses import dataclass, field

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / 'build/xm-apk-tools/Godot_v4.7.2-stable_linux.x86_64'
REPORT = 'report.md'
# 显式名单，不执行未审阅的新增测试，也不因文件丢失悄悄缩减覆盖范围。
# 来自 run_all_tests.sh 和 regression_native.py 的独立离线 Godot 子项。
CASES = {
    'mobile_lod': 'MOBILE_LOD_ALL_PASS', 'v59_pray': 'V59_PRAY_ALL_PASS',
    'settings': 'SETTINGS_TEST_ALL_PASS', 'audio': 'AUDIO_TEST_ALL_PASS',
    'save': 'SUMMARY 35 / 35', 'slot': 'SLOT_TEST_ALL_PASS',
    'offline_settle': 'OFFLINE_SETTLE_ALL_PASS', 'codex': 'CODEX_TEST_ALL_PASS',
    'runtime_integration': 'RUNTIME_INTEGRATION_ALL_PASS 15',
    'operations_unit': 'OPERATIONS_UNIT_SUMMARY 38/38',
    'ai_security': 'AI_SECURITY_ALL_PASS 32',
    'ui_integration': 'UI_INTEGRATION_SUMMARY 57 PASS 0 FAIL',
    'ui_pick': 'UI_PICK_ALL_PASS 4',
}
for case in '''r1_interact r2_terrain r2_arch r2_glb r3_chars r4_defense r47_diag
               r5_play r5b_fx r6_ui r6c_ui v56_perf v23_audio v23_ui v25_sky
               v26_island v27_font v27_hud v29_play1 v30_raid v31_perf v32_arch
               v33_vfx v34_anim v35_material v36_props v37_weather v38_ui
               v39_cards v40_cards'''.split():
    CASES[case] = case.upper() + '_ALL_PASS'


def script(name):
    return 'tests/' + name + ('.gd' if name == 'operations_unit' else '_test.gd')


def offline():
    # Linux：本 CLI 及其子进程均不能建立出站连接或发送数据报；失败则不启动引擎。
    lib = ct.CDLL('libseccomp.so.2')
    lib.seccomp_init.restype = ct.c_void_p
    ctx = ct.c_void_p(lib.seccomp_init(0x7fff0000))  # SCMP_ACT_ALLOW
    if not ctx:
        raise RuntimeError('无法初始化离线策略')
    try:
        for call in (b'connect', b'sendto', b'sendmsg', b'sendmmsg'):
            number = lib.seccomp_syscall_resolve_name(call)
            if number < 0 or lib.seccomp_rule_add(ctx, 0x50000 | errno.ENETUNREACH, number, 0):
                raise RuntimeError('无法配置离线策略')
        if lib.seccomp_load(ctx):
            raise RuntimeError('无法启用离线策略')
    finally:
        lib.seccomp_release(ctx)


def copy_project(project):
    def copy(src, dst):
        if src.is_symlink():
            raise RuntimeError(f'项目含符号链接：{src.relative_to(ROOT)}')
        if src.is_dir():
            dst.mkdir(parents=True)
            for child in src.iterdir():
                copy(child, dst / child.name)
        elif src.is_file():
            shutil.copyfile(src, dst)
        else:
            raise RuntimeError(f'缺少常规文件：{src.relative_to(ROOT)}')

    project.mkdir()
    for path in ('project.godot', 'export_presets.cfg', 'icon.svg', 'main.gd', 'main.tscn', 'art', 'audio',
                 'core', 'data', 'fonts', 'models', 'scenes', 'textures',
                 'tests/fixtures', 'tests/scen'):
        copy(ROOT / path, project / path)
    for path in ('icon.svg.import', 'main.gd.uid', 'docs/assets-license.md'):
        if (ROOT / path).is_file():
            (project / path).parent.mkdir(exist_ok=True)
            copy(ROOT / path, project / path)
    for name in CASES:
        path = script(name)
        if not (ROOT / path).exists():
            continue  # 由对应分项明确报缺失
        copy(ROOT / path, project / path)
        # 仅替换测试副本的硬编码存档路径。单设 TMPDIR 无法重定向绝对路径。
        text = (project / path).read_text(encoding='utf-8')
        text = re.sub(r'(SaveData\.dir\s*=\s*)"/tmp/', r'\1OS.get_environment("TMPDIR") + "/', text)
        if '"/tmp/' in text or "'/tmp/" in text:
            raise RuntimeError(f'发现未隔离的临时路径：{path}')
        (project / path).write_text(text, encoding='utf-8')


def environment(home):
    home.mkdir(mode=0o700)
    env = {'HOME': str(home), 'LANG': 'C.UTF-8', 'PATH': '/usr/bin:/bin',
           'GODOT_SILENCE_ROOT_WARNING': '1'}
    for key in ('TMPDIR', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'XDG_RUNTIME_DIR'):
        (home / key).mkdir(mode=0o700)
        env[key] = str(home / key)
    return env


@dataclass
class Result:
    name: str
    code: int | None = None
    elapsed: float = 0
    marker: bool = False
    version: str = ''
    warnings: Counter = field(default_factory=Counter)
    failures: list = field(default_factory=list)

    def check(self, log, expected):
        with log.open(encoding='utf-8', errors='replace') as f:
            for raw in f:
                line = re.sub(r'\x1b\[[0-9;]*m', '', raw).strip()
                if line == expected:
                    self.marker = True
                if self.name == 'import' and line.startswith('Godot Engine v4.7.2.stable.'):
                    self.version = line.split(' - ')[0]
                if self.name == 'r47_diag' and line in ('ERROR: r47 probe error', 'WARNING: r47 probe warn'):
                    continue  # 测试本身注入的两条诊断
                if line.startswith('WARNING:') or re.fullmatch(r'ERROR: \d+ resources still in use at exit.*', line):
                    self.warnings[line] += 1
                elif ('SCRIPT ERROR' in line or line.startswith(('ERROR:', 'SHADER ERROR:', 'FAIL '))):
                    if len(self.failures) < 4:
                        self.failures.append(line[:180])
        if self.code not in (None, 0):
            self.failures.append(f'退出码 {self.code}')
        if not self.marker:
            self.failures.append('未见通过标记')


def run(project, logs, name, deadline):
    result = Result(name)
    start = time.monotonic()
    args = [str(GODOT), '--headless', '--path', '.']
    limit = min(deadline - start, 360 if name == 'import' else 60)
    if name == 'import':
        args += ['--import']
        expected = '[ DONE ] reimport'
    else:
        if name == 'v33_vfx':  # Tween 在第 2 帧取样，不能把主机建场景的停顿算入帧长。
            args += ['--fixed-fps', '60']
        args += ['--script', 'res://' + script(name)]
        expected = CASES[name]
    log = logs / (name + '.log')
    print(f'运行 {name}…')
    with log.open('xb') as stream:
        try:
            result.code = subprocess.run(args, cwd=project, env=environment(project.parent / name),
                                         stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT,
                                         timeout=limit).returncode
        except subprocess.TimeoutExpired:
            result.failures.append(f'超时（{limit:.0f} 秒）')
        except OSError as exc:
            result.failures.append(str(exc))
    result.elapsed = time.monotonic() - start
    result.check(log, expected)
    if name == 'import' and not result.version:
        result.failures.append('未检测到 Godot 4.7.2 稳定版')
    if name == 'import' and not (project / '.godot/global_script_class_cache.cfg').is_file():
        result.failures.append('未生成脚本类缓存')
    print(f'{name}：' + ('失败：' + '；'.join(result.failures) if result.failures else '通过'))
    return result


def report(out, results, elapsed, error):
    failed = sum(bool(r.failures) for r in results)
    skipped = list(CASES)[max(0, len(results) - 1):]
    warnings = sum(r.warnings.total() for r in results)
    names = [r.name for r in results if r.failures]
    brief = ('（' + '、'.join(names[:5]) + ('等' if len(names) > 5 else '') + '）') if names else ''
    summary = (f'离线回归{"失败" if failed or error or skipped else "通过"}：含导入 {len(results)-failed} 项通过，'
               f'{failed} 项失败{brief}，计划内 {len(skipped)} 脚本未运行，{warnings} 条警告，{elapsed:.1f} 秒。报告：{REPORT}')
    lines = ['# 浮空仙门 · Godot 4.7.2 离线回归', '', summary, '']
    if results and results[0].version:
        lines += [results[0].version, '']
    if error:
        lines += [f'**流程错误**：{error}', '']
    if skipped:
        lines += ['**计划内未执行**：' + '、'.join(skipped), '']
    lines += ['## 明细', '', '| 项目 / 日志 | 结果 | 退出码 | 标记 | 耗时 (s) | 警告 |',
              '|---|---|---:|---|---:|---:|']
    for r in results:
        label = '资源导入' if r.name == 'import' else script(r.name)
        lines.append(f'| [{label}](logs/{r.name}.log) | {"失败" if r.failures else "通过"} | '
                     f'{r.code if r.code is not None else "—"} | {"✓" if r.marker else "缺失"} '
                     f'`{CASES.get(r.name, "[ DONE ] reimport")}` | {r.elapsed:.2f} | {r.warnings.total()} |')
    lines += ['', '## 失败与警告', '']
    for r in results:
        for msg in r.failures:
            lines.append(f'- **{r.name} 失败**：`{msg}`')
        for msg, count in r.warnings.items():
            lines.append(f'- {r.name} 警告 ×{count}：`{msg}`')
    if not failed and not warnings:
        lines.append('无分项失败或警告。')
    lines += ['', '## 方法与未覆盖范围', '',
              '- 只复制项目运行资源与白名单测试，重新导入；各项独立 HOME、XDG、TMPDIR，副本中硬编码的 /tmp 存档目录重定向至各自 TMPDIR。',
              '- 导入要求 4.7.2 稳定版和新建类缓存。脚本要求完整通过标记。超时、非零退出、脚本错误或非预期引擎错误均判失败。',
              '- 仅 v33_vfx 使用 `--fixed-fps 60` 固定动画步长，避免建场景耗时影响第二帧取样；未测该项的实时帧长表现。',
              '- r47_diag 主动注入的 probe error / warn 不计；退出时 resources still in use 按原生门禁口径单列为清理警告，保留原日志。',
              '- 不是完整 run_all_tests.sh：未跑 ai_live、ai_http、ai_controller（包括本机 HTTP mock）、Java/Android、设备或联网测试。ai_security 仅本地逻辑。',
              '- 未做外部 JS 对照（3a、2e、world_* 等）、全项目 gd_check、ui_render 截图及真实帧率、显卡或扬声器验证。仅运行上表列出的无界面项。', '']
    with (out / REPORT).open('x', encoding='utf-8') as f:
        f.write('\n'.join(lines))
    print(summary)
    return int(bool(failed or error or skipped))


def main():
    if len(sys.argv) != 2 or Path.cwd() != ROOT:
        raise ValueError(__doc__)
    out = Path(sys.argv[1])
    if not out.is_absolute() or out.resolve() != out or not out.is_dir() or any(out.iterdir()):
        raise ValueError('请指定已存在、不含符号链接的绝对空目录')
    rel = out.relative_to(ROOT / 'build')
    if not (rel.parts[0].startswith('xm-regress') or re.fullmatch(r'xm-studio-[\w-]+/test', str(rel))):
        raise ValueError('请选择 build/xm-regress* 或 build/xm-studio-*/test 下的输出目录')
    logs = out / 'logs'
    logs.mkdir()
    results = []
    error = ''
    start = time.monotonic()
    deadline = start + 840
    try:
        offline()
        if GODOT.resolve() != GODOT or not GODOT.is_file() or not os.access(GODOT, os.X_OK):
            raise RuntimeError('缺少可执行的本地 Godot 4.7.2')
        with tempfile.TemporaryDirectory(dir=out, prefix='.work-') as work:
            project = Path(work) / 'project'
            copy_project(project)
            for name in ('import', *CASES):
                if time.monotonic() >= deadline:
                    raise RuntimeError('达到 14 分钟总时限')
                result = run(project, logs, name, deadline)
                results.append(result)
                if name == 'import' and result.failures:
                    break
    except (OSError, RuntimeError) as exc:
        error = str(exc)
        print(f'流程错误：{error}')
    return report(out, results, time.monotonic() - start, error)


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError) as exc:
        print(f'离线回归无法完成：{exc}')
        sys.exit(2)

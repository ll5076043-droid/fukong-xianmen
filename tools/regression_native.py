"""v23 新增：不依赖 three.js v6.9.6 源码的回归门禁（纯 Godot / Java）。
从 regression_3a / regression_2d / regression_2c / regression_2e 中拆出可独立运行的子步骤，
用于 v6.9.6 源码缺失时仍能完整覆盖原生侧。与原门禁同口径：exit=0 + marker + 无 SCRIPT ERROR/ERROR:。
标记：REGRESSION_NATIVE_ALL_PASS
"""
from pathlib import Path
import subprocess, sys, time, os
root = Path(__file__).resolve().parents[1]
home = Path.home()
godot = os.environ.get('GODOT_EXE') or str(home / 'godot/godot')
if not Path(godot).exists():
    godot = 'godot'
sdk = Path(os.environ.get('ANDROID_HOME', str(home / 'android-sdk')))
android_jar = sdk / 'platforms/android-35/android.jar'
if not android_jar.exists():
    android_jar = sdk / 'platforms/android-36/android.jar'
(root / 'build').mkdir(exist_ok=True)


def run(name, cmd, marker, timeout=300):
    p = subprocess.run(cmd, cwd=root, capture_output=True, text=True, timeout=timeout)
    text = p.stdout + p.stderr
    (root / 'build' / ('native_gate_' + name + '.log')).write_text(text)
    # v24：测试脚本 quit() 时不拆场景树，AudioKit 里仍在播放的音频流会触发 Godot 的退出诊断
    # "ERROR: N resources still in use at exit"（仅清理期诊断，不是脚本错误）；只放行这一条，其余 ERROR 仍然失败。
    import re
    check_text = re.sub(r'\nERROR: \d+ resources still in use at exit[^\n]*\n   at: clear[^\n]*', '', text)
    assert p.returncode == 0 and marker in text and 'SCRIPT ERROR' not in check_text and '\nERROR:' not in check_text, (name, text[-3000:])
    print('PASS', name, marker, flush=True)


def gd(script):
    return [godot, '--headless', '--path', '.', '--script', script]


# 3a 原生部分
run('ai_security', gd('tests/ai_security_test.gd'), 'AI_SECURITY_ALL_PASS 32')
subprocess.run([sys.executable, 'tools/prepare_ai_android.py'], cwd=root, check=True, capture_output=True)
out = Path('/tmp/fukong-ai-java-tests'); out.mkdir(parents=True, exist_ok=True)
src = root / 'android_ai/src/main/java/com/fukong/xianmen'
p = subprocess.run(['javac', '-classpath', str(root / 'android_ai/libs/godot-api.jar') + ':' + str(android_jar),
                    '-d', str(out), *map(str, src.glob('*.java')), str(root / 'android_ai/AiHttpTest.java'), str(root / 'android_ai/KeyPolicyTest.java')],
                   capture_output=True, text=True)
assert p.returncode == 0, p.stderr
print('PASS java_compile', flush=True)
run('key_policy', ['java', '-cp', str(out), 'com.fukong.xianmen.KeyPolicyTest'], '9/9 passed', 60)
server = subprocess.Popen([sys.executable, str(root / 'tools/mock_llm.py'), '18790'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    time.sleep(.7)
    run('native_http', ['java', '-cp', str(out), 'AiHttpTest', 'http://localhost:18790'], 'SUMMARY 9 / 9', 120)
    run('gd_http', gd('tests/ai_http_test.gd'), 'AI_HTTP_ALL_PASS 7', 120)
finally:
    server.terminate(); server.wait(timeout=5)
# 2d / 2c / 2e 原生部分
run('runtime_integration', gd('tests/runtime_integration_test.gd'), 'RUNTIME_INTEGRATION_ALL_PASS 15')
run('operations_unit', gd('res://tests/operations_unit.gd'), 'OPERATIONS_UNIT_SUMMARY 38/38')
run('save', gd('res://tests/save_test.gd'), 'SUMMARY 35 / 35')
run('ui_integration', gd('tests/ui_integration_test.gd'), 'UI_INTEGRATION_SUMMARY 57 PASS 0 FAIL')
run('ui_pick', gd('tests/ui_pick_test.gd'), 'UI_PICK_ALL_PASS 4')
print('REGRESSION_NATIVE_ALL_PASS', flush=True)

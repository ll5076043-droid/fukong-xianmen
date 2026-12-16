"""Isolated debug-only Android export for the local 浮空仙门 checkout."""
import fcntl
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path('/home/ubuntu/projects/fukong-xianmen')
TOOLS = ROOT / 'build/xm-apk-tools'
SDK = TOOLS / 'sdk'
BT = SDK / 'build-tools/36.1.0'
EDITOR = TOOLS / 'Godot_v4.7.2-stable_linux.x86_64'
JAVA = Path('/usr/lib/jvm/java-17-openjdk-amd64')
APP = 'com.fukong.xianmen.debug'
GRADLE_HASH = 'f397b287023acdba1e9f6fc5ea72d22dd63669d59ed4a289a29b1a76eee151c6'


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def preflight():
    require(Path.cwd() == ROOT and TOOLS.resolve() == TOOLS, '请在项目根目录使用本地工具链')
    require((ROOT / 'android/.build_version').read_text().strip() == '4.7.2.stable', 'Android 模板版本已变化，请更新工具链')
    for path in [JAVA / 'bin/java', EDITOR, BT / 'aapt2', BT / 'apksigner', BT / 'zipalign',
                 SDK / 'platforms/android-36/android.jar', TOOLS / 'gradle-bin.zip',
                 TOOLS / 'templates/android_source.zip', ROOT / 'android/plugins/FukongAI-release.aar']:
        require(path.is_file(), f'缺少 {path}')
    require(shutil.disk_usage(TOOLS).free > 3 * 1024**3, '可用空间不足 3 GiB')
    require(digest(TOOLS / 'gradle-bin.zip') == GRADLE_HASH, 'Gradle 校验失败')
    require(digest(TOOLS / 'templates/android_source.zip') == 'a15416b528efb0a19a7d187e4d9f4e5336d0689144b111329fb4bd12c4447ad3', 'Android 模板校验失败')
    require(digest(EDITOR) == '8d106cbe6144c2dc7e881d61d2429c1a8a76e6b22ef48bd5e48dcf934953f71e', 'Godot 校验失败')


def stage(src):
    src.mkdir()
    for name in ('art', 'audio', 'core', 'data', 'fonts', 'models', 'scenes', 'textures', 'android/plugins'):
        shutil.copytree(ROOT / name, src / name, symlinks=True)
    require(not any(p.is_symlink() for p in src.rglob('*')), '资源目录不能包含软链接')
    for name in ('icon.svg', 'icon.svg.import', 'project.godot', 'main.tscn', 'main.gd', 'main.gd.uid', 'android/.build_version'):
        shutil.copyfile(ROOT / name, src / name)
    preset = (ROOT / 'export_presets.cfg').read_text().split('[preset.1]')[0]
    require('name="Android"' in preset and 'plugins/FukongAI=true' in preset, 'Android 预设或插件已改变')
    preset = re.sub(r'^(custom_template/|keystore/|gradle_build/gradle_build_directory|gradle_build/android_source_template).*$', '', preset, flags=re.M)
    for key, value in {'package/unique_name': f'"{APP}"', 'package/name': '"浮空仙门·测试"',
                       'package/signed': 'true', 'include_filter': '"*.txt,*.json"'}.items():
        preset, n = re.subn('^' + re.escape(key) + '=.*$', key + '=' + value, preset, flags=re.M)
        require(n == 1, f'导出预设异常：{key}')
    (src / 'export_presets.cfg').write_text(preset)
    project = src / 'android/build'
    with zipfile.ZipFile(TOOLS / 'templates/android_source.zip') as archive:
        archive.extractall(project)
    (project / '.gdignore').touch()
    (project / 'gradlew').chmod(0o755)
    props = project / 'gradle/wrapper/gradle-wrapper.properties'
    props.write_text(re.sub('^distributionUrl=.*$', 'distributionUrl=' + (TOOLS / 'gradle-bin.zip').as_uri(), props.read_text(), flags=re.M) + '\ndistributionSha256Sum=' + GRADLE_HASH + '\n')
    with (project / 'gradle.properties').open('a') as out:
        out.write('\norg.gradle.jvmargs=-Xmx1152m -XX:ActiveProcessorCount=2\norg.gradle.workers.max=2\norg.gradle.daemon=false\n')
    return re.search(r'^version/code=(\d+)$', preset, re.M)[1], re.search(r'^version/name="([^"]+)"$', preset, re.M)[1]


def environment(work):
    config = work / 'config/godot'
    config.mkdir(parents=True)
    (config / 'editor_settings-4.7.tres').write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        f'export/android/android_sdk_path = "{SDK}"\nexport/android/java_sdk_path = "{JAVA}"\n')
    templates = work / 'data/godot/export_templates'
    templates.mkdir(parents=True)
    (templates / '4.7.2.stable').symlink_to(TOOLS / 'templates')
    return {k: str(v) for k, v in dict(HOME=work, PATH=f'{JAVA}/bin:/usr/bin:/bin', LANG='C.UTF-8',
        XDG_CONFIG_HOME=work/'config', XDG_CACHE_HOME=work/'cache', XDG_DATA_HOME=work/'data',
        JAVA_HOME=JAVA, ANDROID_HOME=SDK, ANDROID_SDK_ROOT=SDK, ANDROID_USER_HOME=TOOLS/'android-user',
        GRADLE_USER_HOME=TOOLS/'cache', GODOT_SILENCE_ROOT_WARNING='1').items()}


def build(work, output):
    src = work / 'game'
    code, version = stage(src)
    env = environment(work)
    apk = work / 'test.apk'
    log = output / 'build.log'

    notices = []

    def run(*args):
        result = subprocess.run(args, env=env, cwd=src, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
        text = re.sub(r'\x1b\[[0-9;]*m', '', result.stdout)
        with log.open('a') as f:
            f.write(text + '\n')
        errors = []
        completed = False
        for line in text.splitlines():
            if '--stats' in args and line == 'STATS_DONE':
                completed = True
            if completed and re.match(r'^(ERROR: \d+ resources still in use|WARNING: \d+ ObjectDB instances were leaked) at exit ', line):
                notices.append(line.split(' (')[0])
            elif line.strip().startswith(('SCRIPT ERROR:', 'ERROR:', 'FAILURE:')):
                errors.append(line)
        require(not result.returncode and not errors, '\n'.join(errors[:3]) or f'{Path(args[0]).name} 退出码 {result.returncode}')
        return text

    print('导入游戏资源')
    run(EDITOR, '--headless', '--import')
    print('无界面检查宗门和九州')
    stats = run(EDITOR, '--headless', '--quit-after', '200', '--', '--stats')
    require(all(k in stats for k in ('STATS scene=sect', 'STATS scene=map', 'STATS_DONE')), '场景检查未完成')
    print('Godot 导出与 Gradle 编译')
    run(EDITOR, '--headless', '--export-debug', 'Android', apk)
    print('核验签名、对齐、包名、版本与资源')
    run(BT / 'apksigner', 'verify', '--verbose', apk)
    run(BT / 'zipalign', '-c', '-P', '16', '4', apk)
    info = run(BT / 'aapt2', 'dump', 'badging', apk)
    for marker in [f"package: name='{APP}'", f"versionCode='{code}'", f"versionName='{version}'",
                   "minSdkVersion:'24'", "targetSdkVersion:'35'", 'application-debuggable']:
        require(marker in info, f'APK 属性不符：{marker}')
    require("native-code: 'arm64-v8a'" in info.splitlines(), 'APK 必须仅含 ARM64')
    permissions = set(re.findall(r"^uses-permission[^:]*: name='([^']+)'", info, re.M))
    require(permissions == {'android.permission.INTERNET', 'android.permission.VIBRATE'}, 'APK 权限与预期不符')
    policy = run('python3', ROOT / 'tools/check_apk_network.py', '--aapt2', BT / 'aapt2', apk)
    require('APK_NETWORK_POLICY_OK' in policy, 'APK 明文策略未通过')
    with zipfile.ZipFile(apk) as z:
        require(z.testzip() is None, 'APK 压缩数据损坏')
        require('assets/legacy.html' not in z.namelist(), 'APK 中有已停用的旧版迁移资源')
        require(any(b'Lcom/fukong/xianmen/FukongAI;' in z.read(n) for n in z.namelist() if n.endswith('.dex')), '缺少 FukongAI')
        for name in ('assets/project.binary', 'lib/arm64-v8a/libgodot_android.so'):
            require(name in z.namelist(), f'缺少 {name}')
    final = output / f'fukong-xianmen-v{code}-debug.apk'
    report = (f'测试包 {version}（{code}）· ARM64 · {apk.stat().st_size / 1048576:.1f} MiB\n'
              f'{APP} · 最低 API 24，目标 35\n'
              '调试签名、对齐、权限和 FukongAI 打包校验通过；APK_NETWORK_POLICY_OK。\n'
              '宗门和九州已在无界面模式下运行，未做真机验证。\n'
              f'APK：{final.relative_to(ROOT)}\nSHA-256: {digest(apk)}')
    if notices:
        report += '\n场景退出异常：' + '；'.join(notices)
    report += f'\n日志：{log.relative_to(ROOT)}'
    shutil.copyfile(apk, final)
    (output / 'report.txt').write_text(report + '\n')
    return report


def main():
    os.umask(0o077)
    print('校验项目与构建工具')
    preflight()
    with (TOOLS / 'build.lock').open('a') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError('已有构建任务运行中') from None
        output = Path(tempfile.mkdtemp(prefix='xm-apk-', dir=ROOT / 'build'))
        print('输出目录：' + str(output.relative_to(ROOT)))
        with tempfile.TemporaryDirectory(prefix='work-', dir=output) as tmp:
            work = Path(tmp)
            require(work.resolve() == work and work.parent == output, '工作目录异常')
            report = build(work, output)
        print('OK\n' + report)


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        raise SystemExit(str(error))

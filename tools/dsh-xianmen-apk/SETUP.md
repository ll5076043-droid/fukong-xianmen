# 浮空仙门 · APK 自动构建

在 `/home/ubuntu/projects/fukong-xianmen` 根目录、DSH 完全访问模式下，输入 `/xmapk` 启动后台构建，`/xmapk status` 查看进度或最近一次结果。代理入口 `xianmen_apk` 使用 `start`、`status`。一次只运行一个任务，限时 20 分钟；插件停止会中断构建。插件重载后，`/xmapk status` 可读取 `build/xm-apk-*/` 中最近一份仍有对应 APK 的成功报告。历史报告不是对当前代码的重新验证，失败状态不跨重载保留。

- 构建当前工作区的临时副本（含尚未提交的游戏改动），不运行正式发布脚本。输出独立包名 `com.fukong.xianmen.debug` 的 ARM64 调试包。签名仅用于开发；不是正式版更新包。不会推送或安装到设备。
- Godot 无界面运行宗门和九州，要求两个场景的统计和完成标记，脚本错误将中断打包。完成标记后的 ObjectDB 和资源未释放诊断单列为退出异常。并非真机或帧率测试。
- 成功目录包括 APK、`report.txt`、`build.log`。签名、对齐、包名、版本、SDK、权限、ABI、压缩包及 FukongAI 打包内容须通过校验；这不能确认插件在手机上的运行状态。失败时先查同一目录的日志。

## 本机依赖

Linux x86_64、Python 3.11+、OpenJDK 17（`/usr/lib/jvm/java-17-openjdk-amd64`）。本地工具保存在 Git 忽略的 `build/xm-apk-tools/`；清理 build 前请保留此目录。首次 Gradle 编译可能需要从 Google 和 Maven 下载依赖，预留至少 3 GiB 空闲空间。

- `Godot_v4.7.2-stable_linux.x86_64` 和 `templates/android_source.zip`、`templates/android_debug.apk`、`templates/android_release.apk` 来自 Godot 4.7.2 stable 官方 Linux 编辑器与导出模板。
- `gradle-bin.zip` 为 Gradle 8.11.1 bin 原始发行包。构建前会校验编辑器、Android 源模板和 Gradle 的 SHA-256。
- `sdk/` 包含 Android SDK Platform 36、Build Tools 36.1.0、Platform Tools。使用已授权的本地 SDK。`cache/` 和 `android-user/` 供构建工具使用。

可在根目录运行 `timeout 1200 /usr/bin/python3 -I -u tools/dsh-xianmen-apk/build.py` 独立排查。插件使用固定项目路径；迁移工作区时需同步更新 JS 和 Python 的根目录，并重新部署本地工具链。

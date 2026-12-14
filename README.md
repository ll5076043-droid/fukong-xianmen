# 浮空仙门 Godot 版 APK 存档（v30 – v60）

每个版本一个文件夹 `vXX-版本名/`。

- 小于 95 MB 的包直接是 `.apk`，下载即可安装。
- 大于 95 MB 的包（GitHub 单文件上限 100 MB）切成 `.apk.part00`、`.apk.part01`，下载两段后合并：
  - Windows：`copy /b 文件.apk.part00 + 文件.apk.part01 文件.apk`
  - macOS / Linux / Termux：`cat 文件.apk.part* > 文件.apk`
- 每个文件夹里的 `SHA256.txt` 是合并后完整 APK 的校验值。

three.js 旧版 APK（v6.2.1 – v6.9.6）在 `apk-archive` 分支。

# 浮空仙门 · Godot 4.7.2 样机（阶段 1）

和 `fukong-app`（three.js 正式版）完全独立。只有宗门与大地图两个静态场景，不含逻辑、存档、AI。

- `models/`：由 `tools/decompress_glb.cjs` 从 `~/art-assets/models` 解压 meshopt/量化后得到（原创素材，见 art-assets/LICENSE-ASSETS.md）。
- `fonts/wenkai.ttf`：霞鹜文楷子集（SIL OFL 1.1，见 `fonts/OFL.txt`），由 woff2 转 ttf（精简模板关闭了 brotli）。
- 合批：`core/composer.gd` 按材质合并静态网格；军队与旗帜用 MultiMesh。
- 包名 `com.fukong.xianmen.probe`，不会覆盖正式版。签名不在本仓库。

## 版本标签

每个交付版本都有 tag（v<versionCode>-<versionName>），APK 在 Releases。当前最新：v51-8.14.4（分支 r4-defense = main）。

# 浮空仙门 · 截图与性能分析

在完全访问模式下于项目根目录输入 `/xmrender`。任务由插件后台运行，再输入 `/xmrender status` 查看进度、结果或失败原因。完成时保留 `shots/xm-*/` 中的两张图、报告与原始样本；状态仅保留至下次运行或插件重载。重载会中止未完成的任务。旧截图不会被覆盖。

本机依赖：Ubuntu 24.04 amd64，`/usr/local/bin/godot`、已导入的项目、Mesa GLX/llvmpipe、xauth、xkbcomp、libxfont2。使用项目本地 Xvfb，既不借用桌面会话，也不改系统软件。若清理过 `build`，请先检查 `build/xm-display` 不存在，然后在项目根目录恢复：

```sh
set -e
mkdir build/xm-display
(
  cd build/xm-display
  apt-get download 'xvfb=2:21.1.12-1ubuntu1.9'
  echo '2011271eabcc2eb460e99995c5ef26e46633e87d04f570e305b62f178f7b452c  xvfb_2%3a21.1.12-1ubuntu1.9_amd64.deb' | sha256sum -c -
  dpkg-deb -x 'xvfb_2%3a21.1.12-1ubuntu1.9_amd64.deb' .
)
```

升级 Xvfb 后须重新核实 Ubuntu 发行包和两个程序的 SHA-256，再更新 `render.js`。此插件只为本机项目路径配置。使用固定测试存档、暂停模拟和桌面软件渲染，适合观察场景及比较同一环境的绘制负载，不能据此推断手机帧率、功耗或显存占用。

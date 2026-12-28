# reports-7：任务7 模拟器冒烟（v24）
结果：**SMOKE_ALL_PASS 未达成 —— NOT_RUN**。
- /dev/kvm 不存在；/proc/cpuinfo 无 vmx/svm（沙盒无嵌套虚拟化）；Android emulator 与系统镜像未安装。内存约 2GB。无 KVM 时 x86 模拟器极慢到不可用，ARM 镜像更慢，故不尝试。
- 磁盘 42G 可用，磁盘不是瓶颈；瓶颈是 KVM。
- tools/smoke_emulator.sh 实际运行输出：`NOT_RUN: emulator binary missing …`（脚本会先检查 KVM，同样 NOT_RUN）。
- 未装任何模拟器环境，因此无需拆除；无模拟器截图（截图来自 Godot 桌面渲染，见各批报告）。
- 影响：API 24 / API 34|35 的 APK 安装、启动、WebGL/Vulkan 渲染、返回键、后台暂停音频均未在 Android 系统上验证。需要在有 KVM 的机器上运行 `tools/smoke_emulator.sh`，或真机侧载 output/fukong-xianmen-v24.apk。

# 浮空仙门 · 当前任务书收口状态（2026-12-16）

## 原任务书开发主线：第 5 轮人物动作与生活行为（进行中）

地面入岗和灵田轮作已完成本批验收。修复旧角色资源在 Godot 4.7.2 下骨架路径为空导致的双臂平举；男女各六网格的实际蒙皮引用均有回归，R3 65/65、其余四组定向测试通过。最终 4.7.2 软件 OpenGL 宗门实拍已逐格核验，见[实拍与测试报告](reports-r5-life.md)。下一批接御剑落地入岗；第 5 轮未整体完成，Android / 真机画面及 Vulkan Mobile 未验收。

## 既有外观、设备与发布工作记录（非本批重跑）

1. 第四轮人物近景精修：角色烘焙、发饰、眉形、领口、裙摆骨骼、鞋面拆分；男女场景实装。
2. 下一轮人物表现优化：布料 shader 高光/背光收敛、皮肤高光收敛；打坐仅隐藏鞋面；预览输出路径和状态记录修复。
3. 角色与移动端验证：R3 `49 checks, 0 fails`；MOBILE_LOD `60/30/0`；字体门禁 `14/14`。
4. 完整本地门禁：原生回归 `REGRESSION_NATIVE_ALL_PASS`；作用域 gd_check `155 checked, error_count=0`；完整套件 `RUN_ALL_TESTS_PASS_EXCEPT_NOT_RUN 14`，Xvnc fallback UI render 通过。
5. Godot 4.7.2 隔离离线回归：44 项通过、0 项失败。仍有退出期资源清理和导入警告，已记录未作为脚本失败。
6. 调试 APK 构建：ARM64、v59/8.20.0、target 35、min 24、仅 INTERNET+VIBRATE；包名为隔离 debug 包 `com.fukong.xianmen.debug`，SHA-256 见 `build/xm-apk-jkwoztw5/report.txt`。
7. 上架清单、软著清单、设备验收表已写入 `docs/release-checklist.md` 与 `reports-6-device.md`。

## 未完成且需要所有者/外部环境

- 真机任务 6：没有设备，未验证覆盖安装读档、帧率、触控、安全区、音频听感和振动。
- 模拟器任务 7：本机无 `/dev/kvm`，API 24/34/35 均未运行。
- 正式上架任务 10：没有正式 release/upload keystore、Play App Signing 配置、开发者名称和邮箱；当前只有调试 APK，不能冒充正式 AAB。
- three.js v6.9.6 对照：本机缺少对照源码，因此 14 个 world/3a/2e 步骤明确 `STEP_NOT_RUN`。
- Android AAB：已提供 `tools/build_debug_bundle.sh` 作为可重复的本地 APK 前置检查；正式 AAB 需在 release/Play 签名资料到位后由 Android Gradle 工程以 `export_format=aab` 构建并签名。

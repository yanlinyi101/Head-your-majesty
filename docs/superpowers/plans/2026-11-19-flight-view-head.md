# 飞行视野与鹰头朝向实施计划

> 使用 subagent-driven-development 执行实现，主代理负责真实镜头画面与回归，独立代理先审规格再审实现质量。当前脏工作区保留，不创建提交。

**Goal:** 飞行镜头平滑升高且角色不被 HUD 遮挡，横卧时鹰头自然抬起向前看。

**Architecture:** PlayerController 基于已有鹰空中状态调节镜头高度/臂长，保持 yaw/pitch 与飞行输入不变；EagleParts 在同步既有骨骼后围绕头骨颈部挂点补偿躯干俯仰。CatVisual 仅提供必要的动作状态，不修改猫骨骼或物理动力学。

**Tech Stack:** Godot 4.6.2、GDScript，固定 60 FPS 行为回归和实际场景渲染。

## 1. 基线与行为实现

- [x] 保存 6 个相关产品文件及 SHA-256 到 `artifacts/flight-view-head-2026-11-19/before/`，捕获滑翔/Ultra/俯冲原玩家镜头与侧视图。
- [x] 新建 `tests/test_flight_view_head.gd`，复现稳定飞行镜头无附加高度、头部视线向下。测试真实玩家控制器、Imported Eagle Head 的实际骨骼变换，不以新状态变量代替行为。
- [x] `scripts/characters/player_controller.gd`：在已有相机更新处对额外高度和 SpringArm 长度平滑插值；保存原始镜头参数。仅鹰空中状态生效，普通跳跃不触发；输入失活仍随角色更新视野，结算冻结不滑回，重生清理。保持现有输入、举手与飞行方向计算。
- [x] `scripts/characters/eagle_parts.gd` 与必要的 `cat_visual.gd` 调用点：以当前躯干姿态补偿鹰头俯仰，保持头骨挂点与缩放；落地/摔倒恢复，冻结保留，重生清零，不改变猫头/空头/戴冠。先验证模型骨骼坐标，再选择补偿方向。
- [x] 运行专项并保留 RED/GREEN 证据。覆盖滑翔、单翼、Ultra、俯冲、着地、换头、冻结/重生及镜头鼠标/手柄/暂停/分屏隔离；不修改旧回归阈值。

专项命令：`godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_flight_view_head.gd`；要求退出 0、明确 PASS、无 ERROR。

## 2. 画面、复验与收口

- [x] 主代理 `artifacts/flight-view-head-2026-11-19/capture.gd` 原始 Space/Q/C/W 输入，使用实际玩家相机与同一时刻侧视相机，捕获三种动作及落地。比较固定位置的基线画面，按遮挡结果调校距离并记录；补本地双人镜头隔离画面。
- [x] 独立审查规格符合性，再审代码质量和状态清理；修复后复验。
- [x] 使用本轮 `run_acceptance.py` 复跑上批 39 个入口加新专项；重点检查鼠标举头、换头、鹰爪、空中动作、local_input/local_players 及 F5/F7 重建。分别保存本轮日志，保留旧证据。
- [x] 更新规格最终参数、README、验收记录、项目看板 R26，标明工程自动化与真人手感边界。

最终结果：40/40 自动回归、5/5 图形入口；新专项 103 项检查，独立探针 13 项检查。初版漏掉的正俯仰后拉下降量已用失败用例复现并补偿，分屏捕获读取时机已修正；详见[最终验收与对照图](../../flight-view-head-verification-2026-11-19.md)。

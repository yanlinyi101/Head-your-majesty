# 飞行镜头与鹰头朝向验收

日期：2026-11-19。Godot 4.6.2。**已完成：主代理在最终产品定稿后重新执行 40/40 自动回归、5/5 图形入口，全部退出 0、无 ERROR；新专项含 103 项检查。独立规格与代码审查无遗留问题。**

## 最终行为与测量

- 飞行镜头支点基础抬高 1.2 米，SpringArm 从 5.5 米平滑延长至 8.0 米；向上看时补偿后拉带来的下降分量。落地平滑回到原构图，普通跳跃不触发。
- 鹰头围绕导入骨骼的颈部挂点补偿真实躯干俯仰，身体横卧时向前看，收身时自然恢复。猫头、空头和戴冠不应用鹰头补偿，冻结保留当前姿态。
- 失焦或 Esc 后镜头继续跟随角色；结算后不再写入身体转向，保持已冻结的身体、头部与镜头。鼠标/手柄输入角度、FOV、举手阈值及飞行方向计算保持原规则。

| 项目 | 最终实测 |
|---|---|
| 滑翔 / 单翼 / Ultra / 俯冲 | 鹰头前向误差 0° / 0.216° / 0° / 0.795°；转向 90° 后误差 0.535° |
| 颈部挂点与缩放 | 最大挂点偏差 0.000004 米，缩放误差 0；未改模型和骨架资产 |
| 镜头不同俯仰 | 俯仰 -0.9 / -0.35 / 0 / +0.35 / +1.1 时，相对同俯仰原构图增高 3.158 / 2.057 / 1.200 / 1.200 / 1.200 米 |
| 过渡连续性 | 固定 60 FPS 下，实际相机最大高度变化 0.171 米/帧；正常着地鹰头最大角度变化 3.188°/帧 |
| 镜头避障 | 独立真实挡墙探针：8.0 米回缩到 2.844 米，移除墙后恢复 8.0 米 |
| 生命周期 | 着地、无爪摔倒、猫/空头/戴冠、重生、结算冻结、Esc/失焦与重新激活均通过；换猫头但鹰翼仍在飞行时保留飞行镜头 |

主代理[最终 40 项回归](../artifacts/flight-view-head-2026-11-19/regression.txt)，包含上一轮 39 个入口和本轮新专项。独立审查另运行新专项 103 项、不同俯仰/墙体探针 13 项，以及原鹰空中姿态、换头、鼠标举头、本地输入回归：[独立探针结果](../artifacts/flight-view-head-2026-11-19/review-probe-final.log)。

## 基线

原 PlayerController 将相机支点固定在角色上方 1.2 米，鹰头骨骼直接复制躯干相对姿态。横卧后脸朝地面，镜头没有提供飞行专用构图。

已用实际 F7 练习场、1280×720、固定 60 FPS、默认 yaw=0/pitch=-0.35、原始 Space/Q/C/W 输入捕获修复前滑翔、Ultra、俯冲及落地。水平段三种动作相机支点高度均为 1.200 米，躯干屏幕 Y 分别 501.03、500.62、491.43。基线捕获退出 0，无 ERROR。

[原玩家视野](../artifacts/flight-view-head-2026-11-19/before-glide-player.png) · [原侧视鹰头](../artifacts/flight-view-head-2026-11-19/before-glide-side.png)。原始产品快照共 6 文件，含 SHA-256：[清单](../artifacts/flight-view-head-2026-11-19/before/manifest.json)。

本轮只改 `player_controller.gd`、`eagle_parts.gd`、`cat_visual.gd`；R25 的 `character_actor.gd`、`physical_rig.gd`、`head_abilities.gd` 与快照逐字一致。六份快照哈希再次核对一致。

## 实际画面与修复过程

五个图形入口分别为：三种飞行动作捕获、双人分屏捕获、快速重置、装配重置、本地输入。均在 Compatibility 渲染下退出 0、无 ERROR：[最终图形日志](../artifacts/flight-view-head-2026-11-19/graphics.txt)。原始 Space/Q/C/W、手柄 Start/A 等输入走实际控制器；单人使用游戏相机，侧面使用暂停同一瞬间的观察相机。

| 画面 | 证据 |
|---|---|
| 飞行视野前后 | [原构图](../artifacts/flight-view-head-2026-11-19/before-glide-player.png) · [新构图](../artifacts/flight-view-head-2026-11-19/glide-player.png) · [Ultra 视野](../artifacts/flight-view-head-2026-11-19/ultra-player.png) |
| 鹰头朝向前后 | [原低头姿态](../artifacts/flight-view-head-2026-11-19/before-glide-side.png) · [抬头向前](../artifacts/flight-view-head-2026-11-19/glide-side.png) · [俯冲抬头](../artifacts/flight-view-head-2026-11-19/dive-side.png) |
| 恢复与多人 | [落地恢复](../artifacts/flight-view-head-2026-11-19/glide-landed.png) · [仅一人飞行](../artifacts/flight-view-head-2026-11-19/split-one-flying.png) · [双人飞行](../artifacts/flight-view-head-2026-11-19/split-both-flying.png) |

同一位置与默认视角下，滑翔前方 10 米地面参考点屏幕 Y 从 552.18 移至 542.89，远离底部 HUD；新构图躯干 Y 为 494.18，头、身体、翼爪均完整可见。单人三种动作躯干 Y 为 487.61–494.18。分屏中飞行支点各自高于角色 2.4 米，站地玩家保持 1.2 米；分屏相机与各自源相机在绘制时变换完全一致。

修复前新行为测试确实失败：四种飞行鹰头前向误差约 91–96°，镜头增高 0，失焦镜头停止跟随，结算时身体冻结可被控制器覆盖；见[初始失败](../artifacts/flight-view-head-2026-11-19/red.log)。独立审查又发现后拉镜头在正俯仰会抵消抬高量，+1.1 时反降 1.028 米；增加高度补偿并先复现后修复，见[仰视失败证据](../artifacts/flight-view-head-2026-11-19/red-look-range.log)与[最终专项输出](../artifacts/flight-view-head-2026-11-19/green.log)。

分屏捕获首轮在 `process_frame` 信号恢复时读取相机，早于管理器的 `_process` 同步，误报源相机与分屏相机不同步。改在 `frame_post_draw` 后检查，保持严格变换相等断言，最终通过；[首轮夹具日志](../artifacts/flight-view-head-2026-11-19/graphics-before-split-timing-fix.txt)保留用于追溯。

## 复验入口

```powershell
python artifacts/flight-view-head-2026-11-19/run_acceptance.py
python artifacts/flight-view-head-2026-11-19/run_acceptance.py --graphics
```

前者为 40 个回归入口；后者为 5 个图形入口。测试与图形文件均保存在本轮目录，不覆盖前轮验收日志。

## 边界

工程验收覆盖当前混合物理角色与既有输入规则，不改变 R25 落地、抓头、合法性或技能速度。极限手动视角允许玩家主动看向角色之外，不强制改视角。镜头高度和距离的舒适度、实体手柄手感仍需真人试玩；本轮没有提交仓库或改动美术资产。

[规格](superpowers/specs/2026-11-19-flight-view-head-design.md) · [计划](superpowers/plans/2026-11-19-flight-view-head.md) · [独立评审](superpowers/specs/2026-11-19-flight-view-head-design-review.md) · [看板](project-progress-board.md)。

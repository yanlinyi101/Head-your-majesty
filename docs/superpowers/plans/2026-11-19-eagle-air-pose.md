# 鹰空中姿态实施计划

> 使用 subagent-driven-development，由实现子代理完成相互依赖的角色与刚体姿态，主代理和独立审查复验。复用现有未提交工作区，不创建 Git 提交。

**Goal:** 鹰飞行/俯冲身体水平，有鹰后爪则接地前收身后肢落地，否则摔倒。

**Architecture:** 在现有 CharacterActor 中协调鹰空中姿态与着地过渡；PhysicalRig 通过既有约束/力矩驱动真实上身与四肢。保留速度、输入和其他状态机规则。头部/镜头朝向与横卧身体的前进方向区分，防止水平身体令向前向量投影变零。

**Tech Stack:** Godot 4.6.2、GDScript，已有行为测试与图形捕获。

## 1. 复现与实现

- [x] 保存 `character_actor.gd`、`physical_rig.gd`、`character_abilities.gd`、猫鹰视觉与相关测试的本轮前快照；修改携物碰撞前追加 `head_abilities.gd`，共 9 文件，SHA-256 全部复核一致。
- [x] 新建 `tests/test_eagle_air_pose.gd`：先验证目前滑翔/Ultra/俯冲未横卧，且接地前没有收身，记录失败。
- [x] 修改 `scripts/characters/character_actor.gd`：跟踪本次鹰空中姿态，使用运动方向和可落地表面距离协调平滑角度；在实际着地时选择有爪站稳/无爪摔倒；清理取消/重生/冻结状态。普通飞扑方向仍取水平朝向。
- [x] 修改 `scripts/characters/physical_rig.gd`：空中停止步态，后肢准备落地，鹰翼展开但抓持优先；用现有约束跟随身体，不逐帧传送四肢。
- [x] 修复真实国王头携带边界：落点预测排除自身持物，`scripts/characters/head_abilities.gd` 对携带物与两条后肢加入临时碰撞例外；放手、着地、转手、换爪后清理。
- [x] 测试单/双鹰后爪、无爪、单翼/双翼、Ultra 到时、松开展翼、换件/戴冠/重生/冻结、墙与平台边缘。保留原测试断言，图形夹具的混搭随机抽签修正原因写入验收。

专项命令：`godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_eagle_air_pose.gd`。要求退出 0、明确 PASS、无 ERROR。

## 2. 回归与图形

- [x] 运行 animal_motion、ultra_motion、head_abilities、air_lunge、air_lunge_input、hands、soft_torso、dive_recovery、local_input 等受影响回归，最终完整 39/39 入口通过，专项 142 项检查通过。
- [x] 新增本轮图形捕获：通过实际角色与动作输入记录横卧、落地前收身、有爪站稳、无爪摔倒与实体携头，共 8/8 场景通过；检查实际骨架和刚体，不仅检查逻辑标志。
- [x] 独立审查关闭问题，主代理复验；记录通过数与实际限制。
- [x] 更新 README、猫鹰玩法说明、本轮验收和项目看板；保留前轮验收记录。

完成记录：[2026-11-19 最终验收](../../eagle-air-pose-verification-2026-11-19.md)。真人手感和实体手柄继续待试玩。

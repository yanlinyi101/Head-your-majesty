# 试玩反馈修复实施计划

> **For agentic workers:** Use subagent-driven-development with independent review. Checkboxes represent verified results.

**Goal:** 修复可复现的 R 换头问题，改用无修饰键动作输入，补全跳跃接空中飞扑，扩大试玩地板面积 9 倍。

**Result:** 已交付。主代理 37/37 自动回归、8/8 图形入口通过；最终输入补测 4/4 通过，独立审查关闭遗留问题。[验收与原始证据](../../playtest-polish-verification-2026-11-17.md)。

**Architecture:** 延用现有角色状态机与真实抓持/头部流转。分开修改头部流程、角色动作/输入、场地几何；主代理整合 UI/文档与验收，不改既有核心架构。

**Tech Stack:** Godot 4.6.2、GDScript、现有 CharacterBody3D/刚体上身四肢。Luna 实现，主代理复验。当前工作区未提交资源完整保留，修改前 14 个相关文件快照在 `artifacts/playtest-polish-2026-11-17/before/`，不进行 Git 提交。

## 1. 换头复现与修复

文件：`scripts/game/main_game.gd`、必要的 `head_system.gd` / `animal_head.gd`；`tests/test_head_swap_input.gd`。

- [x] 使用真实手部关节，按 R 举起目标，检查猫→鹰、鹰→猫、动物→国王；记录旧头数量、槽位、是否携冠、关节和分数。
- [x] 修复已复现的戴冠→动物拒绝分支：按本次换头修复要求，旧国王头安全落到身侧、停分/解锁，新动物头装备；空手 R 以及 F6 戴冠头槽锁定不改变。
- [x] 复验单手/双手、另一手无关物件、重复物理帧、戴冠/掉头/重置和普通鹰爪计分。

## 2. 空中普通飞扑与键位

文件：`scripts/characters/character_actor.gd`、`player_controller.gd`、`project.godot`、`scripts/ui/hud.gd`；`tests/test_air_lunge.gd`、既有输入测试。

- [x] 先让“离地后 request_lunge”行为测试失败，验证当前地面判断丢弃请求。
- [x] 起扑区分地面/空中，空中不重复加竖直速度；增加每次离地一次限制，重生/冻结等路径清理。
- [x] 按用户最终选择映射 C 统一飞扑，空中鹰头转专属俯冲；移除 Ctrl/Shift/E；手柄 B 同步，X 保留鹰俯冲快捷键。
- [x] 真实事件覆盖按住 Space 再 C 的猫/鹰/无头路径、旧修饰键/E 无动作、暂停/失焦后无待执行动作。
- [x] 运行飞扑/猫翻正/鹰落地/Ultra/抓持/柔软上身专项，图形检查飞扑、接地、摔倒和起身。

## 3. 场地面积扩大

文件：`scenes/Arena.tscn`、`scenes/AbilityTestArena.tscn`；`tests/test_expanded_arenas.gd`。

- [x] 测试地板面积相对快照为 9 倍；先跑出旧尺寸失败。
- [x] 修改 Mesh/Shape 水平尺寸，保持高度及物理节点单位缩放。重接对战坡道，下层中心移至 z=24。
- [x] 验证扩展地面、外边界、网格/碰撞一致、出生/符文/头落点与坡道双向物理行走。
- [x] 复验实际 TeamMain/AbilityPlaytest、练习圆柱、模式切换与重置，捕获扩大后的总览和实际角色画面。

## 4. 最终收口

- [x] 独立检查规格与代码；修复问题并由主代理重跑相关回归。
- [x] 保留新旧测试结果区分，更新 README、最新规格、项目看板和本批验收文档。

统一运行方式：

```powershell
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_air_lunge.gd
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_expanded_arenas.gd
godot --path . --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 60 --quit-after 4000 -s res://tests/test_head_swap_input.gd
```

要求退出 0、明确 PASS/PASSED、无 ERROR。用真实输入和物理过程验证行为，不能只检查状态赋值。

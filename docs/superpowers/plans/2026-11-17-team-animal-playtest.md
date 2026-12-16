# 团队与猫鹰试玩接入实施计划

> **For agentic workers:** Use subagent-driven-development task by task, with independent specification and quality review. Checkboxes track actual acceptance, not code presence.

**Goal:** 在现有物理角色上完成可自由装配的猫鹰 2v2 试玩：先 1 玩家 + 3 BOT，再提供本地手柄参与入口。

**Architecture:** 保留原 `Main.tscn` 作为 1v1 物理回归夹具，新团队入口复用同一角色、戴头流程和计分器。装配数据仍只有五槽；简化鹰视觉随真实物理挂点移动。Ultra 复用已验证状态对象，动作效果进入角色物理过程，头部转移保持唯一物件与真实抓持引用。

**Tech Stack:** Godot 4.6.2 / GDScript / 现有 CharacterBody3D + 刚体四肢。实现使用可用 GPT-6 Luna；不提交、回滚或清理既有未提交工作。

## 已确认规则与接口

- 团队佩戴得分；游离国王头仅一名稳定持有者超过 0.25 秒后按半速得分。同人的手和普通鹰爪去重，多人（含同队及手/爪争持）暂停并重新等待稳定窗口；不同持有者不继承窗口或分数小数余量。普通鹰爪计分已获用户进一步确认。
- Ultra 生效者不能计分；戴冠立即结束 Ultra 并开始佩戴计分。原动物头仍掉出实体。
- L/R 抓取/猫钩爪；Space 跳跃/墙蹬、空中按住展翼；Ctrl 鹰头俯冲；F 普通鹰爪或鹰 Ultra 的唯一抓头；Q 释放存招；Shift 地面飞扑。友军飞扑不击倒/掉头。
- 五槽 `head/fore_left/fore_right/hind_left/hind_right`；值 `cat/eagle`，仅头可空。暂不做成长、强化、多回合、在线同步或正式羽毛模型。
- `CatVisual.get_head_mesh() -> MeshInstance3D` 返回当前动物头源；游离头沿用 `AnimalHead.set_visual`。猫躯干先作为共用基础身体，鹰头/翼/爪使用可辨识的简化几何，不把混搭基体当作正式完整鹰美术。
- 角色公开 `team_id` 与 `is_ultra_active() -> bool`，团队计分不依赖视觉动物类型。Ultra 状态不反向依赖 HUD。

## A：可见自由装配与鹰头生命周期

文件：`scripts/characters/eagle_parts.gd`、`cat_visual.gd`、`scripts/ui/assembly_panel.gd`、`scenes/AssemblyPanel.tscn`、`main_game.gd` 的头源选择、对应专项测试。

- [x] 写部件替换失败测试：左翼只替换左前肢，右猫臂仍在；单爪不影响另一脚；空头隐藏两种头。
- [x] 制作白头/黄喙、棕翼/羽片、黄爪的低面数简化 mesh；按现有骨骼/刚体挂点驱动，不另建物理碰撞层。
- [x] 自由装配面板列五槽、全猫/全鹰预设，F6 打开，选择时暂停试玩；戴冠时禁用头槽编辑，关闭后恢复输入，F5 清理暂停状态。
- [x] 主场景按当前头源掉落猫/鹰头，任何玩家可拾回换戴；物件释放/无头/越界规则复用。
- [x] 图形检查全猫、五鹰部件、左右混装、举手和掉头；对应生命周期测试 PASS。

## B：2v2 队伍、合法性与 BOT

文件：`scripts/game/match_controller.gd`、`main_game.gd`、`scripts/characters/bot_brain.gd`、`scripts/ui/hud.gd`、`scenes/TeamMain.tscn`；计分核心可与 A 的独立视觉文件并行，主场景接线顺序合并。

- [x] 写计分失败测试：0.25 秒窗口、双手去重、同队/敌队争持、持有人切换、佩戴优先、Ultra 阻断、到时截断。
- [x] 分离个人统计与团队总分；小数累积归属具体玩家，不能由换持有人转移；团队胜负和同分明确。
- [x] 新团队场景四名角色、两队出生点及醒目标识；BOT 抢游离头、追敌方佩戴者、队友持头时协防，禁止主动攻击队友。
- [x] HUD 显示两队合法性、戴头者及胜负；F5/结算冻结覆盖全部角色与控制器。
- [x] 新团队集成测试检验 180 秒完整局、友军保护、掉头/争持/重生/重置，原 1v1 物理夹具仍可运行。

## C：普通能力、Ultra 和测试台

文件：`scripts/characters/character_actor.gd`、`player_controller.gd`、`hand_grabber.gd`、新增 `character_abilities.gd`，必要的 `physical_rig.gd` 挂点调用、`project.godot` 输入映射、符文场景与测试。

- [x] 接入 Ultra 状态：实际主动移动充能、撞墙不刷、击飞/重生不充能、符文、满能立即抽签/暂停、Q 释放、戴冠锁定与失冠恢复。
- [x] 猫 Ultra 加速和一次额外空中跳；鹰 Ultra 有时限自由飞行，F 唯一机会接头到空手，抓空消耗、满手先提示，不自动丢物。
- [x] 猫头在足够离地时间内朝脚下恢复；前爪钩真实墙/柱形成支点；后腿地面与墙面蹬跳。单件成立、换掉失效。
- [x] 单鹰翼减缓下坠、双翼稳定下降；鹰头 Ctrl 前下方俯冲，有鹰爪接地不摔，没鹰爪摔倒。
- [x] 普通鹰爪 F 从空中抓游离头并携至落地释放；对敌方佩戴头只打落，区别于 Ultra 直接接手。
- [x] 将 `AbilityTestArena` 接成可进入的测试模式，提供装配、状态、能量/存招显示；做真实物理路径与图形验证。

## D：本地手柄与最终验收

文件：输入控制器、手部输入路由、团队本地控制接入、必要的分屏相机与说明。

本轮实现假设：键鼠固定为玩家一，手柄按 Start 加入并依次接管队友、敌队两个 BOT，最多四个本地玩家；未接管席位仍由 BOT 行动。两人左右分屏，三/四人四格共享同一物理世界。手柄左摇杆移动、右摇杆视角、LT/RT 左右抓取、A 跳跃/展翼、B 飞扑、X 俯冲、Y Ultra、RB 鹰爪、LB 抬手。该映射为试玩默认值，可随真人反馈调整。

每个设备只写自己角色的输入，键鼠捕获状态不关闭手柄；暂停和失焦必须清掉所有人的抓持/钩挂/脚爪与持续动作。拔出手柄恢复该席位 BOT 并收回分屏，相机/输入不残留。F5 重开后恢复初始一人加 BOT，手柄可再次 Start 加入；F6 暂停装配和 F7 模式切换也不得遗留按住状态。结算时所有控制器和物理角色停住。

- [x] 键鼠控制玩家一，连接手柄后接管队友 BOT；每人独立手部、视角和能力输入，未加入席位继续 BOT。
- [x] 处理手柄拔出、失焦、暂停与重置，释放持物/按键；不让一个人的输入控制所有角色。
- [x] 用设备号隔离的合成输入做集成测试；无实体手柄时明确只完成模拟验证，真人对抗仍待参与。
- [x] 独立审查、适用回归、真实图形捕获和文档更新。只记录已实现与已测范围，正式资产、真人手感和成长不伪装成完成。

2026-11-17 工程验收：32 个 headless 入口、5 个图形行为回归、2 个捕获入口与默认 Forward+ 启动检查通过，独立审查无开放项。实机查询无已连接手柄；不将合成事件视作真人硬件验收。详见[本批证据](../../team-animal-playtest-verification-2026-11-17.md)。

## 通用验收命令

```powershell
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_runner.gd
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_slots_heads.gd
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_ultra_state.gd
godot --path . --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 60 --quit-after 4000 -s res://tests/test_quick_reset.gd
```

每个新专项采用同样命令模式，必须明确 PASS/PASSED 且退出 0。先写能复现目标缺口的测试，再实现；若旧验收因已确认新规则改变，只改对应夹具与预期并保留原物理断言。

# 11 月 22 日认可修改实施计划

> **For agentic workers:** 使用 subagent-driven-development，按工作包逐个实现，完成规格符合性与代码质量复审。用户已授权持续实施；编码子代理使用 GPT-5.6 Luna，主代理负责集成和最终验收。现有脏工作区原地开发，不回退、不提交用户的其他工作。

**Goal:** 完成墙角抢头、前手抓人和双手禁飞扑、持冠减速，以及团队半局合法性获胜，并更新原设计记录和看板。

**Architecture:** 复用 CharacterActor/HandGrabber 的实体与关节，MainGame 的接触/掉头入口，MatchController 的分数聚合/结算及 HUD 的双方卡片。命中数据在角色运动前取样，抓人拉力经角色原有碰撞运动生效，提前达标仍走既有统一结算链路。

**Tech Stack:** Godot 4.6.2 / GDScript；固定 60 Hz 无窗口回归与 1280×720 实际渲染，PowerShell/Python 编排日志与哈希。

**执行结果（2026-11-22）：** A/B/C 均完成并通过独立复审；最终 46/46 自动回归、5/5 图形入口通过，本轮捕获脚本 39 项检查。详见[验收记录](../../approved-feedback-verification-2026-11-22.md)和[整包审查](../specs/2026-11-22-approved-feedback-implementation-review.md)。真人观察表待实际填写，不将工程验收等同于真人手感通过。

## 0. 基线和规格

- [x] 阅读最新源记录，区分 11 月 22 日认可修改、已实施历史项和暂缓创意；保存 `artifacts/approved-feedback-2026-11-22/before/` 的 40 文件快照及 SHA-256。
- [x] 独立审查 `docs/superpowers/specs/2026-11-22-approved-feedback-design.md`，平局注明为本轮沿用现状后 100/100，通过。
- [x] 建立本轮验收 runner：R27 的 42 个入口、新控制设置及本轮测试；每个子进程使用独立 APPDATA，F8 测试可验证持久化且不改用户配置，不互相污染。实施前 43/43 通过。

## 1. 命中力度、墙角落头和持冠减速

修改 `scripts/characters/character_actor.gd`、`scripts/game/main_game.gd`、`scripts/util/tuning.gd`；必要时限定修改 `scripts/game/head_system.gd` 的落点处理。新增 `tests/test_corner_knockoff.gd`。

- [x] 使用真实 Character/Main 场景检查空地、背墙和双墙的正面飞扑、同速接触与侧擦，保留命中前速度样本与头状态。RED 首先复现了墙角落头重叠与旧减速乘数；命中、停分和重抓由后续专项/图形流程验证，不将它写成所有旧症状都已单独复现。
- [x] 在 `move_and_slide()` 前保留本物理步的速度；接触时计算水平方向的接近速度，不取被墙消掉后的速度：

```gdscript
var toward := target.global_position - attacker.global_position
toward.y = 0.0
var closing_speed := maxf(0.0, (attacker_motion - target_motion).dot(toward.normalized()))
```

- [x] 保留单次目标去重与队友保护。以真实墙面和头壳半径验证落点不入墙，必要时将出射方向沿墙面偏转/回到可用空地，避免将头生成在墙内或穿墙传送。
- [x] 将 `CARRIER_SPEED_MULTIPLIER` 从 `0.8` 改为 `0.72`。断言玩家戴冠稳定水平速度 4.32、BOT 3.744，失冠恢复 6/5.2，手持国王头不加此惩罚。
- [x] 执行 `godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_corner_knockoff.gd`；先保留 RED，再达到明确 PASS、退出 0、无错误。回归 dive/team/head/Ultra 相关入口，独立审查后进入下一包。

## 2. 玩家抓取和双手禁飞扑

修改 `scripts/characters/hand_grabber.gd`、`scripts/characters/character_actor.gd`，设备退出在 `scripts/game/local_players.gd` 清理 incoming 抓取；原 PhysicalRig 参数与关节结构无需改动。新增 `tests/test_player_grab.gd`。

- [x] 写真实玩家和物理上身夹具，原始鼠标/手柄按下让前手抓到对方身体；先记录抓不到人的失败。分别测左/右、前手与飞行后爪分流、目标在墙后和自己身体。
- [x] 将对方可抓身体接入现有 HandGrabber 候选与关节，保留范围/视线验证。沿原手持表示记录实际 `held_body`，让其他头持有/计分/装配代码继续正确分辨头与角色。
- [x] 让抓取产生的拉扯作用于角色运动根并经过 `move_and_slide()`，而非只拉开视觉上身。验证正常行走一段距离后守方根身体被拉离原位、碰墙仍阻挡；目标被动拉动不计主动移动充能。关节稳定性沿既有原阈值检查，先测再调必要参数。
- [x] 对双方生命周期清理：手动松开、超距、强冲击、换前手、目标/抓者重生或销毁、设备退出、结算和场景重载。拒绝自行设计新增挣脱技能或伤害系统。
- [x] 动作申请和实际开始时都检查双手真实占用；不使用 Input 按键状态作为依据：

```gdscript
var left_occupied := is_instance_valid(left.held_body) or is_instance_valid(left.hooked_surface)
var right_occupied := is_instance_valid(right.held_body) or is_instance_valid(right.hooked_surface)
if left_occupied and right_occupied:
    return # 拒绝普通飞扑，不消耗冷却或离地次数。
```

- [x] 覆盖普通 C/B 地面/空中、鹰头普通俯冲和 BOT 入口；鹰 Ultra 飞行切加速保留。双手空按允许、只抓一手允许、两手抓住同一个或不同目标禁止、松一手恢复。
- [x] 执行 `godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_player_grab.gd`；通过后回归原抓头、戴头、鹰爪、钩挂、输入设置和重置，并独立审查。

## 3. 团队目标、HUD 和结算

修改 `scripts/game/match_controller.gd`、`scripts/ui/hud.gd`、`scripts/game/main_game.gd`、`scripts/util/event_log.gd`；HUD 尽量复用现有卡片，若有必要才改 `scenes/HUD.tscn`。新增 `tests/test_team_target.gd`；仅在规则变更使旧预期失效时更新 `tests/test_team_match.gd` 的对应断言。

- [x] 先写目标边界测试：89.999 不结束，累计 90 即结束；按真实团队分数与小数合并计入，稳定接触仍等待 0.25 秒，Ultra/争持不能贡献。
- [x] 目标从 `Tuning.MATCH_SECONDS * Tuning.SCORE_PER_SECOND * 0.5` 派生。推进时间时将有效步长截到实际到达目标时刻，兼顾接触稳定等待，保证大步长也不超计分/多扣时：

```gdscript
# 例如全新团队由同一人持续戴冠，单次推进 180 秒：
controller.advance_match_time(180.0)
assert(controller.team_scores["coral"] == 90)
assert(controller.match_time_remaining == 90.0)
assert(controller._finished)
```

- [x] 达标/超时通过同一 `finish_match` 链路只结算一次，结果附 `finish_reason`、目标和剩余时间。超时平局保持，个人回归模式/练习场不启用团队目标。
- [x] HUD 双方数字展示当前/目标并显示进度条，结算区分达标和超时；全局目标信息在单屏和分屏均可读。初始 0/90、半程、达标、超时平局与重置全零分别捕获。
- [x] EventLog 记录达标结束数量和结算数据；未达标停止争夺加入人工观察表，不做未经确认的自动弃赛或“无法追分”结算。
- [x] 执行 `godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_team_target.gd` 并复验结算冻结、停止 BOT/符文、抓取释放、F5/按钮、F6/F8、1v1/练习场；独立复审。

## 4. 集成验收与文档

- [x] 主代理运行完整回归，严格要求退出码、通过标记和无错误；新失败先定位，不用放宽原断言掩盖物理问题。
- [x] 图形验收真实墙角抢头、抓人拖离、双手禁飞扑提示、团队目标进度、达标结算、分屏和快速重置，保存截图/原始输入脚本。
- [x] 规格符合性复审后进行最终代码质量复审，逐项关闭问题，再运行受影响测试。
- [x] 更新 `docs/design-notes-2026-09-11.md` 中本次五项工程状态及证据，不改成历史创意全部完成；更新 README、项目看板、执行记录、专项验收报告与人工观察表。
- [x] 保存最终产品哈希、校验本轮前快照未改；检查文档 UTF-8 中文哨兵、链接及 `git diff --check`。保留用户其他资产和未提交工作，不创建提交。

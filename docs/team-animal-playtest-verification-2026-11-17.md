# 猫鹰团队试玩接入验收

日期：2026-11-17。引擎 Godot 4.6.2，物理回归固定 60 FPS。分支仍为 `codex/g0-core-loop`，原始资源及既有未提交改动保留；本次没有提交或发布。

本文保留前批团队/猫鹰/分屏接入结果。随后 R 换头、C 键位、空中飞扑与场地扩建的最新结果见[试玩反馈修复验收](playtest-polish-verification-2026-11-17.md)；旧键位以新文档为准。

## 范围与当前结论

用户确认 2v2 先用 1 玩家 + 3 BOT，随后本地手柄；本轮仅自由装配，成长/多回合暂缓。默认入口改为 `TeamMain.tscn`，旧 `Main.tscn` 保留 1v1 回归；F7 进入 `AbilityPlaytest.tscn`，F6 装配，F5 重开当前场景。

本批 A–D 工程验收通过：部件/实体换头、团队合法性、普通猫鹰动作、Ultra、符文、实际练习场及本地输入/分屏均已接入。主代理最终运行 32 个 headless 入口全部通过；另有 5 个图形交互回归、2 个画面捕获入口及默认 Forward+ 启动检查通过。独立审查无未关闭问题。设备输入验证采用合成事件，真人手柄与对抗体验仍待参与。

## 规则与实现

| 内容 | 本轮行为 |
|---|---|
| 合法性 | 佩戴分归队；单人稳定抓持游离头超过 0.25 秒后半速；同人双手/普通鹰爪去重，任何多人争持暂停；Ultra 生效者禁分 |
| 友军 | 身体可碰撞，主动地面飞扑不击倒/打落队友头 |
| 装配/资产 | 五槽分别选择猫/鹰，仅头槽可空；F6 暂停编辑，戴冠禁改头槽；简化鹰五部件共 1,868 三角面/22 材质面，复用猫躯干 |
| 动物头 | 戴冠后原猫/鹰头实体掉至身侧；失冠保持无头；真实抓起举至头顶可恢复动物头，碰撞/关节与朝向保持一致 |
| 猫 | 猫头高处失衡渐进翻正；单前爪可钩真实矮墙/柱借点转向；单后腿提供地面跳跃增强与实际碰墙蹬跳 |
| 鹰 | 单翼限时减速、双翼持续下降；鹰头 Ctrl 空中俯冲，有鹰后爪接地站立，否则摔倒；普通 F 从上方抓游离头至落地释放，对敌方戴头只打落 |
| Ultra | 实际主动位移与符文充能，满能按当前部件占比抽存一招；Q 释放猫加速/额外空中跳或鹰自由飞行；鹰 F 一次接头，抓空消耗，手持或钩挂占满双手则提示腾手、不丢物 |
| 戴冠锁定 | 暂停能量，保留并锁住存招，结束正在生效的 Ultra；失冠后恢复 |
| 符文/练习 | 30 能量、8 秒刷新、最多 3 个，随机选择未占用安全点；戴冠/存招时不消耗符文；练习场无比赛倒计时，复用同一角色和戴头流程 |
| 本地多人 | 键鼠玩家一，手柄 Start 依次接管队友/敌方 BOT，最多四人；两人左右、三/四人四格分屏，各自显示身份、队伍和 Ultra；未加入席位继续 BOT |
| 输入生命周期 | 每个设备独立移动/视角/左右抓取/能力；暂停、失焦清理持物与待执行跳跃/飞扑；拔出恢复 BOT；结算全部冻结；F5/F7 后回到单键鼠初始配置 |

数值属于灰盒起点；普通动作采样见 [调校记录](../artifacts/animal-motion/tuning.md)。完整自由布娃娃、完整攀爬、正式羽毛美术和成长系统均不包含在本批结论中。

## 已关闭的关键回归

- 装配暂停时 F5 无响应：HUD 在暂停期间接收重置/F7 事件，真实图形按键回归通过。
- 鹰爪地面误发动、换掉当前抓持爪后仍持头：增加资格检查和释放路径。
- 手/脚爪交替抓头后的碰撞豁免残留：两种先后顺序均恢复最终碰撞；钩挂也算占手。
- 脚爪连接虚拟点：改为真实爪端与头表面独立锚点，30 帧真实物理误差由 0.624 米降至 0.25 米限值以内。
- 猫空中翻正姿态被飞扑分支覆盖、随后再次摔倒不发事件、重生遗留俯冲：修复姿态和状态清理，保留中间姿态及后续 Shift/第二次摔倒断言。
- 钩爪反复抓取、换件释放和径向漂移：真实低墙及练习场圆柱验证；同姿态释放/换回部件后重抓，实际手端落在锚点。
- 修正钩挂测试缩进，使换件断言在成功路径实际执行；没有放松原有物理阈值。
- 手柄摇杆事件顺序影响死区：保留各轴原始值，在读取时统一过滤，斜向与不同事件顺序一致。
- 同帧按跳跃/飞扑再暂停，恢复后误触发动作：停用输入时同时清空待执行动作；真实 A/B→F6 事件回归通过。
- 分屏状态区逐格检查玩家编号、可见性、边界，并人工检查最终 2/3/4 人实际渲染；HUD 在分屏时压缩上下栏，保留重置按钮。
- 图形检查发现单人练习场误提示手柄加入，已改为 F7 返回对战并移除加入提示；修改后主代理补跑 `test_hud`、`test_local_hud`、`test_runes_practice` 全部通过，见[收尾复验日志](../artifacts/team-playtest-final-hud-2026-11-17.txt)，重新捕获实际练习画面。

## 证据

| 验收组 | 入口/证据 |
|---|---|
| 部件与头流转 | `test_eagle_visuals`、`test_slots_heads`、`test_eagle_head_lifecycle`、`test_head_abilities` |
| 团队完整局与计分 | `test_team_scoring`、`test_team_match`；180 秒自然结束，覆盖手/爪归属、同队争持、Ultra 禁分及友军保护 |
| 普通动作与输入 | `test_animal_motion`、`test_surface_hooks`、`test_ability_input`；旧飞扑/抓取/鼠标举头/柔软上身回归同时保留 |
| 实际练习场圆柱 | `test_practice_pillar`：绕点约 1.63 弧度，手端最终误差约 0.019 米，半径 1.018→1.052 米；实际换件/重抓/释放通过 |
| Ultra 与符文/模式 | `test_ultra_state`、`test_ultra_motion`、`test_runes_practice`；实际 F5/F6/F7 路径与暂停清理 |
| 本地输入/界面 | `test_local_players`、`test_local_input`、`test_local_hud` 通过：真实物体抓持隔离、加入/拔出、暂停/失焦、重置/模式切换、结算冻结，以及 1280×720/1920×1080 布局 |

图形证据：[真实圆柱钩挂](../artifacts/animal-motion/cat-pillar-hook.png) · [单翼](../artifacts/animal-motion/eagle-glide-single.png) · [双翼](../artifacts/animal-motion/eagle-glide.png) · [鹰俯冲](../artifacts/animal-motion/eagle-dive.png) · [团队局内](../artifacts/team-playtest/team-runes-running-1280x720.png) · [可玩练习场](../artifacts/team-playtest/ability-practice-running-1280x720.png) · [装配面板](../artifacts/eagle-simplified/panel.png) · [两人分屏](../artifacts/local-players/split-2-players.png) · [三人分屏](../artifacts/local-players/split-3-players.png) · [四人分屏](../artifacts/local-players/split-4-players.png)。

## 最终复验

| 检查 | 结果与原始输出 |
|---|---|
| 32 个 headless 入口 | 全部明确 PASS/PASSED、退出 0、无引擎/脚本 ERROR；[完整日志](../artifacts/team-playtest-regression-2026-11-17.txt) |
| 5 个图形交互入口 | 快速重置、装配时重置、本地玩家生命周期、本地输入、Q/F 能力输入全部通过 |
| 2 个图形捕获入口 | 实际团队/练习场、2/3/4 人分屏捕获成功，主代理查看画面；不将截图本身算行为测试 |
| 默认项目启动 | 未覆盖 renderer 参数，Vulkan 1.4 / Forward+ / RTX 5070 Ti 启动 TeamMain 180 帧，退出 0 且无错误 |
| 图形原始输出 | 上述 8 个入口合计 8/8 通过，见[图形日志](../artifacts/team-playtest-graphics-2026-11-17.txt) |

```powershell
python artifacts/run_team_regression.py
python artifacts/run_team_graphics.py
```

图形交互/捕获使用 Compatibility 渲染并顺序运行，避免窗口相互夺取焦点。默认 Forward+ 另外验证启动，不据此宣称四分屏帧率已经达到性能目标。

## 待真人确认与资产边界

- 图形模式等待 30 帧后查询 `Input.get_connected_joypads()` 返回空列表。实体手柄手感、实际按钮标识兼容性及多人对抗体验仍需真人设备，不以合成设备输入代替。
- 三局完整真人体验、正式鹰羽毛模型、猫咪唯一可重复导出源与大幅抬臂外观优化继续保留为后续事项。
- 当前 BOT 为基础抢头/追击/协防逻辑；本批验证规则与运行闭环，不等于真人乐趣或最终平衡验收。
- 装配入口当前编辑键鼠玩家；练习场为单人，F7/F5 后手柄需重新 Start 加入。没有在线同步、正式音效包、设置菜单或可分发构建。

进度同步：[项目看板](project-progress-board.md) · [持续执行记录](execution-2026-11-17.md) · [接入计划](superpowers/plans/2026-11-17-team-animal-playtest.md)。

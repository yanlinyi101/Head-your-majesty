# 局内 UI 与飞扑实施计划

目标：交付合法性 HUD 与可见、可碰撞、可恢复的飞扑摔倒流程。
架构：现有 Godot 4.6.2 CharacterBody3D 控制躯干、RigidBody3D 四肢；动作状态统一提供交互许可，HUD 读取状态。当前工作区已有大量未提交交付，原地增量修改、不提交。

## 设计审查

主代理依据 spec-reviewer 量表检查：可测试性 18/20，边界 20/20，问题导向 14/15，粒度 14/15，原子性 14/15，同步 8/10，结构 5/5，总分 93/A。
扣分依据：“落地稳定一段时间后自动撑起”未给出时间，实施初值倒地 0.8 秒、起身 0.65 秒，场景测试在落地后 3 秒内恢复；“采用现有可控躯干与受约束物理四肢实现”包含技术约束，但符合现有项目边界；“两个可独立验收的模块”由两个文件所有权互不重叠的编码任务落地。文档日期已明确，后续规则变化由主代理同步规格与看板。视觉效果保留图形验收。

## U1 UI（编码 Luna）

所有权：scripts/ui/hud.gd、scenes/HUD.tscn、UI 字体资源、tests/test_hud.gd、tests/capture_match_ui.gd。
- [x] 保留现有 set_time/set_scores/set_carrier/set_hand_status/show_result 接口，新增 set_action_status(state, cooldown_ratio)。保持 TimerLabel/ScoreLabel/CarrierLabel/PromptLabel/ResultLabel 唯一名兼容。
- [x] 建立合法性、倒计时、身份、左右手状态、动作提示与结算卡；中文字体随项目可用，忽略鼠标输入。
- [x] HUD 测试覆盖合法性文字与数值变化、戴头者切换、倒计时、手状态、结果隐藏/显示及输入透传。
- [x] 1280×720、1920×1080 引擎截图，并检查常态、倒地、结果布局。

## P1 动作（编码 Luna）

所有权：character_actor.gd、physical_rig.gd、player_controller.gd、hand_grabber.gd、bot_brain.gd、main_game.gd、tuning.gd、必要 Character.tscn、tests/test_dive_recovery.gd。
- [x] 状态 STANDING/DIVING/FALLEN/GETTING_UP，暴露 can_interact、action 状态、冷却比例；先写飞扑前冲与恢复测试证明旧实现缺口。
- [x] 地面启动飞扑，锁定水平朝向、一次离地冲量、短时惯性；躯干碰撞与关节随倾角运动；倒地再起身，步态站立后恢复。
- [x] 限制一次飞扑对同目标一次冲击，保留受击动量；严重倒地掉头、释放并抑制抓取，BOT 不绕过状态拾头；相机与鼠标 yaw 不破坏倾倒。
- [x] 越界重生与结算清理动作，适配原来的严重摔倒检测；将动作状态接入 HUD 可选方法。
- [x] 实际物理测试包含飞扑、受击倒地、逐步恢复、输入禁用、抓取释放、掉头计分、重复碰撞和重生/结算。

## 集成验收（主代理）

- [x] 检查生产差异与测试真实性，修复失败，不削弱既有操作断言。
- [x] Godot --headless --path . --fixed-fps 60 -s res://tests/test_dive_recovery.gd；同法运行 HUD、原 test_runner、hands、auto_wear、single_hand_wear、mouse_lift、leg_gait、physical_rig、main_scene。
- [x] 图形模式实际捕捉 UI 与动作阶段，核对碰撞/四肢没有脱离与相机不翻倒。
- [x] 更新 README、验收日志和项目看板，区分自动化与真人手感。

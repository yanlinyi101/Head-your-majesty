# 11 月 22 日认可修改验收

日期：2026-11-22。依据[最新设计记录](design-notes-2026-09-11.md)顶部的五项认可修改，按[实施规格](superpowers/specs/2026-11-22-approved-feedback-design.md)执行。五项工程交付完成，最终 **46/46 无窗口回归、5/5 图形入口**通过；三个工作包分别完成规格符合性与代码质量复审。编码由 GPT-5.6 Luna 子代理执行，主代理负责集成与图形复验。

[最终整包审查](superpowers/specs/2026-11-22-approved-feedback-implementation-review.md)：Approve，100/100，无实质阻塞。

## 交付范围

| 项目 | 行为与验收重点 |
|---|---|
| 墙角掉头 | 命中前相对接近速度；正面有效、同速追随与侧擦不误判；落头留在墙内侧且可再次抓取 |
| 前手抓人 | 左右前手抓其他角色身体，真实关节拉扯整个角色根，碰墙仍受阻；松手与生命周期清理 |
| 双手禁扑 | 两手实际持物/抓人/钩挂时禁止普通飞扑与普通鹰头俯冲；空按不禁，松一手恢复；鹰 Ultra 加速保留 |
| 持冠减速 | 佩戴国王头速度乘数由 0.8 改为 0.72；玩家 4.32、BOT 3.744 米/秒，基础速度与手持惩罚不变 |
| 团队目标 | 累计 90 合法性立即获胜，含有效半速接触和队友小数合分；双方进度、结束原因、冻结与重置 |

成长规则、决赛带入公式、随机干扰任务和仅记录的追逐想法保持待定。本轮超时同分沿用现有平局，不作为长期同分规则定稿；不按理论追分无望提前终止。

## 已取得的物理证据

墙角专项使用真实角色和场景碰撞；空地、背墙、双墙正面飞扑均掉头，同速接触与侧擦不掉头。独立探针额外验证倾斜冠点、动态物挡在射线前方、重生/禁用后的速度样本清零。头球按现有半径 0.686 米检验，未修改模型尺度或四肢参数。

图形夹具沿实际 `TeamMain` 流程完成撞落、停止原佩戴计分、进攻者走近并输入抓取。截图：[碰撞前](../artifacts/approved-feedback-2026-11-22/corner-before.png)、[落头后](../artifacts/approved-feedback-2026-11-22/corner-after.png)、[重新抓起](../artifacts/approved-feedback-2026-11-22/corner-regrab.png)。

独立抓人探针中，源角色正常侧走 90 帧移动 8.050 米，目标根随动 7.939 米，90/90 帧保持握持。腰、肩与抓手关节的最大锚点误差 0.263 米，低于既有 0.35 米阈值；抓手本身最大 0.115 米，被动拖动的目标 Ultra 能量 0→0。两名抓取者依次松手，各自碰撞例外独立清理。

真实对战图形夹具拖动目标 3.248 米后仍握持，并验证松键释放：[抓住玩家](../artifacts/approved-feedback-2026-11-22/player-grab-start.png)、[拖动后](../artifacts/approved-feedback-2026-11-22/player-grab-dragged.png)。

原始左右鼠标事件分别抓住左右侧玩家；实际两手分别抓玩家和道具后，原始 C 输入被拒且不消耗冷却，松一手后 C 可发动：[双手限制提示](../artifacts/approved-feedback-2026-11-22/two-hands-blocked.png)、[右手抓人](../artifacts/approved-feedback-2026-11-22/player-grab-right.png)。目标重生/销毁、抓取者销毁、设备退出与结算均清理抓取；倒地身体不抢走落头的抓取输入。独立日志见[碰撞与速度](../artifacts/approved-feedback-2026-11-22/review-probe.log)、[全身关节与能量](../artifacts/review-player-probe.log)。

## 目标计分与 UI

新目标专项 31 项检查覆盖 89.999→90 边界、队友小数合分、佩戴和半速接触混合、Ultra/争持禁分、重复结算保护、FFA 与全场冻结。单次推进 180 秒连续佩戴只计 90 分、扣 90 秒。独立探针验证已过部分接触稳定期后长步推进，精确在 90 分、剩余 89.55 秒结束；阻断计分后恢复只补所需得分，不补发阻断期间的分数：[边界日志](../artifacts/approved-feedback-2026-11-22/review-target-probe.log)。

两队卡片使用独立的文字与进度条排列，单屏不覆盖能力卡，分屏顶部高度不超过 100 像素。结算理由与 `EventLog` 同源，`target_finishes` 记录达标结束数，`time_remaining` 可用于区分真正提前达标。猫 Ultra 仍提示双手普通飞扑受限，鹰飞行加速保留例外。

画面证据：[初始](../artifacts/approved-feedback-2026-11-22/target-start.png)、[45/90 进度](../artifacts/approved-feedback-2026-11-22/target-halfway.png)、[分屏](../artifacts/approved-feedback-2026-11-22/target-split.png)、[达标结算](../artifacts/approved-feedback-2026-11-22/target-finished.png)、[按钮重置](../artifacts/approved-feedback-2026-11-22/target-reset.png)、[超时平局](../artifacts/approved-feedback-2026-11-22/target-timeout.png)。

## 自动回归与工程边界

实施前 43/43 入口通过，包含原 R27 的飞行与分侧鹰爪、F8 设置及持久化。新 runner 为每个进程隔离 APPDATA，避免更改用户的实际键位设置：[实施前基线](../artifacts/approved-feedback-2026-11-22/initial-baseline.txt)。A/B 物理包完成后，同一 43 项再次通过：[物理包回归](../artifacts/approved-feedback-2026-11-22/baseline.txt)。

最终 [46 项回归日志](../artifacts/approved-feedback-2026-11-22/regression.txt)和[5 个图形入口日志](../artifacts/approved-feedback-2026-11-22/graphics.txt)均为退出 0、明确 PASS、无 ERROR。本轮捕获脚本包含 39 项输入、物理、目标、布局及重置检查；其余图形入口复验 F5/按钮、F6 装配、设备输入与 F8 设置。验收命令为 `python artifacts/approved-feedback-2026-11-22/run_acceptance.py`，图形入口加 `--graphics`。

先保留[墙角/减速 RED](../artifacts/approved-feedback-2026-11-22/corner-red.log)、[抓人 RED](../artifacts/approved-feedback-2026-11-22/player-grab-red.log)与[目标 RED](../artifacts/approved-feedback-2026-11-22/target-red.log)，再实现与复验；墙角 RED 复现的是落点与旧速度乘数，真实单墙/双墙命中、重抓及计分停止由后续专项和图形夹具验证。收尾修复过动态物遮挡墙射线、多人碰撞例外残留、失能身体抢抓取候选和进度条遮字问题。

本轮以实施前 40 个文件快照比较修改，工作区原有代码、模型和素材均保留，不创建提交。原测试中手写旧命中速度的夹具随新采样契约更新，不放宽物理阈值。测试与脚本输入不代表实体手柄兼容性已经通过。

[交付审计](../artifacts/approved-feedback-2026-11-22/delivery-audit.json)列出本轮相对快照的变更与最终 SHA-256；检查快照未改、文档中文编码及本地链接。源码格式另经 `git diff --check` 检查。

## 真人试玩记录

[观察表](approved-feedback-playtest-2026-11-22.md)保留给多人实际试玩，记录贴墙与空地追逐、队友拉开守方、提前达标回合数，以及未达标但已停止争夺的情况。未填写真人体验结论，不通过闲置时间自动推断玩家放弃。

# 试玩反馈修复验收

日期：2026-11-17。范围：R 换头、C 统一飞扑、普通空中飞扑与两个场地的面积扩建。用户最后一次键位回复覆盖此前 Shift 及 C/E 分键方案。本批工程实现与独立审查完成，结果如下。

## 实现与使用

| 项目 | 当前行为 |
|---|---|
| 实物换头 | 抓着新头按 R 举到头顶，可替换猫头、鹰头或国王头；原头落到身侧。换下国王头立即停止佩戴合法性、解除 Ultra 戴冠锁定。空手 R 仅举手，F6 的戴冠头槽锁定保留。 |
| 动作键位 | C 地面普通飞扑；空中佩戴鹰头自动俯冲，其余头部/无头普通空中飞扑。Space 跳跃/按住展翼，R 举手，F 鹰爪，Q Ultra。Ctrl、Shift、E 不绑定动作；手柄 B 与 C 一致，X 保留鹰头俯冲快捷键。 |
| 空中飞扑 | 起跳或走出平台后可扑出；保留已有竖直速度并继续受重力，不重复向上弹起。每次离地最多一次普通飞扑，地面起扑也消耗本次机会；猫翻正不补回，接地或重生恢复。沿用冲击、摔倒、自动起身及友军保护。 |
| 9 倍面积 | 对战两块平台各由 10×10 变为 30×30；F7 地板由 32×24 变为 96×72，即长、宽各 3 倍。下层平台中心 z=24，两侧坡道重接。角色、障碍、交互距离和出生点保持原尺度。 |

## 根因与检查范围

原换头逻辑明确拒绝携冠角色装备动物头；此外，已佩戴的国王头碰撞会阻挡新头进入原来的中心判定点。修复沿用实际抓持和举手流程，处理头顶的物理接近；旧头离开佩戴状态时走现有掉头与停分信号，不复制国王头，也不释放另一只手的无关物体。

原普通飞扑只接受地面请求；现在区分地面起扑与空中起扑，保留原状态机，并限制一次离地的使用次数。地面、跳跃上升、下落、走出平台、猫翻正、鹰部件、Ultra、暂停/重置均纳入回归。

扩建直接同步 BoxMesh 与 BoxShape3D 尺寸，物理节点保持单位缩放。除边界射线和尺寸检查外，使用实际角色双向走坡，并在扩大后的练习地面执行跳跃和完整飞扑恢复过程。

## 最终执行结果

图形 **8/8 通过**：重置、暂停装配后重置、真实 R 换头、Space→C、设备输入隔离五个行为入口；本轮场景/动作与本地分屏两个捕获入口；默认 TeamMain 的 Forward+ 启动检查。均退出 0，无 ERROR，行为脚本具有明确 PASS。主代理查看扩大场地、四人分屏键位提示及空中飞扑、倒地、起身、站立画面。[原始图形日志](../artifacts/playtest-polish-2026-11-17/graphics.txt)。

完整 headless 回归 **37/37 通过**，固定 60 FPS，全部退出 0、明确 PASS、无 ERROR。[本次完整原始日志](../artifacts/playtest-polish-2026-11-17/regression.txt)。覆盖原有 32 个入口与空中飞扑、原始 C 输入、扩建场地、真实 R 换头和大地板移动/跳跃五个新增入口，包含团队自然 180 秒对局。

首轮 35/37 的失败已关闭，原始输出[单独保留](../artifacts/playtest-polish-2026-11-17/regression-first-pass.txt)：旧换头测试实际装备成功，但连续瞬移/抓取后手臂未归位，测得抬升仅 0.134 米。修正仅在该次拾回前重置并稳定姿态，新增站立、放低手臂与起始高度检查，保留原 ≥0.25 米抬升和实体数量断言。大地板诊断补齐失败退出、PASS 标记与真正的旧尺寸基准。

另查清非固定帧率输入失败：原测试在禁用 BOT 前先等待一帧，产生残留移动；部分输入断言在控制器物理回调前读取状态。现提前停用 BOT、清理起始移动，并等待实际物理回调结束。扩建前后场地的实时输入诊断均通过，初始移动结果相同；没有为此修改产品碰撞或放宽断言。[旧场地实时结果](../artifacts/playtest-polish-2026-11-17/realtime-floor-old.log) · [新场地实时结果](../artifacts/playtest-polish-2026-11-17/realtime-floor-new.log)。

独立审查复验换头、旧生命周期与不固定帧率输入通过。前批 32+8 保留在[前批记录](team-animal-playtest-verification-2026-11-17.md)，不混作本次证据。

最终夹具补测 **4/4 通过**：仅通过原始 R 事件的图形换头、固定与非固定帧率图形手柄输入、不固定帧率 headless 手柄输入。[补测日志](../artifacts/playtest-polish-2026-11-17/final-input-recheck.txt)。其中暂停用例另隔离了前一用例遗留的鹰 Ultra/鹰头，确保测试的是站立时待执行的普通跳跃/飞扑取消，而非已经即时启动的鹰头俯冲；[首次补测失败记录](../artifacts/playtest-polish-2026-11-17/input-recheck-first-pass.txt)保留。夹具最终整理后，固定帧率手柄与场地专项再次通过，[输出](../artifacts/playtest-polish-2026-11-17/targeted-after-fixture-cleanup.txt)。

画面：[对战场总览](../artifacts/playtest-polish-2026-11-17/expanded-match-overview.png) · [练习场总览](../artifacts/playtest-polish-2026-11-17/expanded-practice-overview.png) · [空中飞扑](../artifacts/playtest-polish-2026-11-17/air-lunge.png) · [摔倒](../artifacts/playtest-polish-2026-11-17/air-lunge-fallen.png) · [起身](../artifacts/playtest-polish-2026-11-17/air-lunge-getting-up.png) · [站立](../artifacts/playtest-polish-2026-11-17/air-lunge-standing.png)。

本批执行入口：

```powershell
python artifacts/playtest-polish-2026-11-17/run_acceptance.py
python artifacts/playtest-polish-2026-11-17/run_acceptance.py --graphics
python artifacts/playtest-polish-2026-11-17/recheck_inputs.py
```

## 验收边界

自动测试、原始输入注入和渲染检查用于工程验收；实体手柄兼容性、三局真人对抗及主观手感仍待试玩。没有修改系统输入法设置，没有增加成长规则、在线联机或正式美术。旧模型和本轮前 14 个相关文件快照保留，工作区未提交。

关联：[修复规格](superpowers/specs/2026-11-17-playtest-polish-design.md) · [执行计划](superpowers/plans/2026-11-17-playtest-polish.md) · [项目看板](project-progress-board.md)。

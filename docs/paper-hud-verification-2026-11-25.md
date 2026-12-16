# 纸偶剧场 HUD 接入与验收

2026-11-25。依据用户指定的[美术库 UI 文档](../art-library/README.md#对局-ui)完成。GPT-5.6 Luna 执行资产制作、编码与验收脚本；主代理复查实现、独立运行验收并检查截图。[规格](superpowers/specs/2026-11-25-paper-hud-design.md) · [实现评审](superpowers/specs/2026-11-25-paper-hud-implementation-review.md)。

## 已接入内容

- 藏青纸牌、羊皮纸与柔金边框，珊瑚/青绿队色，中央合法性、90 分目标进度和倒计时。为压缩高度，戴头者与计分状态放在中央计时牌下方。
- 两队各两个固定成员 Ultra 徽章，区分未抽取充能、猫/鹰存招、激活倒计时、下一次存招、戴冠锁定。头像表示抽中的能力，而不是当前戴的动物头。
- 左下个人头像与金色能量条；戴冠暂停充能、Ultra 生效时仍可充能、下次存招与释放提示符合当前规则。分屏保留每个视口的个人状态，收起全局单人面板。
- 底部动作/手部反馈、R/抬视角举头提示、鼠标抓取、F5/F6/F7/F8 和加入提示保留。重绑与 Joy-Con 不再显示错误的默认 LT/RT 提示。快速重置可在结算层上点击。
- 猫、鹰使用当前正式游戏模型渲染的透明头像；公羊、螃蟹、青蛙仅预留剪影和映射，没有加入抽签或新增技能。[资源来源与重建命令](../assets/ui/paper-theater/README.md)。

## 最终验证

最后一次样式调整与截图状态修正之后，主代理再次执行：

```text
python artifacts/paper-hud-2026-11-25/run_acceptance.py
python artifacts/paper-hud-2026-11-25/run_acceptance.py --graphics
```

| 验证 | 结果 | 证据 |
|---|---|---|
| 逻辑回归 | 7/7 通过，退出 0 | [headless.txt](../artifacts/paper-hud-2026-11-25/headless.txt)：HUD、分屏 HUD、团队目标、Ultra 状态、本地玩家、本地输入、F8 设置 |
| 图形入口 | 6/6 通过，退出 0 | [graphics.txt](../artifacts/paper-hud-2026-11-25/graphics.txt)：截图、HUD 真实点击/输入穿透、快速重置、装配重置、本地输入、F8 设置 |
| 截图与布局 | 10 张，人工复核 | 默认 1152×648、1280×720、1920×1080；真实双人/四人视口；徽章文字至少 11px、头像 40px |

实测填充四枚徽章的单屏顶部为 **900×100** 逻辑像素；双人/四人分屏为 **900×96**，顶部 y=4，底边 y=100，与既有游戏视口边界对齐。底部提示留在分屏预留区。默认窗口的重置、能量与提示区无交叠。中央计分状态文字已增加深色底留白。

图形测试向真实界面发送鼠标按下/松开事件验证重置，并验证比分装饰处的点击能传给未处理输入监听器。F8 测试使用隔离的 APPDATA，独立运行未提供隔离标记时跳过持久化重绑探针。

## 画面记录

- [单屏就绪](../artifacts/paper-hud-2026-11-25/1280x720_split1_ready.png) · [激活及下一存招](../artifacts/paper-hud-2026-11-25/1280x720_split1_active.png) · [戴冠锁定](../artifacts/paper-hud-2026-11-25/1280x720_split1_locked.png)
- [双人分屏](../artifacts/paper-hud-2026-11-25/1280x720_split2_active.png) · [四人分屏](../artifacts/paper-hud-2026-11-25/1280x720_split4_active.png)
- [默认窗口](../artifacts/paper-hud-2026-11-25/1152x648_split1_active.png) · [1080p](../artifacts/paper-hud-2026-11-25/1920x1080_split1_active.png)
- [练习场](../artifacts/paper-hud-2026-11-25/1280x720_practice.png) · [达标结算](../artifacts/paper-hud-2026-11-25/1280x720_split1_result.png) · [未抽取](../artifacts/paper-hud-2026-11-25/1280x720_split1_empty.png)

截图使用真实场景和固定状态注入来覆盖 UI 边界，不是自然对局录像。多人加入通过模拟设备接口验证，不代表本轮进行了实体手柄测试；激烈对抗中的识读速度仍需真人试玩。

## 改动边界

产品代码仅涉及 `scripts/ui/hud.gd`、`scenes/HUD.tscn` 与 `scripts/game/main_game.gd` 的显示桥接；新增 UI 资源及头像渲染脚本。未修改计分计算、Ultra 抽取、物理或角色模型。旧工作区内容保留，未提交或重置。[实施前快照与产物说明](../artifacts/paper-hud-2026-11-25/README.md)。

# 美术资产库

后续资产沿用「法国革命纸偶剧场」风格，以国王头为样板。造型、材质和配色规则见[项目美术计划](../docs/project-brief.md#10-美术计划)。

## 归档方式

按 `art-library/<类别>/<资产名>/` 存放，每件资产一个目录。类别随资产增加，例如头部 `heads`、角色与身体部件 `characters`、道具 `props`、场景 `environment`。类别和资产目录使用小写英文，单词之间用连字符。

- `source/` 保存 Tripo 等工具导出的原始模型。
- `references/` 保存生成参考图，多视图统一命名为 `front.png`、`left.png`、`right.png`、`back.png`。

美术库通过 `.gdignore` 排除在 Godot 自动导入之外。资产需要接入游戏时，将用于游戏的模型放到 `assets/<类别>/<资产名>/`，再从场景引用。

## 资产索引

革命广场的动作音效、观众录音、环境声、配乐和源文件许可见[声音资产索引](audio/README.md)。

| 资产 | 模型 | 参考图 | 状态 |
| --- | --- | --- | --- |
| 国王头 · 风格样板 | [Tripo 原始 GLB](heads/king-head/source/king-head.glb) · [试玩 GLB](../assets/heads/king-head/king-head.glb) | [正面](heads/king-head/references/front.png) · [左侧](heads/king-head/references/left.png) · [右侧](heads/king-head/references/right.png) · [背面](heads/king-head/references/back.png) | 已接入 [试玩场景](../scenes/KingHead.tscn)，试玩版 32,000 三角面、2K 贴图 |
| 公羊 | [Tripo 原始 GLB](characters/ram/source/ram.glb) · [拆件稿](characters/ram/source/ram-split.blend) · [绑骨稿](characters/ram/source/ram-fit.blend) · [游戏 GLB](../assets/characters/ram.glb) | [四视图](characters/ram/turnaround-v2.png) · [Tripo 单图](characters/ram/references-v2/) | 已接入五槽。卷角和耳朵随头，短尾随髋从戏服下摆露出。[背面与侧面飞扑](../artifacts/roster-rig/ram-detail.jpg) |
| 螃蟹 | [Tripo 原始 GLB](characters/crab/source/crab.glb) · [拆件稿](characters/crab/source/crab-split.blend) · [绑骨稿](characters/crab/source/crab-fit.blend) · [游戏 GLB](../assets/characters/crab.glb) | [四视图](characters/crab/turnaround-v3.png) · [Tripo 单图](characters/crab/references-v3/) · [提示词](characters/crab/prompt-v3.md) | 已接入五槽。眼柄随头，双钳独立，后肢成对装备时显示完整腹甲。[游戏动作与混搭](../artifacts/roster-rig/pose-review.jpg) |
| 青蛙 | [Tripo 原始 GLB](characters/frog/source/frog.glb) · [拆件稿](characters/frog/source/frog-split.blend) · [绑骨稿](characters/frog/source/frog-fit.blend) · [游戏 GLB](../assets/characters/frog.glb) | [四视图](characters/frog/turnaround-v2.png) · [Tripo 单图](characters/frog/references-v2/) | 已接入五槽。前掌独立转动，带蹼后腿与髋部共用连续蒙皮。[游戏动作与混搭](../artifacts/roster-rig/pose-review.jpg) |
| 蓝金渐层猫咪 | [原始 GLB](characters/blue-golden-cat/source/blue-golden-cat.glb) · [游戏 GLB](../assets/characters/blue-golden-cat.glb) | [正面](characters/blue-golden-cat/references/front.png) · [左侧](characters/blue-golden-cat/references/left.png) · [右侧](characters/blue-golden-cat/references/right.png) · [背面](characters/blue-golden-cat/references/back.png) | 已接入玩家与 BOT；6 块 mesh、6 个骨架节点，试玩版 184,742 三角面；五槽替换与真实动物头流转已接入 |
| 白头鹰 | [原始 GLB](characters/bald-eagle/source/bald-eagle.glb) · [Blender 绑骨稿](characters/bald-eagle/source/bald-eagle-fit.blend) · [试玩 GLB](../assets/characters/bald-eagle.glb) | [正面](characters/bald-eagle/references/front.png) · [左侧](characters/bald-eagle/references/left.png) · [右侧](characters/bald-eagle/references/right.png) · [背面](characters/bald-eagle/references/back.png) | 已接入 Godot 的五个独立槽位；双鹰爪显示鹰髋与白尾羽 |
| 宫廷弄臣戏服 · 初始躯干 | [原始 GLB](characters/jester-tunic/source/jester-tunic.glb) · [Blender 试装稿](characters/jester-tunic/source/jester-fit.blend) · [试玩 GLB](../assets/characters/jester-tunic.glb) | [正面](characters/jester-tunic/references/front.png) · [左侧](characters/jester-tunic/references/left.png) · [右侧](characters/jester-tunic/references/right.png) · [背面](characters/jester-tunic/references/back.png) | 试玩场景使用；猫咪髋腿采用连续蒙皮，尾根居中，尾身随弹簧骨回摆。领口采用布包边和倒角椭圆木榫。[领口特写](../artifacts/jester-fit/neck-joint-detail.png) · [戴头对照](../artifacts/jester-fit/head-fit-review.png) · [飞扑实录](../artifacts/cat-hip-tail/lunge.gif) |
| 巴黎革命广场 V2 | [Blender 场景](environment/revolution-square/source/revolution-square-v2.blend) · [GLB](../assets/environment/revolution-square/revolution-square-v2.glb) | [概念图](environment/revolution-square/references/revolution-square-concept-v1.png) · [主视图](environment/revolution-square/references/revolution-square-hero-v2.png) · [俯视布局](environment/revolution-square/references/revolution-square-top-v2.png) · [补件近景](environment/revolution-square/references/revolution-square-addons-v2.png) | 五种补件八处安装；已接入 Main / TeamMain，添加场内道具简化碰撞，原试玩已备份。[原稿与接入索引](environment/revolution-square/README.md) |
| 大型封闭背景建筑 | [四件原稿映射与 SHA-256](environment/revolution-square/source/tripo/building-manifest.json) · [Godot 场景](../scenes/RevolutionSquareBuildings.tscn) | [参考图与模型索引](environment/revolution-square/references/tripo/buildings/README.md) | 街屋、宫殿、堡垒、转角楼已布置七处，共用四个 2K 轻量 GLB，每处有独立建筑碰撞 |

2026-11-17 已核对游戏场景引用、GLB 结构及猫咪显示测试。猫咪加工 `.blend` 在 `artifacts/blue-golden-cat-split/`，待整理与游戏版对应的发布源。

白头鹰由 [Blender 构建脚本](../tools/build_eagle_fit.py)从原始 GLB 拆分、减面和绑骨，供 Godot 的 F6 装配使用。[早期简化鹰](../artifacts/eagle-simplified/eagle.png)保留为历史试玩记录。

巴黎革命广场以当前竞技场 30×54 米主地面为基础，搭建双层铺石、三条坡道、石墙、两座法式背景立面、幕布与道具。V2 已将五个用户提供的 Tripo GLB 规范命名并保留原稿，派生轻量版安装到八个位置。源文件、整场/单件 GLB、三张实际渲染和来源哈希均已记录。[V2 补件验收](../docs/revolution-square-addons-verification-2026-11-26.md)；[V1 历史验收](../docs/revolution-square-verification-2026-11-26.md)保留。

## 对局 UI

**减少常驻文字。** 当前试玩 HUD 堆叠了抓取、跳跃、飞扑等键位说明。后续把这些说明移到开局引导、练习场教学或键位设置。对局 HUD 优先用数字、图标和状态变化传达比分、倒计时、王头归属、计分和 Ultra 状态。只有玩家当前可以执行关键操作时，才短暂显示对应的简短提示。

纸偶剧场风 HUD V1：[完整概念原图](ui/match-hud/source/paper-theater-hud-v1.png) · [计分板与王头计分提示](ui/scoreboard/references/paper-theater-scoreboard-v1.png) · [Ultra 能量条与就绪状态](ui/ultra-energy-bar/references/paper-theater-ultra-v1.png)。组件图直接从概念原图裁出，带原背景，作为制作参考。

**2026-11-25 已接入试玩。** 按文档记录的[《喷射战士 3》对局实机](https://www.youtube.com/watch?v=Xt8gD9DwDzc)参考方向，顶部改为居中 900 像素的纸偶剧场计分区，两队各两枚个人 Ultra 徽章分列左右。动物头像对应抽中的技能，分别显示充能、储存就绪、激活倒计时与戴冠锁定；同时有生效技能和下一次存招时，两种状态均保留。

游戏资源在 [assets/ui/paper-theater](../assets/ui/paper-theater/README.md)：猫、鹰头像由当前游戏模型渲染；公羊、螃蟹、青蛙仅有预留剪影与图标映射，未加入抽签和玩法。纸牌框、王冠、数字、文字和金色能量条均为独立可更新组件，未将带背景概念图直接贴入场景。计分状态放在中央计时牌下方，个人 Ultra 放在单屏左下角；分屏保留各视口个人状态。

[接入规格](../docs/superpowers/specs/2026-11-25-paper-hud-design.md) · [验收记录与实机截图](../docs/paper-hud-verification-2026-11-25.md) · [项目看板](../docs/project-progress-board.md#2026-11-25-纸偶剧场-hud)。

详见 [当前资产盘点](../docs/asset-audit-2026-11-17.md)及[新项目计划](../docs/project-plan-2026-11-17.md)。

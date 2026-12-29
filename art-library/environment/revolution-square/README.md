# 巴黎革命广场 · 纸偶剧场场景

## 2026-12-29 场景候选版

- [广场布景](../../../assets/environment/revolution-square/props/square-dressing.glb)包含街灯、彩旗、果树、摊位和高台饰件。运行 `blender --background --python tools/build_square_dressing.py` 可重建三个顶点着色网格。河岸组随保龄球模式隐藏。彩旗的 UV.x 控制风吹幅度，固定边为零。
- [王冠与月桂嵌花](../../../assets/environment/revolution-square/court_inlay.svg)由[铺装材质](../../../assets/environment/revolution-square/square_paving.gdshader)直接绘在地面。原 V2 模型保留，Godot 隐藏其悬起的砖块和旧边线。
- [三脚架相机](../../../assets/environment/revolution-square/props/mahogany-camera.res)、[合照地毯](../../../assets/environment/revolution-square/props/portrait-carpet.res)和[交付雕像](../../../assets/environment/revolution-square/props/royal-bust.res)使用 Godot ArrayMesh。[本机建模源文件](source/royal-objectives-2026-12-29.zip)可解压到 `artifacts/square-finish/objectives/`，先用带 NumPy 的 Python 执行 `model.py`，再在项目根目录运行 `godot --headless --script res://artifacts/square-finish/objectives/pack.gd -- mahogany-camera portrait-carpet royal-bust`。
- [本机 13 组机位对比](../../../artifacts/square-finish/review.html) · [验收记录](../../../docs/scene-polish-2026-12-29.md)

## V2 原始场景

2026-11-27 更新。依据[概念图 V1](references/revolution-square-concept-v1.png)搭建场景，五个 Tripo 补件已归档并完成八处安装，另存为可编辑 **V2**，现已引用到共用 `Arena.tscn` 的 Main / TeamMain 试玩。上层告示柱与下层旗柱见下方“场内互动柱”。V1 与下载原件保留。

中央断头台已在 Godot 场景中换为 Tripo 精修件。保留彩绘木架、红金帷幔和原有的蓝色斜边，帷幔下补全双面金属板。原稿 4,860,620 个三角面，试玩版 52,268 个三角面、三张 2K 贴图。新件挂在 `FrameCollision/GuillotineVisual`，原整场导出里的 `PROP_WoodFrame` 由场景覆盖隐藏。[原稿](source/tripo/guillotine/guillotine-original.glb) · [可编辑 Blender](source/tripo/guillotine/guillotine-repaired.blend) · [游戏 GLB](../../../assets/environment/revolution-square/props/guillotine.glb) · [正面](../../../artifacts/guillotine-scenery/guillotine-blade-front.png) · [背面](../../../artifacts/guillotine-scenery/guillotine-blade-back.png)

四种封闭建筑已归档并部署到试玩。宫殿位于后排中央，堡垒和转角楼面朝广场，四栋街屋分布在两侧。街面使用暖色铺石，场外由白天天空覆盖。[参考图与四个运行模型](references/tripo/buildings/README.md) · [Godot 建筑布置](../../../scenes/RevolutionSquareBuildings.tscn) · [实机全景](../../../artifacts/revolution-square-buildings/overview-high-front-1280x720.png)

主广场外侧现为巴黎河岸。码头在前场下方约 4 米，石桥偏在西侧。鹰飞过屋顶可见对岸圆顶、钟楼、郊外林带与两层远丘。395 栋街屋与两座地标合并为 5 个网格，共用一份顶点着色材质，街区 GLB 共 82,940 三角面。河面动画、桥岸和山林在 Godot 中单独布置，随 Main 和 TeamMain 加载。[远景总场景](../../../scenes/ParisVista.tscn) · [街区 GLB](../../../assets/environment/revolution-square/paris-rooftops.glb) · [Blender 重建脚本](../../../tools/build_paris_rooftops.py) · [模型清单](../../../artifacts/revolution-square-paris-rooftops/paris-rooftops-manifest.json) · [飞行实拍](../../../artifacts/paris-vista/flight-river.png)

V2 全场实例合计 **218,057 三角面、410 个网格对象、21 种材质**。五种轻量补件各保留一份网格，左右重复使用；贴图从原始 4K 降为内嵌 2K。场景 GLB 约 59.70 MB，Blender 源文件约 66.59 MB。高精度原稿各约 480–500 万三角面，保存在原稿目录，不直接用作场景版本。

## 文件

- [Blender 场景 V2](source/revolution-square-v2.blend)
- [GLB 美术导出 V2](../../../assets/environment/revolution-square/revolution-square-v2.glb)
- [主视图](references/revolution-square-hero-v2.png) · [俯视布局](references/revolution-square-top-v2.png) · [补件近景](references/revolution-square-addons-v2.png)
- [五件原稿与来源映射](source/tripo/README.md) · [归档 SHA-256](source/tripo/asset-manifest.json)
- [V2 接入脚本](../../../tools/build_revolution_square_addons.py) · [V2 检查脚本](../../../tools/check_revolution_square_addons.py)
- [V2 补件验收](../../../docs/revolution-square-addons-verification-2026-11-26.md)
- 历史首稿：[Blender V1](source/revolution-square-v1.blend) · [GLB V1](../../../assets/environment/revolution-square/revolution-square-v1.glb) · [V1 验收](../../../docs/revolution-square-verification-2026-11-26.md)

## 五种补件

| 部件 | 轻量 GLB | 单件三角面 | 场景安装 |
|---|---|---:|---|
| 山花浮雕 | [pediment-relief.glb](../../../assets/environment/revolution-square/props/pediment-relief.glb) | 27,580 | 左右建筑各一件 |
| 树冠 | [tree-canopy.glb](../../../assets/environment/revolution-square/props/tree-canopy.glb) | 17,730 | 两侧原有树干各一件 |
| 观众木偶 | [spectator-puppet.glb](../../../assets/environment/revolution-square/props/spectator-puppet.glb) | 24,625 | 后排围墙左右各一名 |
| 金色徽饰 | [gold-fleur-finial.glb](../../../assets/environment/revolution-square/props/gold-fleur-finial.glb) | 11,819 | 右侧门柱顶 |
| 喷泉水花 | [fountain-splash.glb](../../../assets/environment/revolution-square/props/fountain-splash.glb) | 11,820 | 原喷泉池内，原简化水束在 V2 中隐藏 |

所有部件保留原图比例，按尺寸上限统一缩放；目标框用于安装约束，不强行拉伸到每个方向的目标尺寸。通过 `TRIPO_ADDONS` 集合的八个 `TRIPO_*` 根节点可整体移动各个安装实例。

## 布局与编辑

沿用当前竞技场的主地面尺度：宽 30 米、纵深 54 米，另有前沿 3.05 米挑台。上层表面高 1.45 米，下层高 0.25 米；左右坡道宽 3.6 米，中坡宽 4 米。前沿中央 12 米开口保留。

Blender 使用米制、Z 向上、舞台朝前为 -Y。坐标换算：Blender `(x,y,z)` 对应 Godot `(x,z,-y)`。场地中心为原点；建筑在 +Y 后方。Godot 通过 [RevolutionSquareArt.tscn](../../../scenes/RevolutionSquareArt.tscn) 引用美术和场内道具的简化碰撞；地面、三坡、外围飞行边界和短墙沿用原 Arena。布饰、水花为视觉装饰。F7 专项练习场保留原样。

接入前已备份 `scenes/`、`scripts/`、`project.godot`，63 个文件逐一核对 SHA-256：[备份及恢复说明](../../../backups/playtest-before-revolution-square-2026-11-26-155420/README.md)。

含背景与幕布的完整导出包围盒为 **38.60 × 67.35 × 12.64 米**（Blender X/Y/Z）；范围约为 `(-19.3,-42.35,-1.95)` 至 `(19.3,25,10.689)`。打开源文件后，可用小键盘 `0` 或菜单“视图 → 相机 → 活动相机”进入主视图，在右侧集合列表选择模块编辑。

| 集合 | 内容 |
|---|---|
| `FLOOR_ARCHITECTURE` | 双层地面、铺石、三坡、墙体、前挑台 |
| `BUILDINGS` | 两侧巴黎式立面、柱廊、窗框、屋顶与烟囱 |
| `PROPS` | 木框、摊位、桶箱、喷泉、路障、推车和争夺区标记 |
| `DECOR` | 三色布饰、徽结和剧场幕布 |
| `TRIPO_ADDONS` | 五种已接入补件的八个实例；左右实例共享网格与材质 |
| `REPLACEMENT_ANCHORS` | 不渲染、不导出的 Tripo 安装定位标记 |
| `PRESENTATION` | 展示相机与灯光，不导出 GLB |

道具按 `PROP_WoodFrame`、`PROP_MarketA`、`PROP_MarketB`、`PROP_FlankProps`、`PROP_Fountain`、`PROP_Barricades`、`PROP_Cart` 分组。选择根 Empty 可整体移动，展开子对象可编辑局部。大面积铺石合并为逻辑网格，避免大量独立砖块对象。

## 广场彩带

四段矮墙彩带系在墙顶木柱上，两段前沿彩带扣在挑台边缘的木托上。三色布面从两端向中间下垂，中央花结贴在布面。V2 重建时会自动生成这十二处挂点。[布饰生成脚本](../../../tools/repair_revolution_square_ribbons.py) · [矮墙实机近景](../../../artifacts/revolution-square-ribbon-repair-2026-11-27/side-feston-supports-1280x720.png) · [挑台实机近景](../../../artifacts/revolution-square-ribbon-repair-2026-11-27/apron-tie-supports-1280x720.png)

## 场内互动柱（已制作）

试玩中，场边的长墙不适合猫爪钩住后绕过去换向。新增可从四周绕行的独立柱，也让任意角色能绕到柱后躲正面飞扑。

- **制作。** 已生成可编辑源 [`revolution-square-interactive-post.blend`](source/revolution-square-interactive-post.blend) 与重建脚本 [`build_revolution_square_interactive_posts.py`](../../../tools/build_revolution_square_interactive_posts.py)，运行时模型为 [`interactive-post.glb`](../../../assets/environment/revolution-square/props/interactive-post.glb)。GLB 内分为 `Column`、`Sign`、`Flag` 子树，柱体使用 V2 的 `Wood_PaintedWarm` / `Wood_DarkEdges`，牌面和短旗使用现有布料/金色材质；柱身倒角、柱脚收窄，上层实例只显示告示牌，下层实例只显示短三色旗。
- **摆位。** 共享场景 [`RevolutionSquareArt.tscn`](../../../scenes/RevolutionSquareArt.tscn) 新增 `InteractivePostUpper`（`(8.25, 1.45, 7.20)`，上层侧前方）和 `InteractivePostLower`（`(8.05, 0.25, 25.70)`，下层右侧坡出口斜前方）。两处均避开出生/刷头点；柱脚、柱身、顶帽使用分段静态碰撞，保留四周绕行和坡道/落边通路。两柱保留环境碰撞层并额外使用第 5 层路径标记。
- **交互与飞扑。** 现有猫前爪钩挂和后腿蹬墙逻辑直接作用于两个 `StaticBody3D`；补充的 `_lunge_path_blocked()` 仅查询第 5 层柱体，柱体遮挡实线路径时不形成飞扑命中，绕柱或越过柱顶仍保留原命中和墙角规则。
- **聚焦回归。** `tests/test_interactive_posts.gd` 验证两节点、子树变体、碰撞分段、摆位、柱后阻挡、绕侧命中和越顶命中；`tests/test_interactive_post_hooks.gd` 实测猫前爪钩柱、切向换向和后腿蹬柱。命令与结果见 [`docs/revolution-square-interactive-post-verification-2026-11-27.md`](../../../docs/revolution-square-interactive-post-verification-2026-11-27.md)。

## 低场滑翔高台

Main 和 TeamMain 共用两座木台。A 位于低场左侧，台阶朝前场，方便鹰从左侧切回上层。B 位于低场右前方、推车靠落边的一侧，台阶朝场心，可斜切中坡附近。两座共用 Blender 制作的哑光彩绘木模型，台面约 4.5 × 4 米，比低场高 2.6 米。木台阶下使用连续斜面碰撞，角色可以直接走上台。

| 高台 | Godot 底面中心（米） | 双翼走离台沿 | 双翼从台面跳起 |
|---|---|---:|---:|
| A | `(-9, 0.25, 26)` | 8.63 米，落在低场与上层交界 | 12.65 米，落到上层前沿 |
| B | `(8.8, 0.25, 35.5)` | 9.40 米，落在低场 | 16.95 米，落在中坡右侧低场 |

测试使用正式对局共用的竞技场，由脚本控制移动和双翼滑翔，记录离地到首次落地的水平位移。猫和鹰均验证了无跳跃步行登台。[Blender 源文件](source/revolution-square-eagle-platform.blend) · [游戏 GLB](../../../assets/environment/revolution-square/props/eagle-platform.glb) · [对局实机俯视](../../../artifacts/revolution-square-eagle-platforms/team-arena.png) · [试玩探针](../../../tests/test_eagle_platforms.gd)

## Tripo 补件方向

**五张独立参考图及其生成记录继续保留。** [全部五张 ZIP](references/tripo/revolution-square-five-references-v1.zip) · [生成提示词与记录](references/tripo/README.md)。对应 GLB 已由用户提供、归档并接入 V2，原始文件与轻量派生件分别管理。

| 补件 | 独立原图 |
|---|---|
| 山花浮雕 | [pediment-relief-v1.png](references/tripo/pediment-relief-v1.png) |
| 树冠 | [tree-canopy-v1.png](references/tripo/tree-canopy-v1.png) |
| 观众木偶 | [spectator-puppet-v1.png](references/tripo/spectator-puppet-v1.png) |
| 金色徽饰 | [gold-fleur-finial-v1.png](references/tripo/gold-fleur-finial-v1.png) |
| 喷泉水花 | [fountain-splash-v1.png](references/tripo/fountain-splash-v1.png) |

以下尺寸、生成描述和替换步骤作为后续重做补件的依据。当前喷泉是实体彩绘水花造型；透明折射或游戏粒子效果仍属于后续表现工作。

统一风格：法国革命题材的木偶剧场、圆厚边角、哑光彩绘木材、暖石色与酒红/藏青点缀、夸张玩具比例。模型独立输出，背景和地面不并入模型；保持实心或有厚度的可见面，避免极薄破面。无需生成文字、真实人物皮肤或血腥元素。

建议先生成单个树冠和单个木偶，再通过旋转、缩放与配色复用。左右建筑山花也可共用同一块浮雕。

下表坐标是 **Blender 世界坐标**，尺寸为初始建议框 **X 宽 × Y 深 × Z 高**，单位米。八处均已安装，左右点共用同一轻量模型。标记本身不渲染。

| 标记 | 建议尺寸 | 放置点 | 模型原点与当前状态 |
|---|---|---|---|
| `Anchor_PedimentStatue_Left/Right` | 2.4 × 0.8 × 1.0 | `(±10, 16.945, 9.75)` | 已安装浮雕；背面中心对齐，正面朝 -Y |
| `Anchor_OrnateFinial` | 1.0 × 1.0 × 2.0 | `(5.1, 16, 3.8)` | 已安装徽饰；底面中心落在门柱顶，保留原比例，实际宽度上限放宽到 1.2 米 |
| `Anchor_TreeCrown_Left/Right` | 4.0 × 4.0 × 5.0 | `(±16.8, 20, 5.35)` | 树冠底面中心；场景已有树干，树干上段约 1.25 米埋入树冠，避免连接处断开 |
| `Anchor_Spectator_Left/Right` | 0.7 × 0.7 × 1.8 | `(±13, 16, 2.4)` | 已安装木偶；脚底中心落在墙顶，实际宽度上限放宽到 0.8 米 |
| `Anchor_WaterSplash` | 2.5 × 2.5 × 2.2 | `(-12, -7, 1.945)` | 已安装水花；底面中心对齐水面，V2 隐藏 `Fountain_WaterArc*` 和 `Fountain_CenterJet`，水池和水面保留 |

尺寸用于首轮匹配，可按构图微调。美术导出的总包围盒还包括背景建筑和幕布，不能把整个 GLB 压缩到 30×54 米；主地面的尺度才是竞技场对应部分。

可复制的单物件描述：

| 补件 | Tripo 描述方向 | 建议用途 |
|---|---|---|
| 山花浮雕 | 单独一组简化古典人物与植物纹样的浅浮雕，暖米色彩绘木雕，轮廓厚实、细节克制，适配三角形建筑山花；无建筑背景、无文字 | 左右建筑共用，贴合山花前面，避免把整栋楼重新生成 |
| 树冠 | 单独一团木偶剧场布景树冠，分团块的橄榄绿叶簇，圆润哑光彩绘木材，底部适合连接短粗树干；无树干、地形和天空 | 连接现有树干，保留足够厚度以便转动视角；若生成整树，则同时替换原树干 |
| 观众木偶 | 单个法国革命时代市民玩偶，夸张大头、小身体、简单外套与帽子、无武器，彩绘木头表面，直立或扶栏姿态；完整独立人物，无底座 | 只作背景布景；这轮不需要绑定、口型或复杂面部 |
| 金色徽饰 | 单个圆厚玩具式百合花徽饰，哑金色彩绘木头，左右对称，短柄底部；无底座、无背景 | 木框顶部或背景装饰，避免生成脆薄尖刺 |
| 喷泉水花（可选） | 单独一簇雕塑式喷泉水花，少量粗厚弧形水束，圆润玩具形状，浅蓝哑光材质，无水池、无场景 | 替换现有简化水束；透明折射和粒子效果后续在引擎处理 |

### 替换步骤

1. 将原始 GLB 保存到本目录 `source/tripo/`，保留原文件。
2. 在 Blender 导入 GLB，按目标尺寸缩放，应用缩放；将原点放到该标记要求的底面或中心。
3. 放到对应 `Anchor_*` 坐标，归入 `BUILDINGS`、`DECOR` 或 `PROPS`；替换简化部件时隐藏原对象，避免重叠。
4. 从主视、俯视和近景检查穿插、比例、材质及坡道口通行空间，再导出选中的美术对象。相机、灯光和定位标记不导出。
5. 用检查脚本重新打开源文件并导入 GLB 核对尺寸；随后接入 Godot 时，再单独配置碰撞、相机遮挡和性能验收。

## 重建

在项目根目录执行：

```powershell
blender --background --python-exit-code 1 --python tools/build_revolution_square_addons.py
blender --background --python-exit-code 1 --python tools/check_revolution_square_addons.py
```

V2 构建读取保存的 V1 和归档原稿，缓存已优化单件；重写 V2 的 `.blend`、GLB 与预览图，不重建 V1。手工调整前请另存版本，避免重建覆盖。源文件使用 Blender 4.5.16 LTS。

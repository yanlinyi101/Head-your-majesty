# 巴黎革命广场 V1 · 成品复核

2026-11-26。此记录验收独立的 Blender 场景美术首稿。对照[概念图](../../../art-library/environment/revolution-square/references/revolution-square-concept-v1.png)及[设计说明](2026-11-26-revolution-square-design.md)，检查了三张成品渲染，重新打开源文件，读取 GLB 内的网格及材质数据。

## 成品画面

| 视图 | 实际可见 |
|---|---|
| [主视图](../../../art-library/environment/revolution-square/references/revolution-square-hero-v1.png) | 双层广场、三坡、后场双楼、侧幕及前沿挑台均在画幅内。中央木框位于红边争夺区内，两组摊位与路障分居两侧；蓝色背景连续。 |
| [俯视布局](../../../art-library/environment/revolution-square/references/revolution-square-top-v1.png) | 三条坡道及出入口均可辨认，饰带分段避开坡口。上层两侧墙延伸到高低差边缘，后侧封闭，前场两翼之间保留 12 米开口；木车靠右停放。 |
| [道具近景](../../../art-library/environment/revolution-square/references/revolution-square-detail-v1.png) | 中央木框、宽底脚、装饰牌背板、双色顶棚和摊位台面均有独立几何。建筑山花素面、树冠和观众空位明显，供后续补件。 |

## 编辑与导出

在 Blender 4.5.16 LTS 中重新打开源文件，确认有六个用途独立的集合。地面、建筑、道具、布饰均可单独编辑，替换点保存在 `REPLACEMENT_ANCHORS`。直接解析 GLB 得到 374 个网格、16 种材质、51,214 个三角面。导出文件中无展示相机、灯光及替换点节点。

## Tripo 安装位置

下表坐标与尺寸单位均为米，采用 Blender 的 X、Y、Z 轴。坐标、目标尺寸来自[构建清单](../../../artifacts/revolution-square-2026-11-26/revolution-square-manifest.json)。在源文件对具体支撑网格投射射线，复核原点应落的位置。

| 标记 | 位置（X, Y, Z） | 尺寸（X × Y × Z） | 生成物原点与安装面 |
|---|---|---|---|
| `Anchor_PedimentStatue_Left` | −10, 16.945, 9.75 | 2.4 × 0.8 × 1.0 | 浮雕背面中心贴左楼山花前表面，雕刻向 −Y 突出。 |
| `Anchor_PedimentStatue_Right` | 10, 16.945, 9.75 | 2.4 × 0.8 × 1.0 | 浮雕背面中心贴右楼山花前表面，雕刻向 −Y 突出。 |
| `Anchor_OrnateFinial` | 5.1, 16, 3.8 | 1.0 × 1.0 × 2.0 | 柱饰底面中心落在右侧门柱柱顶。 |
| `Anchor_TreeCrown_Left` | −16.8, 20, 5.35 | 4.0 × 4.0 × 5.0 | 树冠底面中心。已有树干顶高 6.6 米，与树冠下部交叠 1.25 米。 |
| `Anchor_TreeCrown_Right` | 16.8, 20, 5.35 | 4.0 × 4.0 × 5.0 | 同上。左右树干均落在后场地基范围内。 |
| `Anchor_Spectator_Left` | −13, 16, 2.4 | 0.7 × 0.7 × 1.8 | 脚底中心落在后场左侧矮墙墙顶。 |
| `Anchor_Spectator_Right` | 13, 16, 2.4 | 0.7 × 0.7 × 1.8 | 脚底中心落在后场右侧矮墙墙顶。 |
| `Anchor_WaterSplash` | −12, −7, 1.945 | 2.5 × 2.5 × 2.2 | 水花底部中心与水面齐平。替换简化水花时保留喷泉池与水面。 |

浮雕、柱饰、木偶和水花的六处定位与对应安装面误差均小于 1 毫米。两棵树只需生成树冠。以上结果针对静态美术资源，游戏碰撞、动态遮挡与多人性能留待场景接入时验证。

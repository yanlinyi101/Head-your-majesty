# 大型封闭背景建筑 · Tripo 参考图

2026-11-26。四张参考图对应的 Tripo 原件已归档并部署到试玩。原件合计 19,440,598 个三角面，逐件校验网格索引、UV、法线和三张内嵌 4K 贴图，用四面投影核对外观与正面。四个运行 GLB 合计约 43.82 MB，每件 29,550 个三角面，使用 2K 贴图。[原件路径、原文件名和哈希](../../../source/tripo/building-manifest.json) · [四面核对图](../../../../../../artifacts/revolution-square-buildings/source-four-sides.jpg)

| 图片 / 建议 GLB 名称 | 用途 | 建议接入尺度 |
|---|---|---|
| [paris-tall-townhouse-v1.png](paris-tall-townhouse-v1.png) / `paris-tall-townhouse.glb` | 侧边连续街屋，重复布置形成高墙背景 | 高约 22 米，宽深按模型比例保留 |
| [revolution-palace-main-v1.png](revolution-palace-main-v1.png) / `revolution-palace-main.glb` | 后方主建筑，建立广场朝向 | 高约 23 米，宽按生成模型比例调整 |
| [stone-bastion-gatehouse-v1.png](stone-bastion-gatehouse-v1.png) / `stone-bastion-gatehouse.glb` | 后侧或侧面边界的封闭堡垒 | 高约 22 米，保持门扉关闭 |
| [paris-corner-block-v1.png](paris-corner-block-v1.png) / `paris-corner-block.glb` | 转角遮挡和街区衔接 | 高约 21 米，两翼保持整体 |

[四张原图 ZIP](revolution-square-background-buildings-v1.zip) · [完整生成提示词](prompts.md)

统一方向：暖石色墙面、蓝灰屋顶、少量酒红与旧金色，圆厚边角和哑光彩绘木偶风格。每图只有一个完整建筑，所有门窗封闭；不制作室内、可穿越门洞、独立街道或周围道具。体积应当完整，有侧墙与背墙，避免只生成一张薄立面。

以上高度已按等比缩放烘入运行模型，坐标原点在底面中心，门面朝 Godot +Z。[街屋](../../../../../../assets/environment/revolution-square/buildings/paris-tall-townhouse.glb) · [宫殿](../../../../../../assets/environment/revolution-square/buildings/revolution-palace-main.glb) · [堡垒](../../../../../../assets/environment/revolution-square/buildings/stone-bastion-gatehouse.glb) · [转角楼](../../../../../../assets/environment/revolution-square/buildings/paris-corner-block.glb)

在共用的 Godot 广场中，街屋实例化四次，其余各一次。七栋建筑分别使用简单箱体阻挡，中央挑台仍可跌落。[布置文件](../../../../../../scenes/RevolutionSquareBuildings.tscn) · [实机全景](../../../../../../artifacts/revolution-square-buildings/overview-high-front-1280x720.png)

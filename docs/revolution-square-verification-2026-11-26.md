# 巴黎革命广场 Blender 首稿验收

2026-11-26，北京时间。用户授权依据美术库概念图开始 Blender 制作，复杂物件可略过并交给 Tripo。本轮交付独立场景美术首稿，由 GPT-5.6 Luna 编写构建与检查脚本，主代理重新打开文件、重新导入 GLB 并查看渲染；另有独立场景复核。

## 已交付

- [可编辑 Blender 源文件](../art-library/environment/revolution-square/source/revolution-square-v1.blend)
- [GLB 导出](../assets/environment/revolution-square/revolution-square-v1.glb)
- [主视图](../art-library/environment/revolution-square/references/revolution-square-hero-v1.png) · [俯视布局](../art-library/environment/revolution-square/references/revolution-square-top-v1.png) · [道具近景](../art-library/environment/revolution-square/references/revolution-square-detail-v1.png)
- [编辑与 Tripo 补件清单](../art-library/environment/revolution-square/README.md)，包含八个定位点、尺寸、原点、生成描述和替换步骤。
- [构建脚本](../tools/build_revolution_square.py)、[道具模块](../tools/revolution_square_props.py)、[检查脚本](../tools/check_revolution_square.py)。

## 文件验收

执行环境：Blender 4.5.16 LTS。主代理在最终交付文件上执行：

```powershell
blender --background --python-exit-code 1 --python tools/check_revolution_square.py
```

29 项检查通过，退出码 0。[检查日志](../artifacts/revolution-square-2026-11-26/validation.log) · [结构化结果](../artifacts/revolution-square-2026-11-26/validation.json) · [主代理运行日志](../artifacts/revolution-square-2026-11-26/parent-validation-run.txt)。

另行重新打开源文件，确认米制缩放为 1、活动相机为 `HeroCamera`、编辑视口采用相机视角与材质预览；中央木框的装饰背板属于同一根节点，整体移动时一起移动。[源文件编辑性检查](../artifacts/revolution-square-2026-11-26/source-usability-check.txt)。

| 项目 | 实测结果 |
|---|---|
| 可编辑性 | 六个用途集合；地面、建筑、道具、装饰分别组织；七组道具根节点，八个非渲染定位点 |
| GLB 几何 | 374 个网格，51,214 个三角面，低于本轮 250,000 面预算 |
| 材质 | 16 种使用中材质；无外链贴图依赖，基础色与粗糙度可导出 |
| 文件大小 | GLB 约 3.23 MB，源文件约 3.84 MB |
| 尺寸 | 主地面 30×54 米，加前沿挑台；完整美术包围盒 38.60×67.35×12.64 米（Blender X/Y/Z） |
| 导出往返 | 在全新 Blender 空场景导入 GLB；与源场景包围盒差值 0.0000 米，网格及材质数量相符 |
| 图像 | 主视、俯视、近景三张，均为 1600×1000 PNG |
| 排除项 | GLB 不含展示相机、灯光、文字或 Tripo 定位标记 |

## 画面与布局

检查并修正了初稿的铺石朝向、偏暗灯光、悬空布饰、镜头裁切、坡口彩带与围墙缺口。最终画面能辨认双层广场、三坡、中央木框、左右摊位与路障、喷泉、推车及巴黎式背景建筑。主视图覆盖完整前挑台；俯视图覆盖全部场地，三坡出口无大件道具阻挡，前沿保留中央 12 米开口。

[独立复核记录](superpowers/specs/2026-11-26-revolution-square-implementation-review.md)进一步检查了补件原点：浮雕背面、柱饰底面、观众脚底和喷泉水花底部对齐相应安装面。树干已制作，树冠标记允许下部与树干交叠 1.25 米，避免接缝。

## 下一步及边界

山花浮雕、精细徽饰、树冠和背景观众尚待 Tripo 补件；喷泉水束、幕布、建筑和道具为可编辑的简化首稿。补件后需要再次检查接缝、比例和面数。

本轮尚未把新场景接入 Godot 对局；艺术围墙不替代现有游戏碰撞。下一阶段接入时，需配置碰撞、核对飞行相机遮挡、多人画面和性能，不能将这次静态文件验收当作玩法或真人试玩验收。

`Arena.tscn`、`TeamMain.tscn`、`project.godot` 和原概念图的 SHA-256 与开工前一致，见[哈希核对](../artifacts/revolution-square-2026-11-26/unchanged-inputs-verified.json)。此前未提交的游戏/UI工作保留。

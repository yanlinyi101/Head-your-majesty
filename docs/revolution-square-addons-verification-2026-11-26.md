# 巴黎革命广场 V2 · 五种 Tripo 补件接入验收

2026-11-26，北京时间。用户提供五个 GLB 并授权命名归档、设置场景。按现有布局完成 Blender V2 的八处安装，同时保存五个单件轻量 GLB。高精度下载原件和 V1 均保留。

## 交付

- [场景 Blender V2](../art-library/environment/revolution-square/source/revolution-square-v2.blend) · [场景 GLB V2](../assets/environment/revolution-square/revolution-square-v2.glb)
- [原始补件索引与来源映射](../art-library/environment/revolution-square/source/tripo/README.md) · [原稿 SHA-256](../art-library/environment/revolution-square/source/tripo/asset-manifest.json)
- [主视图](../art-library/environment/revolution-square/references/revolution-square-hero-v2.png) · [俯视布局](../art-library/environment/revolution-square/references/revolution-square-top-v2.png) · [补件近景](../art-library/environment/revolution-square/references/revolution-square-addons-v2.png)
- [场景资产页与单件下载](../art-library/environment/revolution-square/README.md) · [接入清单](../artifacts/revolution-square-addons-2026-11-26/integration-manifest.json)

## 处理与设置

五件均经过 Blender 正背面渲染确认身份，正面为 -Y。各原始模型为一个网格、一个材质、三张内嵌 4096² 贴图，共约 2,449 万三角面。原稿只复制归档，处理发生在派生版本中。

| 补件 | 原始三角面 | 轻量版三角面 | 安装数量 |
|---|---:|---:|---:|
| 山花浮雕 | 4,954,378 | 27,580 | 2 |
| 树冠 | 4,835,564 | 17,730 | 2 |
| 观众木偶 | 4,885,902 | 24,625 | 2 |
| 金色徽饰 | 4,960,952 | 11,819 | 1 |
| 喷泉水花 | 4,857,270 | 11,820 | 1 |

单件统一缩放，保持原比例；纹理降低为 2048² 并重新打包。重复实例共享网格和材质。浮雕背面贴山花安装面；树冠连接现有树干；木偶脚底落在后排墙顶；徽饰放到右侧门柱；水花底部对齐水面。V2 隐藏原简化水束，保留喷泉池与水面。八个安装标记记录完成状态及对应根节点。

## 主代理复验

构建与检查脚本由 GPT-5.6 Luna 实现。最终输出稳定后，主代理独立执行：

```powershell
blender --background --python-exit-code 1 --python tools/check_revolution_square_addons.py
```

**28/28 通过，退出码 0。** [主代理运行记录](../artifacts/revolution-square-addons-2026-11-26/parent-validation-v2.txt) · [检查日志](../artifacts/revolution-square-addons-2026-11-26/validation-v2.log) · [结构化结果](../artifacts/revolution-square-addons-2026-11-26/validation-v2.json)。

- 重新打开 V2：米制、主相机、八处实际网格位置、比例及落地/贴面检查通过；旧水束已隐藏，基础地面与三坡保留。
- 全场含重复实例共 214,601 三角面、378 个网格对象、21 种材质，低于本轮 250,000 面预算。GLB 唯一网格计数为 144,666 三角面，复用实例后为 214,601；两者统计口径不同。
- 全新空场景导入 GLB 后，三角面和材质数量与源场景一致，世界包围盒差值为 0.0000 米。包围盒 38.60×67.35×12.64 米（Blender X/Y/Z），包含舞台外背景与幕布。
- 所有使用的贴图内嵌且不超过 2K；GLB 中没有展示相机、灯光或安装标记。场景 GLB 为 59,449,952 字节，源文件约 66.4 MB。
- 五份归档原稿与输入 SHA-256 一致。另行核对五个下载原件、V1 `.blend`/GLB、`Arena.tscn`、`TeamMain.tscn` 和 `project.godot`，十个文件均未变化，见[保护文件核对](../artifacts/revolution-square-addons-2026-11-26/unchanged-verified.json)。

主代理查看实际全景与补件近景，独立审阅补件正背面和轻量版预览；未发现阻断当前静态摆放的破洞、缺面或脱离安装面的情况。喷泉水花仍有少量原贴图/法线的纵向条纹，属于后续美术精修项。

## 当前边界

这是可继续编辑的静态美术场景。观众尚未绑定或制作动作，水花使用彩绘实体造型；Godot 对局引用、碰撞体、镜头遮挡和多人运行性能尚未在本轮接入。源文件在材质预览的主相机视角打开，移动补件时选择 `TRIPO_ADDONS` 下相应根节点。

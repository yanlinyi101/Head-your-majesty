# 巴黎革命广场 · Tripo 原始补件

2026-11-26 收到用户提供的五个 GLB。逐件导入 Blender 并检查正背面后命名，原文件仍留在 Downloads；下列归档副本保持完整精度，不执行减面或缩图。来源、文件大小和 SHA-256 见 [asset-manifest.json](asset-manifest.json)。

| 规范名称 | 原文件名 | 归档 GLB | 原始三角面 |
|---|---|---|---:|
| 观众木偶 `spectator-puppet` | `boy character 3d model.glb` | [原稿](spectator-puppet/spectator-puppet-original.glb) | 4,885,902 |
| 树冠 `tree-canopy` | `57f984e7-f306-4d12-b276-51560ffa113d.glb` | [原稿](tree-canopy/tree-canopy-original.glb) | 4,835,564 |
| 山花浮雕 `pediment-relief` | `8a15a0cf-6c1f-4b26-8148-c5d5e8a6779d.glb` | [原稿](pediment-relief/pediment-relief-original.glb) | 4,954,378 |
| 金色徽饰 `gold-fleur-finial` | `dc21c729-ef81-4157-a3dd-193a78968cb9.glb` | [原稿](gold-fleur-finial/gold-fleur-finial-original.glb) | 4,960,952 |
| 喷泉水花 `fountain-splash` | `76bbf517-8394-48ca-bc84-9dbb8b9f2d5f.glb` | [原稿](fountain-splash/fountain-splash-original.glb) | 4,857,270 |

五件均为一个网格、一个材质，导入 Blender 后正面朝 -Y。原始归一化尺寸不是场景米制尺寸；应使用场景派生版或按安装定位点统一缩放，不要直接按原比例放进竞技场。

轻量派生件与场景说明见[场景资产页](../../README.md)。对应[五张独立参考图](../../references/tripo/README.md)继续保留，便于后续重新生成或比较。

### 中央断头台

原文件 `0ccbd8bd-b70e-45d4-8e09-ef1d7bcb833b.glb`，145,975,380 字节，SHA-256 为 `1d8bf8cf9d584b18fdd0595f731c74c8b2c06ce3977cee5262243d61f6293d24`。可编辑文件内的 `PaintedFrame` 是保留原贴图的架体，`BladePanel` 是补齐缺口的独立网格。[归档原稿](guillotine/guillotine-original.glb) · [修补后的 Blender 文件](guillotine/guillotine-repaired.blend)

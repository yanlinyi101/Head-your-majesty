# 巴黎革命广场补件归档与接入

2026-11-26。用户提供五个 GLB，授权命名、归档并开始设置场景。沿用已有场景布局与八个补件定位点，不重新设计场地。本轮先完成 Blender V2 和对应美术 GLB，Godot 对局的碰撞接入另行验证。

采用 writing-plans 与 subagent-driven-development 流程，构建脚本由 GPT-5.6 Luna 编写，主代理复验。现有工作区和 V1 保留，不提交、重置或清理其他文件。

- [x] 检查五个输入的实际画面、正面方向、面数、贴图与尺寸，确定原始文件到规范名称的映射。正面均为 Blender -Y，无需转向；各有一个网格、一个材质、三张内嵌 4K 贴图。
- [x] 将原始 GLB 按 `pediment-relief`、`tree-canopy`、`spectator-puppet`、`gold-fleur-finial`、`fountain-splash` 归档到场景 `source/tripo/`。保留下载原件；记录 SHA-256，验证副本相同。
- [x] 新建 `tools/build_revolution_square_addons.py`，在原稿副本上生成轻量部件（保留 UV/材质，贴图最大 2K），采用统一缩放保持比例；八处安装，隐藏重复简化水束，保留水池、原有树干与基础建筑。
- [x] 另存 `revolution-square-v2.blend` 和 `revolution-square-v2.glb`，导出单件轻量 GLB；全场实测 214,601 三角面。主视、俯视及补件近景完成。
- [x] 重新打开源文件和导入导出文件，检查八个安装节点、有限坐标、材质贴图、原点/接缝/朝向、坡道空间及实际画面；28/28 检查通过，资产索引、看板和验收记录同步。

若原始模型含明显生成缺陷，先记录并在可修复范围处理，不将未验证模型称为正式最终美术。原始模型保留，所有减面和缩图只作用于派生场景版本。

[交付与验收记录](../../revolution-square-addons-verification-2026-11-26.md)。原件、V1 与游戏入口均经本轮哈希复核保持不变。

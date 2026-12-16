# 巴黎革命广场 Blender 首稿实施计划

> **For agentic workers:** Use subagent-driven-development；按用户已有偏好由 GPT-5.6 Luna 编写构建与检查脚本。不提交或重置现有工作区。

**Goal:** 交付可编辑、可重建、可导出的纸偶剧场广场首稿。

**Architecture:** 主脚本负责地面/建筑/幕布/灯光相机与导出，道具模块负责独立可替换物件；两者在米制 Blender 世界坐标组合。美术源放 art-library，GLB 放 assets，不改游戏入口。

**Tech Stack:** Blender 4.5.16 Python、Eevee 渲染、glTF 2.0 / GLB。

- [x] `tools/build_revolution_square.py`：构建地面与三坡、石墙、巴黎式立面、幕布和展示灯光相机，调用道具模块，保存 blend/GLB、主视/俯视/近景 PNG；主场地采用 Blender (x,y,z) = Godot (x,-z,y)，朝前为 Blender -Y。
- [x] `tools/revolution_square_props.py`：提供 `build_props(materials, collection)`，在独立命名根节点下建立静态木框、摊位、桶箱、简化喷泉与推车、路障、三色布饰；材质由主脚本提供，必要时局部建立，不读写交付文件。
- [x] `tools/check_revolution_square.py`：重新打开 blend 检查关键集合/网格/有限坐标/三坡和开口/外链/面数，再新建空场景导入 GLB 验证网格/材质/包围盒；输出 JSON 与日志到 `artifacts/revolution-square-2026-11-26/`。
- [x] 实际渲染三种视角，主代理对照概念检查并迭代；独立审查场景编辑性和复杂补件边界。最终 51,214 三角面，374 个网格，16 种使用中材质。
- [x] 新增 `art-library/environment/revolution-square/README.md`，清单含 Tripo 建议尺寸/布置点/提示词与替换步骤；更新美术库总索引、项目看板及验收报告。

验收以最终重新打开/重新导入和实际渲染结果为准；相机、灯光和非渲染标记不导出 GLB。后续接入游戏仍需单独配置碰撞与遮挡验收。

交付记录：[验收与文件](../../revolution-square-verification-2026-11-26.md) · [独立成品复核](../specs/2026-11-26-revolution-square-implementation-review.md)。复杂补件和游戏接入明确留待后续，未标记为完成。

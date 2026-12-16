# 猫咪游戏模型来源核对 — 2026-11-17

## 结论

**目前不能把任一候选 `.blend` 认定为 `assets/characters/blue-golden-cat.glb` 的精确导出源，也不能确认 Blender/glTF 导出参数。** 六件 preview `.blend` 在结构上最接近游戏 GLB；v4 rig-fit 候选拥有同名六骨，但网格和权重数据并不吻合。当前证据只支持“可能使用过相同拆分结构和骨架命名”，不支持单一可复现来源链。源文件身份请以基线 manifest 中的 SHA-256 为准。

## 测量方法

使用 Blender 4.5.16 background 打开六个候选 `.blend`，再分别用 Blender glTF importer 读取游戏 GLB 和原始 GLB。对每个场景统计 mesh object、顶点、polygon、骨架、网格名、vertex group、modifier、世界坐标包围盒。另将世界坐标顶点按 1e-5 单位量化并排序，生成保留重复顶点的多重集 SHA-256，用于识别完全相同的顶点集。结构/顶点统计报告和诊断脚本：

- `artifacts/provenance-check/inspection.json`
- `artifacts/provenance-check/inspect_cat_blends.py`

## 结果

| 文件 | Mesh 对象 | 顶点 / polygon | 骨架与结构证据 |
|---|---:|---:|---|
| 原始猫 GLB | 1 | 1,000,431 / 1,961,924 | 单一原始模型，无骨架 |
| 六件 preview `.blend` | 6 | 162,118 / 321,632 | 六个主要 mesh 名称与游戏六块完全相同：头、四肢、躯干尾巴；无骨架、无 vertex group |
| v2 `.blend` | 12 | 2,025,980 / 4,051,912 | 六个部件各出现两份同名对象，无骨架 |
| v3 `.blend` | 12 | 2,015,820 / 4,031,592 | 同为成对对象，无骨架 |
| v4 `.blend` | 17 | 2,298,813 / 4,591,658 | 含额外关节/辅助对象，无骨架 |
| v4-rig `.blend` | 17 | 2,298,813 / 4,591,658 | 六骨 `Torso, Head, Fore.L, Fore.R, Hind.L, Hind.R`；未见网格 vertex group |
| v4-rig-fit `.blend` | 17 | 2,298,813 / 4,591,658 | 同名六骨；`Cat_Torso_Tail` 有 5 个 group 和 armature modifier，其余主要肢体对象未见 group |
| 游戏猫 GLB | 7 | 100,976 / 184,822 | 六个部件 mesh 加一个 42 顶点 `Icosphere`；同名六骨；六个部件各有 6 个 vertex group 和 armature modifier |

六件拆分稿的对象名结构最接近游戏 GLB，但它有 162,118 顶点、无骨架/蒙皮，而运行 GLB 的主要六件约 100,934 顶点，已绑定骨架；因此不能说它被原样直接导出。v4-rig-fit 的骨名与运行 GLB 一致，但其 17 个网格对象共 2,298,813 顶点、仅 torso 有可见权重组，与运行 GLB 的六个已蒙皮部件差异显著。其余候选的结构和顶点数量也不匹配。报告中的顶点多重集哈希对这些文件两两不同；坐标哈希差异单独不能排除中间的轴向/缩放转换，但顶点数和蒙皮结构已经证明不存在不经处理的直接网格复制关系。

## 尚缺的证据

- 没有带哈希的中间低模/绑骨 `.blend`，或由 Blender 导出的 GLB 作为链路记录。
- 没有可把主要六件与其低模网格、权重映射到当前 GLB 的拓扑或顶点来源记录。
- 没有这次游戏 GLB 导出的脚本、选中对象清单、修改器应用状态、缩放/轴向设置或面数简化参数。
- GLB 中六骨名称只能证明命名一致，不能证明骨架数据来自哪个候选 `.blend`。

因此应继续把游戏 GLB 当作当前运行资源、原始 GLB 和 `.blend` 当作溯源参考；在补出并核实实际导出中间文件/配置前，不要记录某个 `.blend` 为已确认发布源，也不要声称美术导出过程可复现。

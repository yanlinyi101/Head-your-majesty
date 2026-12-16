# 革命广场场内互动柱回归

日期：2026-11-27。Godot 4.6.2，Blender 4.5.16。

## 资产与场景

- 可编辑源：`art-library/environment/revolution-square/source/revolution-square-interactive-post.blend`
- 重建脚本：`tools/build_revolution_square_interactive_posts.py`
- 运行时 GLB：`assets/environment/revolution-square/props/interactive-post.glb`
- 构建清单：`artifacts/revolution-square-interactive-post/manifest.json`
- 共用场景：`scenes/RevolutionSquareArt.tscn`
- 节点：`InteractivePostUpper` 位于 `(8.25, 1.45, 7.20)`；`InteractivePostLower` 位于 `(8.05, 0.25, 25.70)`。

GLB 的 `Column`、`Sign`、`Flag` 子树已在 Godot 实例变体中分开启用：上层只显示 `Sign`，下层只显示 `Flag`。柱体使用 `Wood_PaintedWarm` / `Wood_DarkEdges`，牌面和旗帜沿用 V2 的布料与金色材质。每根柱包含脚、柱身、顶帽三段静态碰撞；柱脚尺寸小于柱身。

## 自动回归

在项目根目录运行：

```powershell
blender.exe --background --python tools/build_revolution_square_interactive_posts.py
godot.cmd --headless --path . --import
godot.cmd --headless --fixed-fps 60 --path . --script res://tests/test_interactive_posts.gd
godot.cmd --headless --fixed-fps 60 --path . --script res://tests/test_interactive_post_hooks.gd
```

实测结果：

- Blender 背景构建成功，生成 16 个网格对象、导出 GLB 实际 3,008 个三角形（含倒角评估）；未生成新的 `.blend1` 备份。
- Godot 导入成功。
- `INTERACTIVE POST TESTS PASSED`：节点名/坐标、`Sign`/`Flag` 变体、专用路径层、分段碰撞、柱后阻挡、绕侧命中、越顶命中通过。
- `HOOK_SAMPLE ... hit=InteractivePostUpper`、`WALL_KICK_SAMPLE normal=... used=true`；`INTERACTIVE POST HOOK TESTS PASSED`：抓键按住时猫前爪真实射线钩住柱身并完成切向绕柱换向，独立贴柱空中碰撞读取墙法线后由后腿蹬柱向外起跳。

在默认 TeamMain 独立复验，两根柱子均可让角色连续走完围绕柱脚的八个路点。六次普通飞扑中，正面隔柱两次均未命中，持冠者保住国王头；从侧边和柱顶经过的四次均命中并掉冠。[逐次结果](../artifacts/revolution-square-posts/live.log) · [对局复跑脚本](../artifacts/revolution-square-posts/live_lunge.gd)

1280 × 720 实机截图显示上层告示柱和下层短旗柱的最终材质与布置。[上层争夺区](../artifacts/revolution-square-posts/upper-notice.png) · [下层侧坡口](../artifacts/revolution-square-posts/lower-flag.png)

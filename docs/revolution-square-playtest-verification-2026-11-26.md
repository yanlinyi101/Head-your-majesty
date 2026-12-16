# 巴黎革命广场试玩接入验收

2026-11-26。用户授权接入现有试玩并先备份，随后认可场景方向并要求补充大型封闭背景建筑。

## 备份和修改范围

- [接入前备份](../backups/playtest-before-revolution-square-2026-11-26-155420/README.md)：保存场景、脚本和配置共 63 文件，复制后及交付前重新检查 SHA-256，均与清单一致。
- `Arena.tscn` 引用 `RevolutionSquareArt.tscn`；Main 与默认 TeamMain 使用 V2。F7 专项练习场保留。
- 地面、三坡、前场中央跌落口、外围飞行边界及短墙沿用既有物理。灰盒视觉隐藏，短墙改用暖石色保留可见外观。
- 木框采用脚座、立柱、横梁、低横撑和金属片的分块碰撞；摊位、喷泉池、桶箱、路障和推车采用简单形状。水花、布饰、细装饰为视觉元素。
- Blender V1/V2 与下载原稿没有被本轮覆盖。角色、能力、计分和 BOT 产品脚本未改变。

## 主代理复验

Godot 4.6.2，命令形式：`godot --headless --fixed-fps 60 --path . --script tests/<测试名>.gd`。

接入前 `test_expanded_arenas`、`test_main_scene` 通过，日志保存在本轮证据目录。补齐道具碰撞后，主代理重新运行以下 9 个入口，均退出 0：

| 入口 | 核心验证 |
|---|---|
| `test_revolution_square` | V2 引用、八处补件、出生点净空、落头高度、场内道具阻挡 |
| `test_expanded_arenas` | 三坡双向通行、边界和前场击落回收 |
| `test_team_match` | 自然团队对局及结束 |
| `test_team_scoring` | 团队合法性规则 |
| `test_head_swap_input` | 抓头、举头和替换输入 |
| `test_local_players` | 本地玩家接管和共享场景 |
| `test_flight_view_head` | 飞行镜头与头部朝向，103 项检查 |
| `test_ultra_dive` | Ultra 飞行与俯冲，349 项检查 |
| `test_air_lunge` | 普通空中飞扑 |

所有日志位于 [本轮证据目录](../artifacts/revolution-square-playtest-2026-11-26/)。图形运行的 `test_quick_reset`、`test_control_settings` 也退出 0。

另有一项夹具问题已修正，一项角落问题保留跟踪，未将本轮记录为全套通过：

- `test_main_scene`：旧夹具在原点附近把方块放进新木框碰撞，`block` 查询命中 `FrameCollision`。已将受控夹具移到同一平台的空旷位置 `(0,2.5,6)`，保留所有抓取、计分、反转、结束释放及输入锁定断言；主代理重新运行退出 0。自然 180 秒观察未修改，首次 BOT 戴头为 1.92 秒。连同此入口，本轮 headless 共 10 项通过。
- `test_corner_knockoff`：右后角掉冠会受到新增最高木箱 `Barricades/CrateC` 影响，检测到王冠与 `BackWall` 交叠。诊断中仅移除该箱碰撞即可恢复接近原 Arena 的掉冠轨迹，其他路障逐个移除不改变结果。后续需调整道具布局或完善碰撞后掉冠净空，本轮没有为通过测试而隐藏该箱碰撞，也没有改动掉冠算法。

证据为 `diagnose-corner.log` 与 `diagnose-fixture.log`；后者在记录方块接触后访问了不存在的诊断节点并报错，仅采用报错前的接触结果，不计作通过的测试。用户随后确认场景方向并转入建筑参考图制作，角落掉冠问题留在看板继续跟踪。

## 图形证据

1280×720 实际 Godot 画面，主代理已查看：

- [默认出生视角](../artifacts/revolution-square-playtest-2026-11-26/default-spawn-1280x720.png)
- [高处全场](../artifacts/revolution-square-playtest-2026-11-26/overview-high-front-1280x720.png)
- [真实鹰 Ultra 空中姿态和相机](../artifacts/revolution-square-playtest-2026-11-26/flight-view-1280x720.png)
- [键鼠加两个模拟手柄的分屏](../artifacts/revolution-square-playtest-2026-11-26/split-screen-2pads-1280x720.png)
- [新建 1 玩家＋3 BOT 对局运行 30 秒后](../artifacts/revolution-square-playtest-2026-11-26/bot-run-claim-1280x720.png)

捕获脚本 `capture_revolution_square.gd` 在空中截图前断言鹰空中姿态和高度；自然 BOT 观察使用新的对局，记录 `bot_carrier_seen=true`，终点已再次掉头。分屏使用模拟设备加入，不等于实体手柄验收。没有进行稳定帧率基准或真人平衡验收。

## 新增建筑资产

[四张独立参考图](../art-library/environment/revolution-square/references/tripo/buildings/README.md)已生成并打包，分别是巴黎高层街屋、宫殿主楼、封闭堡垒与转角街区。目标是补充侧后方的大型不可通行背景；当前等待用户生成 GLB，图片未被视为已完成的模型或物理资产。

## 2026-11-28 右后角箱堆移除复验

后续复验定位到俯视图右后角凌空堆叠的三只箱子来自 `PROP_Barricades` 的 `Barricade_Crate_0/1/2` 及其十字木条，不是 Main/TeamMain 的动态 `CarryBlockA/B`。已从 `tools/revolution_square_props.py` 的生成流程移除对应视觉对象，并从 `scenes/RevolutionSquareArt.tscn` 移除 `Barricades/CrateA/B/C` 三个碰撞代理；`FlankProps/CrateA/B/C` 与三段路障保留。

V1/V2 Blender 源、V1/V2 GLB 已按同一生成流程重建。广场、落头、扩展障碍和新版 `test_external_playtest_arena` 均退出 0；网格、碰撞坐标、前后俯视图及 V2 导出审计见[专项证据](../artifacts/puppet-team-opening/rear-right-crate-removal.json)。

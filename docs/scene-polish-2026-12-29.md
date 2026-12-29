# 巴黎革命广场 · 3D 场景验收

2026 年 12 月 29 日，Godot 4.6.2，Windows x64。以 `5af2c9c` 的场景为基准。维持现有角色、场地布局、碰撞、积分规则及三场预赛试玩流程。评审范围为四个对局场景与练习场。

[同机位对照](../artifacts/square-finish/review.html) · [美术资产与重建方式](../art-library/environment/revolution-square/README.md) · [Windows 候选包](../artifacts/square-finish/HeadsOffParty-SceneRC-2026.12.29-win64.zip)

## 场景验收结果

| 场景 | 画面与交互检查 | 实机画面 |
|---|---|---|
| 抢头 | 王冠与月桂嵌花直接落在地面，旧立砖和边线不再遮盖物件。三条坡道、高台、车轮、集市和喷泉经近景复查。飞行俯视可见两层通路，临河开口有红白警示。 | [正面](../artifacts/square-finish/final/TeamMain-main.png) · [坡道](../artifacts/square-finish/final/TeamMain-ramp.png) · [临河](../artifacts/square-finish/final/TeamMain-edge.png) |
| 皇家合照 | 木质相机和三脚架落地，四个取景点的金边地毯均避开阶梯。Forward+ 和 OpenGL 兼容模式分别通过 13 组曝光计分，覆盖遮挡、边缘和多人入镜。 | [相机](../artifacts/square-finish/objectives/review-camera.png) · [第三点](../artifacts/square-finish/objectives/review-station-2.png) · [第四点](../artifacts/square-finish/objectives/review-station-3.png) |
| 断头快递 | 核对五种头部装在雕像上的位置。交付判定继续读取原有圆环半径，地砖不再遮挡标记。 | [雕像](../artifacts/square-finish/objectives/review-statue.png) · [猫头](../artifacts/square-finish/objectives/review-head-cat.png) · [螃蟹头](../artifacts/square-finish/objectives/review-head-crab.png) |
| 皇家保龄球 | 三个发球点和两端卫兵阵列对齐，保留护栏及后侧街面间距。球道模式隐藏河岸组，避免出现失去支撑的高台饰件。 | [球道](../artifacts/square-finish/final/RoyalBowling-lane.png) · [末端](../artifacts/square-finish/final/RoyalBowling-rack.png) |
| 练习场 | 五个中文站名、木台色区、滑翔箭头、着陆靶和近镜淡出的彩旗。原有训练点与操作范围保留。 | [出生](../artifacts/square-finish/final/AbilityPlaytest-play.png) · [高空](../artifacts/square-finish/practice/final-flight.png) |

合照第三点 Z 从 32 调到 31.70 米，第四点 X 从 0 调到 −0.72 米。相机、地毯、计分与 BOT 共用新中心，外框仍为 6.34 × 4.64 米。相邻楼梯的净距分别为 0.145 米和 0.15 米。这两处位置调整没有改变计分尺寸和规则。

## 验证与限制

- [35 项无窗口回归](../artifacts/square-finish/headless-final.log)全部通过，覆盖对局流程、碰撞、掉落恢复、实际 BOT 抢头、模式切换与分屏加入。另跑了[两种渲染器的合照、扑击和分屏截图](../artifacts/square-finish/graphical.log)。[分屏 20 张](../artifacts/square-finish/split/)使用模拟手柄席位，分辨率为 1440×810 和 1920×1080。
- 已核对 ZIP 内的六个文件及 CRC，解压启动 EXE。使用同版 Godot 和调试版扩展读取解压包内 PCK，另拍 [32 张场景图](../artifacts/square-finish/final.log)和 [19 张目标近景](../artifacts/square-finish/close.log)。在本机日志中未见导出、启动或上述两组复拍报错。链接中的实机图和构建留在本机，Git 不跟踪 `artifacts`。
- 部分快速退出的测试会提示资源尚未释放。详细排查曾定位到 OGG 音频流及其数据包，等待音频混合器后退出的画面采集未重现。未更改音频逻辑。
- 本包为本地场景候选版，沿用项目内部版本号 `2026.12.16.1`。尚未在低配机、实体手柄多人长局或异地网络上验收，未上传或发版。

## 本机性能

RTX 5070 Ti，Forward+，1920×1080，关闭垂直同步。每种席位分别采样 240 帧暂停开场和 1,000 帧运行中开场。运行中计时为相邻 Godot 帧间隔，含游戏逻辑与渲染调度。四分屏席位模拟加入，未持续输入。短测不代表整场最差情况。

| 席位 | 开场绘制调用，改前 → 改后 | 开场提交图元，改前 → 改后 | 运行中中位数 | 运行中第 95 百分位 |
|---|---:|---:|---:|---:|
| 单人 | 1,088 → 1,037 | 187 万 → 199 万 | 1.48 毫秒 | 2.27 毫秒 |
| 四分屏 | 5,616 → 5,345 | 933 万 → 984 万 | 3.28 毫秒 | 5.19 毫秒 |

新增装饰增加了图元数量。暂停开场的四分屏第 95 百分位从 2.66 毫秒增至 3.62 毫秒，低配机器仍需复核。[基线](../artifacts/square-finish/perf-before.log) · [当前采样](../artifacts/square-finish/perf-final.log)

ZIP SHA-256 为 `de28957725d9670813b5479da27a1320275b98e06fc02d4c34bfa2caa8682ad1`。

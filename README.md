# Heads Off Party (Head, Your Majesty)

**GitHub**: https://github.com/yanlinyi101/head-your-majesty

项目愿景：没头角色在革命后的巴黎广场争抢脑袋，以团队抢头为主、个人 FFA 混战为辅。默认 2v2 试玩由 1 玩家和 3 个 BOT 组成。佩戴或稳定抓持国王头能为队伍积攒“合法性”，每个参赛者还可以在本局中选择猫、鹰、公羊、螃蟹或青蛙的成对部件。

- 引擎: Godot 4.6.2
- 语言: GDScript
- 「快速抢头」和「四场巡回」的赛前准备页可选 **1v1、2v2、3v3**，默认 2v2。空位由电脑补齐，巡回换场和再战沿用所选人数。
- 每位真人开赛前都要确认 1–10 个字符的玩家 ID，可直接确认预填的「玩家1」等名字。巡回换场和再战沿用原 ID。胜方 MVP 展示 7 秒，主标题为玩家 ID，角色佩戴本场累计使用最久的动物头。时长相同取先戴的，全程没戴过动物头则展示木偶。
- 「好友联机」建房后由房主在「玩法设置」中切换人数。快速抢头最多支持 6 名联机玩家。已占用或预留的席位超出容量时，相应选项会禁用。所有人需使用同一试玩包。当前源码的菜单左下角应显示 `2026.12.29.1-net4`，与旧版 `net3` 不互通。

## 2026.12.29.1 试玩版本与回退

本轮修复了同帧交单、抢头末段提示及联机掉冠原因，补上合照零分、决赛技能和保龄球乌龙提示。[项目看板](docs/project-progress-board.md)记录了验证范围与待试玩项。菜单、反馈文件首行和联机日志共用完整版本号。发包前用 [SHA256SUMS.txt](artifacts/steam-playtest-2026.12.29.1/SHA256SUMS.txt) 核对 ZIP 和解压后的 PCK。

`playtest/2026-12-16` 包含广场和球道场景修补、十种肢体图标和选择框、分级碰撞反馈。当时的补丁 `playtest/2026-12-16.1` 修复了球道护栏和街面重叠引起的闪烁。联机时请使用同一版本。Git 仓库包含运行所需的素材，离线美术原稿、测试截图和导出的试玩包保存在本机。

要回到本轮修复前的 `d700460`，先保存自己的改动，在干净的工作区运行以下命令。切换后用 Godot 4.6.2 重新导入项目即可试玩。

```powershell
git fetch origin --tags
git switch --detach playtest/2026-12-29-before
godot --headless --import
godot --path .
```

关闭游戏后用 `git switch -` 返回原分支，再运行一次 `godot --headless --import`。如需从旧版继续开发，在旧版上运行 `git switch -c codex/restore-2026-12-29`，即可保留新版提交。

## 试玩内容

已接入国王头，以及猫、鹰、公羊、螃蟹、青蛙的头与四肢模型。调试场按 F6 可分别修改头、前肢对和后肢对。五种动物头都能掉落与拾回。普通能力、Ultra、符文和练习场均进入实际角色流程。支持键鼠加最多三个手柄本地分屏，未加入的席位由 BOT 填充。五种角色的规则与操作见[角色设计与数值表](docs/character-design-2026-12-02.md)。前批验收见[11 月 22 日认可修改验收](docs/approved-feedback-verification-2026-11-22.md)，此前见[Ultra 加速与分侧鹰爪验收](docs/ultra-dive-verification-2026-11-19.md)、[鹰空中动作验收](docs/eagle-air-pose-verification-2026-11-19.md)、[试玩修复验收](docs/playtest-polish-verification-2026-11-17.md)与[团队试玩验收](docs/team-animal-playtest-verification-2026-11-17.md)，后续顺序见[项目计划](docs/project-plan-2026-11-17.md)，资产见[美术索引](art-library/README.md)。

## 四肢与双手试玩

完整解压 [Windows x64 试玩包](artifacts/steam-playtest-2026.12.29.1/HeadsOffParty-2026.12.29.1-win64.zip)，将全部六个文件保留在同一目录，双击 `HeadsOffParty.exe`。选择「快速抢头」直接进决赛，或选「四场巡回」依次玩 **合照 → 断头快递 → 皇家保龄球 → 抢头决赛**。在赛前准备页按手柄 Start 加入，确认两队席位后开赛。练习场提供约 30 秒抓举教学，可暂停后跳过。

「决赛再战」保留席位与队伍。巡回决赛再战保留本轮各预赛胜队，技能从 30 秒重新充能，平局不发奖励。「再玩一轮」从合照重新开始。快速局没有预赛奖励。公开版用 Esc 或已加入的标准手柄 Start 暂停，返回主菜单后需重新加入。[本轮排期与验收证据](docs/试玩版开发排期-2026-12-13.md)

开发时从根目录运行 `godot --path .` 进入同一主菜单。直接启动 `scenes/TeamMain.tscn` 可进入独立调试场。观察员可用 `godot --path . -s res://tools/observe_team_playtest.gd` 记录独立抢头局。[试玩验收清单](docs/对外试玩项目管理清单.md) · [音效来源](art-library/audio/README.md)

**调试入口与各场规则。** 以下 F 键供从编辑器直接启动场景时使用。玩家从主菜单开赛后，用结算页进入下一场。

| 入口 | 怎么玩 |
|---|---|
| **F2 给陛下拍张照** | 快门响时，让身体任一部位压住黄框或落在框内，跳起来也算。戴着的动物头入镜得 5 分，照片里每多看见一只手臂或一条腿再加 1 分，每人每张最多为本队得 9 分。无头、头被完全挡住或全身出框都得 0 分。黄框附近的玩家会在自己的画面看到纠正提示。 |
| **F3 断头快递** | 开局八颗动物头分散落下。场上始终补足八颗，玩家手里和头上的都算在内，至少一颗符合当前订单。戴上点名的头进入雕像黄圈，自动交单得 1 分。多人同一帧符合条件时，离雕像中心水平距离最近者交单，等距随机选一人。 |
| **F4 皇家保龄球** | 56 × 16 米球道两端各有十名卫兵，按 1、2、3、4 排成三角阵。按 **C** 飞扑击球，撞倒对方卫兵每瓶得 1 分，乌龙球给对手加分。仅能确认己方球员击倒本方卫兵时显示「本球乌龙」。全场连续 2 秒没有新增得分，两端倒瓶一起复位。[十瓶球道全景](artifacts/preliminaries-2026-12-08/tenpin-overview.png) |

预赛结算会说明胜队技能的用途。抢头决赛开场后充能 30 秒，首次就绪时短暂显示操作提示，未使用时保留一次。实际用掉后再等 30 秒。

| 赢下的预赛 | 默认操作（手柄按住摇杆键再按面键） | 决赛效果 |
|---|---|---|
| 皇家保龄球 | **4** / 摇杆 + A | 每人独立。先预备，再用普通飞扑命中对手，使其横躺滚动约 6 米。滚动途中能撞落其他角色的头，滚完后自身佩戴的头脱落。扑空保留机会。 |
| 断头快递 | **5** / 摇杆 + B | 每人独立。将自己戴着的动物头向前投出，可撞倒对手、打掉动物头或国王头。无头或佩戴国王头时保留机会。 |
| 给陛下拍张照 | **6** / 摇杆 + X | 全队共享。发动者自由行动，其余角色含队友定住 1 秒。比赛倒计时继续。 |

2v2 的四名参赛者都以无头木偶开局。珊瑚红、青绿两套弄臣服区分敌我。选一对前肢或后肢，就替换对应两条木偶肢体。开局第 5 秒，广场会落下第一颗随机动物头，此后每隔 3–6 秒随机落下一颗。落地、空中、手持及佩戴的动物头合计最多 8 颗，国王头独立计数。可以按住鼠标抓起动物头，再按 R 举过头顶佩戴。BOT 经过时也能拾起手边无人抓持的动物头。

装上猫前爪后，按住对应鼠标键钩住柱子或矮墙，沿着它移动满 0.75 米，跑速就会提高 30%。松开最后一只钩住地形的爪后，加速再持续 2 秒。可以在 F7 的圆柱旁练习绕柱出弯。

| 操作 | 行为 |
|---|---|
| WASD / 鼠标 | 移动 / 转向与视角。蟹后肢点按 A、D 横移，公羊冲锋按住 W 加速、松开刹车 |
| 鼠标左键 / 右键 | 通常按住对应手抓物、抓玩家或猫爪钩挂，松开放手；飞行期间新按下改为施放对应侧鹰后爪，缺爪侧仍用前手 |
| 按住抓取键并向上看 | 抬高双手，把抓住的头举到头顶；向下看放低手臂 |
| 按住 R | 抬高双手；继续按住抓取键才能保持握持 |
| 抓头举到头顶 | 国王头自动戴上并开始计分；动物头恢复外观/身份但不计分；E 不再直接戴头 |
| Space | 跳跃；猫后腿可蹬墙，蛙后腿向前跨跳。空中按住时鹰翼滑翔 |
| C | 地面或空中普通飞扑。鹰 Ultra 飞行中按一次加速，再按一次退出 |
| E | 公羊前肢横扫、蟹钳格挡或蛙前掌落地卸力。举钳默认左侧，按住向右移动时举右钳 |
| F | 羊后蹄向后踹，鹰后爪在空中取头。青蛙 Ultra 弹舌、鹰 Ultra 特殊取头优先使用此键 |
| Q | 释放存招。猫加速加跳，鹰自由飞行，公羊向前冲锋，螃蟹举起两侧目标自动前抛，青蛙获得两次弹舌 |
| 1 / 2 / 3 | 从个人候选中选一对前肢或后肢，左右同时装备。标准手柄使用十字键 ← / ↑ / →，单只横握 Joy-Con 按住 − 或 + 再按下方 / 右方 / 左方面键 |
| Esc | 主菜单进入的本地对局中打开暂停菜单。独立调试场释放鼠标和双手，再次点击捕获鼠标 |
| F2 / F3 / F4 | 合照 / 断头快递 / 皇家保龄球，再按一次当前模式键返回团队抢头 |
| F5 / 快速重置按钮 | 重开当前对局；点击按钮前按 Esc 释放鼠标，结算后也可使用 |
| F6 / F7 | 暂停并自由装配 / 对战与练习场切换 |

先练习单手抓起、双手抓起与放下，再抓国王头向上看举至头顶，也可按 R 抬手。团队模式中，单人稳定抓持游离国王头超过 0.25 秒后按佩戴的一半速度增加合法性；普通鹰爪也计入，同人手脚去重，任何多人争持都暂停。Ultra 生效者不能计分，戴冠立即结束 Ultra 并转入佩戴计分。

团队回合上限 3 分钟，任一队累计达到 **90 合法性**立即获胜，无需连续佩戴；队友小数分及有效半速接触都计入。双方卡片显示当前分数/目标与进度条，结算注明达标或超时。无人达标时超时高分队胜，本轮同分沿用平局。F5 或快速重置按钮重开后目标进度归零。

**局内选肢体。** 开局每人选一对，经过 1 分钟（时钟倒数到 **2:00**）再选一对。每次从五种动物的十对前、后肢中抽出三张不同的卡。选中就能用对应技能，“已装”表示保留现有动作。选卡时比赛继续，未用机会保留到本局结算。戴着国王头也能更换四肢、继续计分。手柄在开局前三秒按 Start 可接手该席位的开局机会，之后加入则继承该席位已有的装备和待选次数。F7 练习场可自由试装。[单屏画面](artifacts/part-picks-2026-11-27/opening.png) · [四人分屏](artifacts/part-picks-2026-11-27/four-players.png)

前手也可抓住附近仍可交互的队友或敌方身体，按住并移动能拖动整个角色，墙体会阻挡；可由一人拉开守方、另一人争头。两手实际抓物、抓人或钩挂时禁止普通飞扑，空按双键不限制，松开一手后恢复；鹰 Ultra 的 C 飞行加速保持可用。重生、销毁、手柄退出及结算会清理抓取关系。

正面飞扑按命中前沿撞击方向的相对接近速度判断，贴墙不会因位移被挡而免掉头；同速追随和侧擦不按全速冲撞计算。墙角落头会寻找场内空位，仍可走近争抢。佩戴国王头时移动倍率为 **0.72**：普通玩家 4.32 米/秒、BOT 3.744 米/秒；失冠恢复，手持/爪持不套用此惩罚。见[本轮验收与截图](docs/approved-feedback-verification-2026-11-22.md)。

戴上国王头时，原动物头掉到身体侧边成为可抓取物件。失冠后保持无头，捡回动物头并举到头顶即可重新戴上。已经戴着国王头时，也可抓起动物头并按 R 举起替换：国王头掉到身侧、停止佩戴计分，新动物头戴上；空手 R 只抬手。F6 装配面板仍不能直接修改戴冠头槽。越界重生保留当前部件身份，F5 重新初始化整个场景。

移动和金色符文充能，满能按头 50%、前肢对 25%、后肢对 25% 抽取一招。空槽跳过，剩余权重按比例分配；存招不会随换部件改变。戴冠时能量/存招锁定。鹰 Ultra 抓空也消耗机会；手持物或钩墙都占用对应手，双手满时提示腾手且不自动丢物。

鹰 Ultra 的 C 加速无需持续按 C 或 W，约 0.35 秒从 6 米/秒升到 18 米/秒（三维总速），只允许水平至垂直向下 90°；向上看会拉平。第二次 C 平滑降速后可恢复拉升，无方向输入则减速悬停。加速转向和身体朝向带惯性，视角仍跟手，退出加速时不会突然翻身；上身强撞墙会取消加速并摔落。当前头槽不影响已释放的鹰 Ultra。

展翼滑翔与鹰 Ultra 飞行中，左/右鼠标施放左/右鹰后爪。爪抓住后松开鼠标继续携带，落地等原有条件自动松爪；不会同时触发前手，也不消耗 F 的 Ultra 一次特殊抓取。起飞前已按住的前手保持到本次松开，缺鹰爪的一侧仍可正常前手抓取。详见[加速与分侧鹰爪验收](docs/ultra-dive-verification-2026-11-19.md)。

鹰翼滑翔与鹰 Ultra 飞行时，躯干会逐渐横卧，空中后肢不再交替走步。下降接近落点时，至少一只鹰后爪即可提前抬身、放下后肢落地；没有鹰后爪则摔落并沿原流程起身。左右单爪均有效，手中或脚爪抓着的头不会被误判成自己的落地面。详见[鹰空中动作验收](docs/eagle-air-pose-verification-2026-11-19.md)。

飞行中镜头会平滑升高并后拉，扩大可见范围，落地恢复原构图；鼠标和手柄仍自由控制视角。鹰头会绕颈部抬起向前看，随身体收身自然恢复，猫头和戴冠外观保持原规则。抬视角时额外补偿镜头高度；Esc/失焦仍跟随角色，结算保留当前画面。见[飞行视野与鹰头验收](docs/flight-view-head-verification-2026-11-19.md)。

飞扑落地或受到重击会倾倒、松手，戴着的头也会掉落。低速接地稳定后自动起身；倒地和起身时不能抓取或再次飞扑，恢复后松开再按鼠标键即可抓取。普通空中飞扑保留自然上升/下落速度，每次离地最多一次；地面飞扑自身离地也计入。比赛结束时角色保持当前姿态定格。当前仍是可控躯干配合刚体四肢的混合物理灰盒，完整自由布娃娃、攀爬和最终手感仍属后续探索。

默认 E 施放前肢技能。对战场与练习场的地板面积均扩大到原来的 9 倍（长、宽各 3 倍）：对战两块平台各 30×30，练习地板 96×72；人物、训练障碍、抓取距离与开局出生位置保持原尺度。

上身现为腰部支撑的独立物理刚体：起步时下半身先移动，上身后仰；持续走动中上身前倾过冲并逐渐回正，停步时再回摆。肩臂和戴上的头随上身运动，小碰撞可引起晃动；移动相机保持稳定。强冲击仍沿用飞扑、倒地和起身规则。

## 本地手柄试玩

本地按手柄 **Start** 加入。1v1 时手柄和键鼠分属两队。2v2 和 3v3 时第一个手柄接管珊瑚队队友，之后两个接管青绿队。本地最多支持键鼠一人加手柄三人，两人左右分屏，三至四人四格分屏，各自独立视角和抓取。以下映射已通过按设备编号发送的模拟输入测试，按钮兼容性和手感仍需实机试玩。

| 手柄操作 | 行为 |
|---|---|
| 左 / 右摇杆 | 移动 / 视角 |
| LT / RT | 通常按住左 / 右手抓取；飞行时新按下施放对应侧鹰后爪，缺爪侧仍用前手 |
| A / B / X | 跳跃及按住展翼 / 飞扑或鹰 Ultra 加速 / 前肢技能 |
| Y / RB / LB | Ultra / 鹰爪、后踹或 Ultra 取头 / 抬手 |

拔出手柄会释放持物并恢复该席位 BOT。应用失焦时清空输入。独立调试场按 F6 暂停并编辑键鼠玩家的装配，F7 进入单人练习场，返回团队场景后重新按 Start 加入。调试场按 F5 重置时保留手柄席位和已有预赛胜队，技能重新充能。

### 内测键位与单只 Joy-Con

公开试玩从主菜单或本地暂停菜单进入「按键设置」。独立调试场可按 **F8** 打开设置，按 F8 或 Esc 返回。选择键鼠、双摇杆手柄或单只横握 Joy-Con，点击动作旁的键位，再输入新键。重复键位会交换，也可恢复默认。改键会立即保存到本机，同类手柄共用配置。

Windows 上先用蓝牙分别配对 Joy-Con (L) 和 Joy-Con (R)，再运行 `tools/start-local-playtest.cmd`。启动器在 Godot 初始化前配置 SDL，以横握模式分别读取每只 Joy-Con。使用 Godot 4.6.2，且 `godot` 命令需在 PATH 中。团队对战里，左 Joy-Con 按 **−** 加入，右 Joy-Con 按 **+** 加入，每只独立占一个手柄席位。

| 横握 Joy-Con 默认输入 | 动作 |
| --- | --- |
| 摇杆 / 按下摇杆 | 移动或转视角 / 切换两种模式 |
| SL / SR | 左手 / 右手抓取，飞行时为分侧鹰爪 |
| 下方 / 右方键 | 跳跃或展翼 / 飞扑或鹰 Ultra 加速 |
| 左方 / 上方键 | 抬手举头 / Ultra |
| 原来的 L 或 R 肩键 / ZL 或 ZR | 后踹或取头 / 前肢技能 |

## 当前版本验证

```powershell
# Godot 4.6.2 与 Windows 导出模板。每次新发包先递增 project.godot 的 config/version，脚本拒绝覆盖已有 ZIP。
.\tools\build_steam_playtest.ps1 -Godot Godot_v4.6.2-stable_win64_console.exe
# 本机联机回归使用 Python 3.11+。仅写 --pack 时读取当前版本，显式路径可验证实际解压的 PCK。
python tools/test_online.py --players 6 --impaired --pack .\artifacts\steam-playtest-2026.12.29.1\windows\HeadsOffParty.pck
```

### 历史验收脚本（仅本机）

```powershell
# 11 月 22 日的 46 个回归入口及 5 个图形入口（每个测试隔离键位设置）
python artifacts/approved-feedback-2026-11-22/run_acceptance.py
python artifacts/approved-feedback-2026-11-22/run_acceptance.py --graphics

# 前批 42 个入口与 Ultra 加速/分侧鹰爪图形验收
python artifacts/ultra-dive-2026-11-19/run_acceptance.py
python artifacts/ultra-dive-2026-11-19/run_acceptance.py --graphics

# 前批鹰空中动作验收
python artifacts/eagle-air-pose-2026-11-19/run_acceptance.py
python artifacts/eagle-air-pose-2026-11-19/run_acceptance.py --capture

# 前批试玩反馈回归（包含前批 32 个入口）
python artifacts/playtest-polish-2026-11-17/run_acceptance.py

# 依次运行图形输入/重置回归、捕获与默认渲染启动检查
python artifacts/playtest-polish-2026-11-17/run_acceptance.py --graphics

# 最终输入夹具复验，包含不固定帧率的图形与 headless 输入
python artifacts/playtest-polish-2026-11-17/recheck_inputs.py
```

11 月验收结果与限制见[11 月 22 日认可修改验收](docs/approved-feedback-verification-2026-11-22.md)，前批见[飞行视野与鹰头验收](docs/flight-view-head-verification-2026-11-19.md)、[鹰空中动作验收](docs/eagle-air-pose-verification-2026-11-19.md)与[试玩修复验收](docs/playtest-polish-verification-2026-11-17.md)。下面保留早期物理原型的单项运行命令。

## Phase 1 验证

```powershell
# 跑 headless 测试
godot --headless --path "." --fixed-fps 60 -s res://tests/test_runner.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_physical_rig.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_hands.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_auto_wear.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_single_hand_wear.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_mouse_lift.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_main_scene.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_leg_gait.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_hud.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_dive_recovery.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_dive_integration.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_soft_torso.gd
godot --headless --path "." --fixed-fps 60 -s res://tests/test_soft_torso_integration.gd

# 快速重置的真实 GUI 交互回归（需要图形窗口）
godot --path "." --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 60 -s res://tests/test_quick_reset.gd

# 启动交互
godot --path "."
```

详见：

- 墙角争夺、抓人、双手限制与团队 90 合法性目标：[11 月 22 日验收](docs/approved-feedback-verification-2026-11-22.md)
- 当前团队、普通能力、Ultra 与本地分屏验收: [docs/team-animal-playtest-verification-2026-11-17.md](docs/team-animal-playtest-verification-2026-11-17.md)
- 前一批五槽、猫头与 Ultra 基础验收: [docs/slots-heads-ultra-foundation-verification-2026-11-17.md](docs/slots-heads-ultra-foundation-verification-2026-11-17.md)
- 项目进度管理（阶段、任务、待决策规则）: [docs/project-progress-board.md](docs/project-progress-board.md)
- 四肢与双手阶段验收: [docs/physical-hands-verification-2026-09-17.md](docs/physical-hands-verification-2026-09-17.md)
- 局内 UI 与飞扑摔倒验收: [docs/match-ui-dive-verification-2026-09-20.md](docs/match-ui-dive-verification-2026-09-20.md)
- 柔软上身与碰撞验收: [docs/soft-torso-verification-2026-11-12.md](docs/soft-torso-verification-2026-11-12.md)
- 最新设计讨论（短回合肉鸽与身体部件构筑）: [docs/design-notes-2026-09-11.md](docs/design-notes-2026-09-11.md)
- 项目背景: [docs/project-brief.md](docs/project-brief.md)
- 历史详细规格与 Phase 1 实现计划：当前工作区缺失，待找回；最新方向与执行状态见上方设计记录和进度管理。
- 手动冒烟清单: [docs/phase1-playtest-checklist.md](docs/phase1-playtest-checklist.md)

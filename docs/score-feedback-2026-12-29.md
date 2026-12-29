# 抢头与预赛的正反馈设计

本轮要让玩家能在一次动作后回答三个问题。「我做成了什么？」「这次给队伍带来多少分？」「现在最值得做什么？」

这里把正反馈理解为成功动作带来的即时确认、进度和成就感。沿用原有胜负、技能、时长和积分倍率，避免领先队凭额外战力持续扩大优势。下文的时长、位置和音量是本轮试玩参数。

## 研究依据

| 阅读材料 | 研究能支持什么 | 本轮做法 |
| --- | --- | --- |
| [Kao 等，CHI 2024，How does Juicy Game Feedback Motivate?](https://people.csail.mit.edu/dkao/pdf/3613904.3642656.pdf) §5.5–6 | 1,699 人预注册实验。跟随成功程度的反馈有帮助，单纯放大动作的实验条件反而降低体验。作者讨论了动作与结果难以对应的可能影响。 | 击中、有效格挡、个人进分、团队进分各自触发。扑空没有命中奖励。 |
| [Hicks 等，DiGRA 2018，Good Game Feel](https://dl.digra.org/index.php/dl/article/download/936/936/933) 表 10 | 17 名开发者调查和两个商业游戏案例给出检查框架，强调动作反馈、局势变化和主题一致性。 | 个人提示靠近角色，队分与胜负留在电视台计分条。声音强度随事件变化。 |
| [Lee 等，2017，Design Aspects of Scoring Systems in Game](https://www.scirp.org/pdf/ADR_2017011715545768.pdf) §2.3、§4 | 34 名参与者对计分功能的判断归纳为可感知性、可控性及与成就的关联。该分类不决定分值平衡。 | 个人小数进度、队分、达标距离分别显示。合照一次曝光可以给多人计分。 |
| [Przybylski、Rigby、Ryan，2010，A Motivational Model of Video Game Engagement](https://selfdeterminationtheory.org/SDT/documents/2010_PrzybylskiRigbyRyan_ROGP.pdf) 第 155–156、164 页 | 动机理论综述把适度挑战和及时、具体的表现反馈与胜任感相联系。 | 交单、入镜与连倒直接写明得分动作。败队也有能看见的贡献。 |
| [Cruz、Hanus、Fox，The need to achieve](https://jcsites.juniata.edu/faculty/kruse/SeminarResearch/Fall%202016%20Papers/videoReward.pdf) §3、§5.4 | 36 人、9 组焦点访谈。表现型徽章可以表达能力，频繁打断游戏的奖励也可能令玩家反感。研究对象是主机成就系统。 | 用局末单项表彰尝试迁移这一观察。并列共享，零值留空，不在交战中发奖章。 |
| [Juul 与 Begy，2016，Good Feedback for Bad Players?](https://www.jesperjuul.net/text/juiciness.pdf) 结果与讨论 | 46 人的初步海报研究。丰富反馈版本的主观质量评分较高、游戏得分较低，两项差异均未达到显著性。 | 合并快速连倒，限制普通进分动画时长。试玩同时看主观爽感和实际判断错误。 |

任天堂的[一般比赛说明](https://www.nintendo.com/jp/ichikara/av5ja/03_en.html)将团队涂地胜负和个人涂地贡献分别体现。[官方更新记录](https://en-americas-support.nintendo.com/app/answers/detail/a_id/61257/)还提到鱼虎模式的领先播报和按队友使用信标次数统计的奖牌。这些例子启发了队分与个人贡献分开呈现、等完整事件结束再播报的做法。本作继续使用自己的木偶角色、皇家电视台视觉和现有音效。

## 玩家能看到什么

| 场景 | 即时反馈 | 结算口径 |
| --- | --- | --- |
| 抢头 | 佩戴每秒 1 分，稳定独持 0.25 秒后半速。个人下一分的进度在左下角，每累计 5 分突出显示一次。顶部显示团队新增分数、进度和领先变化。 | 合法性按队内未取整分数相加后取整，个人贡献保留小数，显示到十分位。例子是两人各得 0.5，队伍已得 1 分。 |
| 皇家合照 | 戴着的动物头入镜 +5，每只可见肢体 +1，每人最多 +9。快门后按入镜座位显示，双方在同一张照片中的得分一起判断领先变化。 | 按快门时的参赛者与可见部件记账。队友单独入镜不会触发自己的得分提示。 |
| 断头快递 | 先匹配目标头，再戴着进圈成功交单，实际交单者 +1。 | 手持、头不对、人在圈外均不计分。 |
| 皇家保龄球 | 同一队短时间连倒合并为一条增长的提示，个人提示只合并自己的倒瓶。 | 根据击球和倒瓶传递归属。无主球、乌龙只给受益队记分。 |
| 对抗 | 有效命中、重击、格挡短暂提示，个人得分提示优先。 | 命中统计对敌的已确认碰撞，格挡统计成功挡住对手的次数。友军、球体不计，均不改变队分。 |
| Ultra | 抽中时展示效果。可释放时，头顶显示按键和短语 3 秒，随后留在右下角。发动后按键换成倒计时，青蛙和鹰在能出手时提示下一步。 | 不改变抽取概率、技能数值和计分规则。预赛的鹰只提示飞行。 |

个人数据按本场角色席位累计。手柄接手电脑时保留该角色的已有数据。联机沿用主机裁决，个人小数进度随角色快照传输，重复快照不重播得分。建议所有客户端使用同一份包。

## 验证和试玩

新增 [计分反馈回归](../tests/test_score_feedback.gd) 覆盖小数合并、重复刷新、追平与反超、赛点距离、同张照片两队同得分、分屏连倒、败队表彰、并列与零值。实际动作、可见部件、声音和联机由对应专项测试覆盖。

可用以下命令复查。后两条需要图形窗口。

```powershell
godot --headless --path . --fixed-fps 60 -s res://tests/test_score_feedback.gd
godot --headless --path . --fixed-fps 60 -s res://tests/test_match_audio.gd
godot --headless --path . --fixed-fps 60 -s res://tests/test_world_replica.gd
python tools/test_online.py --players 2 --impaired
godot --path . --rendering-method gl_compatibility --fixed-fps 30 -s res://tests/test_royal_photo.gd
godot --path . --rendering-method gl_compatibility --fixed-fps 30 -s res://tests/capture_score_feedback.gd
```

本机截图来自受控场景。合照使用真实快门与渲染，快递使用实际交单判定，抢头主动推进比赛时间，保龄球与对抗统计用定向事件展示。另有物理倒瓶与碰撞专项回归。截图保存在本机 artifacts 目录。

[反超](../artifacts/score-feedback/reversal.png) · [个人里程碑](../artifacts/score-feedback/milestone.png) · [赛点](../artifacts/score-feedback/goal.png) · [交单](../artifacts/score-feedback/delivery.png) · [分屏合照](../artifacts/score-feedback/split-photo.png) · [连倒](../artifacts/score-feedback/pins.png) · [决赛表彰](../artifacts/score-feedback/result.png)

### 2026-12-29 本机验收

- Godot 4.6.2 的 [92 个无界面脚本](../artifacts/score-feedback/regression/summary.txt) 均通过。随后针对最终变更又运行了 [14 个专项脚本](../artifacts/score-feedback/final/)，包括新增的计分反馈测试。这两组有重叠。部分脚本退出时仍报告资源占用，抽查 [test_team_target 详细日志](../artifacts/score-feedback/final/target-teardown.log) 可见音频流与播放对象。
- [图形合照](../artifacts/score-feedback/test_royal_photo.log)、[HUD 与键位](../artifacts/score-feedback/test_hud.log)、[重开](../artifacts/score-feedback/test_quick_reset.log) 和 [20 组分屏截图检查](../artifacts/score-feedback/split.log) 通过。分屏覆盖 1440×810、1920×1080 下的双人和四人。手柄输入由测试模拟。
- Windows x64 试玩包完成压缩校验、解压文件比对和程序启动检查。用包内 PCK 在本机跑了[六进程 3v3 联机回归](../artifacts/score-feedback/packed-online.log)，模拟主机消息延迟 80 毫秒并丢弃每第四个世界更新，覆盖两局结算、掉线接管和换人。未验证真实异地网络或 Steam 房间。内置版本号沿用项目现值，本机用独立目录和压缩包名区分本轮构建。

**真人体验尚待验证。** 建议用同一组玩家、相同人数和相同玩法对照前后两版，交换先后顺序。每局结束前后分别记录下列问题。

1. 分数变化后请玩家说出谁得了分、为什么、哪队领先。记录答错和漏看的次数。
2. 赛点能否快速说出离胜利还差几分？四人分屏时，有没有被横幅遮住目标或误认队友的得分？
3. 问每位玩家「刚才哪一下最爽？」和「哪条提示太多？」。败队成员能否说出自己帮上忙的具体动作？
4. 记录自愿再战人数，并分别比较命中确认、得分爽感、声音疲劳和画面可读性。自动测试只能确认触发和表现是否符合规则。
5. 第一次抽到 Ultra 时，玩家能否说出效果并找到释放键？留意青蛙第一次拉头后能否看出还剩一次，以及鹰靠近王冠时能否抓住机会。

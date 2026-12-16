# 《陛下，头掉了！》Suno 音乐与拟音制作单

目标是让玩家闭眼也能听出木偶抓住、撞上、掉冠的区别。当前试玩已有可循环配乐、赛点加层、喷泉环境及观众录音。这份制作单用于制作更有角色感的发行候选。建议先做第 1 首，把它放进游戏听一整局，再决定是否替换已接入的录音。

## 1. 广场抢头主题

在 Suno 的 Create 中进入支持自定义风格的创作模式，打开 **Instrumental**，标题填 **Promenade des pantins**。下段粘进 Styles。先生成两版，选拨弦轮廓在小音量下还清晰的一版。Suno 实际生成的时长、拍速和调性需要在音频编辑器里核实。[Suno 自定义模式说明](https://help.suno.com/en/articles/3726721)

```text
Instrumental chamber comedy for a hand-painted French puppet theatre in a sunny public square. D major, 112 BPM, 2/4. A nimble four-note question on pizzicato strings, answered a little late by a warm bassoon and a single clarinet. Light wooden accents and breathing room between phrases. Keep the low mids clear for footsteps and cloth impacts. Begin on beat one. Write a repeating 32-bar A–A'–B–A' dance that turns back into the first downbeat. Intimate dry ensemble, playful chase, gentle dynamics, no lyrics, no choir, no applause, no big ending.
```

**挑选与剪辑。** 从稳定段截 32 小节，112 BPM 时约 **34.286 秒**。把第一个强拍放在样本起点，在下一轮相同强拍前切断；尾部有混响时，将余响折回开头。连续循环三次，再用单声道试听。若生成速度漂移，先在 DAW 对齐节拍或选择另一版。确认后导出 `promenade.ogg`。

## 2. 赛点打击乐层

保留同一首主旋律。打开 **Create → Sounds → Loop**，BPM 填 112。单独制作 4 或 8 小节的打击乐，裁齐节拍后拼至与主轨完全相同的采样长度。在同一工程同一起点播放两轨，正常比赛只听主旋律，赛点推入鼓层。[Suno Sounds 操作](https://help.suno.com/en/articles/10625537)

```text
Percussion only, 112 BPM, 2/4, eight-bar loop. Tiny wooden theatre blocks, footsteps of felt mallets and soft brushed snare. A small extra pickup every fourth bar, restrained urgency for a close score. Close dry microphone. Steady tempo, leave the downbeat clear, no melody, no bass line, no crowd, no final hit.
```

若 Loop 生成了整段乐队，把提示缩成 `dry woodblock and brushed snare only, 112 BPM, two-beat dance loop` 重试。导出 `match-point.ogg`。在游戏中先触发争持、再接近目标分，确认鼓层进入时只有紧迫感变化，旋律和拍点连续。

## 3. 三种难找的纸偶拟音

在 **Create → Sounds → One Shot** 中每次只生成表中一项。优先保留起音干净、无需背景音乐就能认出的版本。下面的秒数是裁剪目标。[官方 One Shot 说明](https://help.suno.com/en/articles/10625537)

| 用途 | 可直接粘贴的提示词 | 选片标准 |
|---|---|---|
| 国王头脱榫，可替换 `actions/crown-drop.ogg` | `One tiny wooden puppet neck peg pops out of a painted hollow crown, followed by a short descending brass rattle. Playful dry foley, close mic, one release, 0.35 seconds, no music, no voice, no smash.` | 第一拍能听见“脱开”。保留金属尾响，落地与滚动由物理事件单播。 |
| 观众被掉冠吓一跳，可替换 `crowd/gasp.wav` | `Two surprised puppet theatre spectators take one sharp collective breath, one high and one low, outdoors three metres away. Warm, funny and wordless, 0.5 seconds, isolated reaction, dry finish.` | 惊呼起点贴合头脱离的画面。把普通喧闹、尖叫或唱腔的版本淘汰。 |
| 双掉头飞扑后的纯人声欢呼，可替换 `crowd/vocal-cheer.wav` | `A tiny outdoor puppet-show audience gives one delighted, wordless vocal cheer. Layer two or three human voices with a slightly late second voice. Voices only: no applause, no handclaps, no stomps, no music, no percussion. Friendly and intimate, about one second, short decay.` | 只保留人声起伏；听不到拍手、跺脚或其它打击声。当前候选由项目脚本合成“呀/啊”元音层，先独立试听，再替换。 |

## 4. 导出、入库与验收

1. 在网页端下载可获得的最高质量源文件，优先 WAV。把母带、生成日期、作品链接和验证过的节拍保存在 `art-library/audio/` 下单独的制作目录。免费套餐及客户端的下载格式有差异。[Suno WAV 下载说明](https://help.suno.com/en/articles/2479873)
2. 两条音乐轨保持同一起点、采样率和样本数，转为 Ogg Vorbis 后覆盖 `assets/audio/` 中同名文件，保留相应 `.import` 的循环设置。人声转 48 kHz 单声道 PCM WAV，头尾短淡化。替换素材后更新[音源清单](../art-library/audio/README.md)。
3. 在 2v2 中试听飞扑击中后掉冠、四人分屏争持、赛点及平局收尾。动作声应先于观众反应可辨，争持时仍能听清抓扣；谢幕后音乐和滚动声收住。
4. 用于对外商业版本时，记录生成时的账户方案及授权。Suno 说明付费方案生成歌曲的商用权与生成时的订阅相关，免费期作品后来订阅通常不会自动获得追溯许可。对 Sounds 拟音也核对账户当时适用的条款与下载权限。[付费方案权利](https://help.suno.com/en/articles/9601665) · [免费期作品说明](https://help.suno.com/en/articles/2425729) · [服务条款](https://suno.com/terms)

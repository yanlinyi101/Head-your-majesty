# 革命广场声音

Godot 使用 [assets/audio](../../assets/audio/)。动作声、场边人声及配乐共用团队场景中的一套播放器。三色旗、喷水池和木偶对应的听感是露天小广场，观众规模参考小剧场。

## 2026-12-29 打击感与音效

[本机实机录制](../../artifacts/impact-mix/HeadsOffParty-Hits.mp4)依次演示扑空、擦身轻击、蟹钳格挡、正面重击、双掉头和终场。用固定站位发起真实飞扑，声音来自游戏主输出。旧版的 [9 秒干声试听](../../artifacts/external-playtest/sound-cues.mp3)仅供前后比较。

本轮使用 OpenAI Sound 制作纸偶拟音、木瓶倾倒和小剧场欢呼，再剪去前置静音、分层变速、调整起落和峰值。以下 11 份成品均为 48 kHz 单声道 PCM16，合计约 478 KiB。工程运行只需要成品和导入设置。

| 游戏文件 | 声音来源与用途 |
|---|---|
| `actions/puppet-tap.wav`、`puppet-smash.wav` | 木壳、空腔弹响与下表 Kenney 的身体、木质撞击分层。重击另加瓶身敲击、低频回弹和短纸响。 |
| `actions/paper-rush.wav`、`paper-flop.wav` | 将纸片摩擦与原版风声、扑空和落地素材分别混成起势和扑空。 |
| `actions/claw-block.wav`、`head-snap.wav` | 木件扣合与空心短响。格挡另加瓶身、金属短铃，换装与手柄加入共用扣合声。 |
| `actions/pins.wav`、`counter-bell.wav`、`shutter.wav` | 倒瓶取真实感木瓶级联碰撞。交付用柜台敲击叠轮盘铃尾。快门用两次机械扣响叠短促摩擦。 |
| `actions/ultra-release.wav`、`crowd/balcony.wav` | Ultra 释放用反向弹响和项目轮盘铃。双掉头用小群观众短促欢呼，替代旧版合成人声。 |

轻重音色沿用 `KNOCKOFF_IMPACT_THRESHOLD`。本地参与的重击将配乐短暂降至 −25 dB，保持 90 毫秒后恢复。其余席位之间的碰撞降低 5 dB。单次掉冠留出 100 毫秒等待双掉头事件，避免惊呼与欢呼重叠。主总线在串流采集前限制峰值至 −1.5 dBFS。混音在 [MatchAudio](../../scripts/game/match_audio.gd) 和 [默认音频总线](../../default_bus_layout.tres) 中调整。

## 可随项目分发的录音

| 游戏文件 | 作者与原件 | 处理 |
|---|---|---|
| `actions/grip`、`body-hit`、`heavy-hit`、`land`、`miss`、`roll-tock` | Kenney，Impact Sounds，CC0 | 依次取原包的 `impactWood_light_001`、`impactPunch_medium_002`、`impactWood_heavy_002`、`impactSoft_heavy_000`、`footstep_carpet_002`、`impactWood_light_004`。保留 Ogg，通过播放音量与滚动速度区分力度。[原始发布页](https://kenney.nl/assets/impact-sounds) · [包内许可](license-kenney-impact.txt) |
| `actions/crown-drop` | Kenney，Interface Sounds，CC0 | 取 `drop_003.ogg` 作王冠脱离的短下降音。[原始发布页](https://opengameart.org/content/interface-sounds) · [包内许可](license-kenney-interface.txt) |
| `actions/wear`、`actions/curtain` | Kenney Vleugels，Short Jingles，CC0 | 取 `jingles_PIZZA04.ogg`、`jingles_PIZZA07.ogg` 作戴冠及终场的拨弦标点。[原始发布页](https://opengameart.org/content/85-short-music-jingles) · [包内许可](license-kenney-jingles.txt) |
| `crowd/gasp.wav` | IENBA，Small crowd reactions，CC0。乌拉圭国立艺术学院动画及游戏学生录制 | 从作者发布的 HQ MP3 预览截取 10.22–10.94 秒，转单声道、去直流并淡出。[录音与许可](https://freesound.org/people/IENBA/sounds/488472/) |
| `crowd/vocal-cheer.wav` | 项目合成纯人声 | 三个轻微错开的“呀/啊”元音人声层，约 1.05 秒；仅有人声谐波和自然起落，无掌声、跺脚、音乐或打击瞬态。由 `build_playtest_audio.py` 确定性重建。 |
| `square.ogg` | nickmaysoundmusic，Abbey Gardens 庭院喷泉远录，CC0 | 从 HQ MP3 预览取 8–30 秒，转单声道，以 1 秒交叉淡化制成 21 秒循环。保留远处水声与鸟鸣。[录音与许可](https://freesound.org/people/nickmaysoundmusic/sounds/460553/) |

## 项目制作的音频

`actions/wheel-click.wav` 是 35 毫秒的合成木片声，指针经过轮盘外圈的铆钉时触发。`actions/wheel-land.wav` 是落定时播放的双音短铃，两段声音均可用本目录的制作脚本重建。

团队试玩主配乐为 [The Puppet's Late Answer](../../assets/audio/puppets-late-answer.ogg)，来源为用户提供的 Suno MP3。转码时整体降低 2.5 dB，裁去收尾后的低电平余音，保留约 3 分 07 秒循环。生成时的方案和发行授权待确认。赛点继续播放主曲，多人争持时降低配乐音量，为抓取、重击和掉冠声留空间。

旧版 `promenade.ogg` 与配套鼓轨 `match-point.ogg` 保留在原目录，由本项目脚本生成。`actions/swish.wav` 用滤波噪声和短包络合成，表示纸偶扑过空气。制作步骤见 [Suno 制作单](../../docs/试玩音频-Suno制作单.md)。

## 重建旧版素材

下列脚本仅重建原有素材，无法生成本轮新增的 11 个 WAV。原始拟音、剪辑脚本和试听工作文件保留在本机 `artifacts/impact-mix/`，不随游戏分发。

将上述三份 Kenney 原包分别命名为 `hym-kenney-impact.zip`、`hym-kenney-interface.zip`、`hym-kenney-jingles.zip`。将两份 Freesound HQ MP3 命名为 `hym-ienba-488472-hq.mp3` 和 `hym-courtyard-460553.mp3`。生成依赖为 Python、NumPy、miniaudio 及 FFmpeg，也可使用 imageio-ffmpeg。脚本只将表中选用的声音写入游戏目录。[可编辑制作脚本](build_playtest_audio.py)

```powershell
python art-library/audio/build_playtest_audio.py C:/path/to/source-downloads
godot --headless --path . --import
```

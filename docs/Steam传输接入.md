# Steam 好友房与 Windows 分发

2026-12-29 · Windows x64 快速抢头。默认 2v2，房主可选 1v1 至 3v3，最多六人。当前版本 `2026.12.29.1-net3` 已通过本机局域网回环测试，Steam 实际邀请与跨网仍待验收。

## 运行和邀请

1. 房主和受邀者分别用有资格的账号从 Steam 库安装、启动同一版本的 Playtest，并启用 Steam 游戏中界面。直接双击启动的本地包若无 AppID，会保留本地和局域网入口。
2. 房主打开「好友联机」→「Steam 创建私密房间」→「邀请 Steam 好友」。Steam 只允许收到邀请者加入这种大厅。[大厅类型说明](https://partner.steamgames.com/doc/api/ISteamMatchmaking#ELobbyType)
3. 访客在 Steam 接受邀请，进入「好友联机」后点「接受 Steam 房间邀请」。已启动时接收 `join_requested`，冷启动读取 `GetLaunchCommandLine` 或系统参数中的 `+connect_lobby`。完整邀请参数不写入游戏日志。[Steam 邀请流程](https://partner.steamgames.com/doc/features/multiplayer/matchmaking)
4. 房主开始比赛后关闭加入。访客断线由上层游戏切换为 BOT。房主退出时，访客结束会话。即使 Steam 把大厅所有权转给别人，本局也不迁移。

大厅负责邀请和成员身份。游戏消息走 [ISteamNetworkingMessages](https://partner.steamgames.com/doc/api/ISteamNetworkingMessages)，启动时调用 `initRelayNetworkAccess`，不要求玩家填写公网地址。主机只接纳私密大厅成员的消息，访客只接纳原房主。游戏层使用临时编号。握手、动作和结果在同一信道可靠有序发送，连续世界快照允许丢包并由上层序号去重。具体网络路径和中继质量仍需异地实测。

## 依赖与本机验证

- 开发环境为 Godot 4.6.2 官方版，使用 [GodotSteam v4.24-gde](https://codeberg.org/godotsteam/godotsteam/releases/tag/v4.24-gde) 的 Steamworks 1.65 扩展。下载包 `godotsteam-4.24-gdextension-plugin-4.4.zip` 的本机 SHA-256 为 `D4358888959A03F4DF0C71AAFBCDCA8F34B8CB9D4522AA5C8454F0E9E3DEBBF7`。项目仅保留 Windows x64 调试库、发布库、Steam API 库、对应扩展配置和 GodotSteam 许可证。`steam_api64.dll` 通过 Windows 签名验证。
- 全新工程缓存第一次导入时，Godot 4.6.2 在本机发现该扩展后可能于退出时崩溃。可在项目根目录先执行下方命令预置扩展清单。预置后已在独立干净工程验证首次导入、发布导出和启动，发布版识别到了 Steam 单例。

```powershell
if (-not (Test-Path -LiteralPath .godot/extension_list.cfg)) {
    New-Item -ItemType Directory .godot -Force | Out-Null
    'res://addons/godotsteam/godotsteam.gdextension' | Set-Content .godot/extension_list.cfg -Encoding ascii
}
godot --headless --import
godot --headless --script tests/test_steam_transport.gd
```

- 测试脚本实查本机扩展的方法和信号，用模拟回调验证私密建房、邀请、成员先后顺序、外人过滤、掉线、满房及取消加入。本机 Steam 进程运行时，无 AppID 的直接启动已验证 Steam 功能不可用且正常退出。开发机若需调试真实账号，可依照 [Valve 初始化说明](https://partner.steamgames.com/doc/sdk/api#SteamAPI_Init) 在本地工作目录临时放置只含实际 Playtest AppID 的 `steam_appid.txt`。请勿提交或分发该文件。

## 生成 SteamPipe 脚本

先核实 Steamworks 后台的关联 Playtest AppID、Windows DepotID 及上传权限。构建版本取自 `project.godot`。在项目根目录执行下方命令，按提示输入两个编号。

```powershell
.\tools\prepare_steam_playtest.ps1
```

脚本按项目版本检查 `artifacts/steam-playtest-<版本号>/windows` 中的六个非空常规文件，并生成同级 `steampipe` 目录。允许的文件为 `HeadsOffParty.exe`、`HeadsOffParty.pck`、`libgodotsteam.windows.template_release.x86_64.dll`、`steam_api64.dll`、`GodotSteam-LICENSE.md` 和 `EngineNotices.txt`。逐文件映射，不包含通配符、登录信息或 `SetLive`。隔离样包已验证两份脚本的开关与清单，并验证拒绝多余 AppID 文件、缺失告知文件及零编号。

1. 在授权的 SteamCMD 会话中用 `run_app_build` 加上 `app_build_<PlaytestAppID>_preview.vdf` 的完整路径，核对输出清单。预览只生成日志与清单。
2. 核实目标与清单后，对 `app_build_<PlaytestAppID>_upload.vdf` 执行同一命令才会上传。上传后仍需在 Steamworks 后台配置 Windows 启动项、核对构建和分支、设置可玩状态，并依后台要求完成审核。[SteamPipe 上传说明](https://partner.steamgames.com/doc/sdk/uploading)
3. 在 [Steam Playtest](https://partner.steamgames.com/doc/features/playtest) 把商店报名设为 Hidden，关闭可转授测试资格的 Friend Invites，向名单内每人单独发放一枚 Playtest 的 Standard Release Key，测试时设为 Playable。游戏内的房间邀请只负责进房。账号、名单和密钥留在仓库之外。
4. 测试结束后将 Playtest 设为 Not Playable，并用普通测试账号验证暂停访问。暂停不会撤销已激活的资格，恢复可玩后原有参与者可以再次进入。

本记录未验证真实 Steamworks 后台、SteamCMD 上传、受邀账号安装、Steam 邀请送达及异地网络。请按[开发任务 N08、N09](Steam定向原生联机试玩开发任务.md)记录实际构建号、两机两局、四机和第五人轮换结果。

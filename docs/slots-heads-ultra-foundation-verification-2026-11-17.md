# 五槽、猫头流转与 Ultra 基础验收

日期：2026-11-17。GPT-6 Luna 实施，主代理及独立审查代理复验。引擎 Godot 4.6.2；图形验证使用 Compatibility 渲染器、1280×720、RTX 5070 Ti。

## 已交付的范围

| 范围 | 当前结果 | 尚未交付 |
|---|---|---|
| R04 五槽基础 | 头、左右前肢、左右后肢独立身份；拒绝非法动物/槽位及空四肢；只有头允许为空；重生保留装配身份 | 自由装配界面、鹰外观、能力读取与真实混搭展示 |
| R05 猫头生命周期 | 玩家和 BOT 戴冠掉出实体猫头；失冠后保持无头；单手实际物理举起猫头可重新戴回；替换会掉出原头；动物头不触发合法性计分 | 鹰头资源与对应生命周期 |
| R10 场景几何 | 独立 `AbilityTestArena.tscn` 包含矮墙、柱、墙跳面、高台、坡道、落地区及命名测试点；碰撞射线和图形检查通过 | 可操作角色接入、技能提示、音效、实际技能和上坡体验验收 |
| R13/R14 状态基础 | 独立 `UltraState` 已验证等权抽取、只存一招、换装保留、戴冠冻结/锁定/结束当前效果、计时和鹰抓空消耗 | 尚未挂到角色；主动位移/符文输入、按键、HUD、飞行/加速/二段跳、真正转移头、统一计分均未接入 |

Ultra 状态的能量方法只接收上层已经核实的数值，因此这里的单元测试不能证明“击飞/重生不充能”已经在对局中实现。满手会先拒绝发起接头并提示腾手，不自动丢物；实际发起后抓空也消耗机会。

当前可玩主场景仍是 1 玩家 + 1 BOT。2v2 与本地手柄路径已经确认，但尚未实现。三选一成长、多回合和决赛仍暂缓。

## 回归中发现并关闭的问题

- 猫头网格原点偏离实际头部：刚体以网格包围盒中心定位，视觉和简化凸包保持同一偏移，避免看得到却抓不到。
- BOT 直接佩戴绕过主场景方法：动物头掉落统一接到国王头的佩戴信号，玩家/BOT 共用生命周期；加入真实 BOT 寻头路径验证。
- 双手拿不同动物头时左手遮蔽右手：逐手判断头顶距离，每帧只装备一个合格候选，保留另一只手的关节。
- 新掉落猫头与身体重叠：首轮整套回归复现移动不足 0.3 米及上身被挤压 0.377 米。现采用角色局部右侧 1.4 米的灰盒掉落偏移，保留正常碰撞；0°/90°、举手姿态下初始空间查询无重叠，原自动戴冠和上身跟随测试恢复，未放宽阈值。后续新场地仍需验证狭窄位置的掉落间隙。
- 猫头越界复位：回到对应角色的安全出生区域，释放所有持有该物件的关节，不改变动物身份，不清除其他游离头。
- Ultra 默认固定种子：默认随机初始化，测试可显式注入种子；避免不同角色重复同一随机序列。

## 独立运行结果

主代理在最终代码上重新运行 **18 个无窗口入口 + 1 个图形快速重置入口 + 1 个场景几何/图形入口，共 20 个入口全部通过**。没有把入口数写成测试用例数。

无窗口入口：`test_runner`、`test_hud`、`test_physical_rig`、`test_leg_gait`、`test_hands`、`test_auto_wear`、`test_single_hand_wear`、`test_mouse_lift`、`test_dive_recovery`、`test_dive_integration`、`test_main_scene`、`test_soft_torso`、`test_soft_torso_integration`、`test_cat_visual`、`test_slots_heads`、`test_ultra_state`、`test_dual_animal_heads`、`test_animal_head_spawn_clearance`。每项均明确输出 PASS/PASSED 且退出 0。

图形入口 `test_quick_reset` 验证真实按钮/F5 输入。独立场景的碰撞高度为地面 0、矮墙 0.9、柱 3.4、墙 3.2、高台 2.75 米；坡道接缝两侧射线高度 2.79/2.74 米。该检查仅证明几何碰撞连续性，不等于人物实际上坡测试。

```powershell
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_slots_heads.gd
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_dual_animal_heads.gd
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_animal_head_spawn_clearance.gd
godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_ultra_state.gd
godot --path . --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 60 --quit-after 4000 -s res://tests/test_quick_reset.gd
godot --path . --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 60 --quit-after 4000 --script res://artifacts/ability-arena/capture_arena.gd
```

证据：[最终原始输出](../artifacts/execution-regression-final-2026-11-17.txt)、[首轮失败输出](../artifacts/execution-regression-first-2026-11-17.txt)、[实际掉头截图](../artifacts/animal-head-drop.png)、[测试场截图](../artifacts/ability-arena/overview.png)。独立审查关闭了双手候选和生成碰撞问题，未发现本次猫头路径的其他阻断项。

## 剩余依赖

团队接触合法性、技能按键/友军飞扑、鹰资产加工路线仍在等待用户答复，详见[持续开发记录](execution-2026-11-17.md)。猫咪精确加工源尚未找到，见[来源核对](cat-asset-provenance-2026-11-17.md)。三局真人试玩和本地手柄多人验收需要实际参与，不以本轮自动化替代。

# Phase 1 Playtest Checklist

## 2026-11-17 团队与猫鹰人工试玩

本节是当前版本人工验收清单，未勾选代表尚无真人结果；脚本回归与截图不能替代。默认团队入口为 `TeamMain`，旧 `Main` 仍是 1v1 回归夹具。下方英文历史清单中“手持不计分”只适用于旧夹具。

- [ ] 在 2v2（先 1 玩家 + 3 BOT）中完成三局，每局记录胜负、反转次数及最难理解的一次交互。
- [ ] 两队“合法性”、队伍颜色、戴头者和结算一致；友军身体可接触，C 普通飞扑不主动打倒/打落队友头。
- [ ] 单人手或普通鹰爪稳定抓持超过 0.25 秒后半速计分；同人手脚不叠加；任何多人争持暂停，Ultra 生效期间不计分。
- [ ] F6 可分别切换五槽及全猫/全鹰，左右独立；戴冠时不能编辑头槽；装配过程中 F5/F7 都能正常退出暂停并重建/切换。
- [ ] 猫/鹰头戴冠后掉到身侧，失冠后保持无头，抓起举回可重新佩戴；已戴国王头时也能用抓起的新动物头替换，旧国王头掉落且佩戴计分停止，空手 R 不脱头。
- [ ] 单猫前爪可钩矮墙/柱并借点转向，松开后立即放手，原位置再次抓取也能成立；猫后腿蹬墙能看清离墙方向。
- [ ] 高处失衡时猫头逐渐翻正；低处飞扑仍能落地摔倒；单鹰翼短暂减速、双翼持续下降，单翼不会把另一只猫臂也当翼展开。
- [ ] C 在地面普通飞扑；起跳后猫头/无头普通空中飞扑，鹰头自动向下俯冲。有鹰后爪时俯冲接地站稳，双猫后腿时摔倒；F 鹰爪从上方抓游离头到落地释放，对敌方戴头者只打落。
- [ ] 普通空中飞扑不会再次向上弹起；同一次离地连按 C 不重复飞扑，落地后恢复；Ctrl/Shift/E 不再触发动作。
- [ ] 对战平台和练习场明显扩大，新增地面可走、坡道能上能下，原训练结构仍可操作，F5/F7 后位置正确。
- [ ] 移动与符文充能，Q 释放已抽中的 Ultra；鹰 Ultra 的 F 可直接接头到空手，抓空消耗，手满或钩挂占手时提示腾手。
- [ ] F7 练习场能实际走到矮墙、柱、蹬跳墙、高台/坡道和落地区，操作说明清楚；记录过难或看不清的测试点。
- [ ] 本地手柄加入后，每人的移动、视角和左右抓取只影响本人；拔出、暂停、失焦、结算、F5/F7 后没有残留输入或关节。
- [ ] 记录多人分屏、物理软躯干、抬臂外观、抓持响应和镜头是否舒适；实体手柄与真人对抗需单独填写结果。

Run three full 3-minute matches. Record answers immediately after each match.

## Match Setup

- Build: local Godot editor or headless-export run
- Input: keyboard and mouse
- Mode: 1 player vs 1 BOT
- Arena: small multi-level graybox
- Head: king head only

## Physical Hands Slice (2026-09-17)

These are manual feel checks, separate from the automated physics regression. Leave unchecked until a person plays the scene.

- [ ] Left/right mouse buttons clearly control the corresponding colored hands; holding reaches/grabs and releasing lets go.
- [ ] A nearby cube can be picked up, carried while walking, raised with R, and dropped.
- [ ] Both hands can hold one object; releasing either hand preserves the other grip.
- [ ] The loose king head can be grabbed and raised over the torso with R to wear it automatically.
- [ ] Without pressing R, hold both mouse buttons on the head and look upward to raise it and wear it; repeat with either hand alone.
- [ ] Looking up and down is comfortable, and maximum upward look does not put the camera beneath the platform.
- [ ] Legs alternate forward and backward while walking, including after turning; standing still and jumping in place do not drive a walking stride. Record whether the corrected gait feels natural.
- [ ] Carrying the head in a hand gives no points; wearing it starts scoring.
- [ ] WASD, mouse view, Space jump and Shift lunge remain usable while carrying an object.
- [ ] Esc and switching away release both hands; clicking back only captures the mouse, and the next press can grab.
- [ ] Walking off the arena restores the character without detached limbs or a tether to an old object.
- [ ] At match end, hands release and gameplay inputs stop.
- [ ] Record whether weight, arm response and movement feel closer to the intended loose physical party-game style; identify the most awkward motion.

## Match UI and Dive Slice (2026-09-20)

These checks require playing the updated scene. Automated coverage and captured frames are recorded separately.

- [ ] At 1280x720 and 1920x1080, both legitimacy totals, timer and wearer status are readable without covering the action.
- [ ] The Chinese term “合法性” consistently identifies the points earned by wearing the head; holding the head gives no points.
- [ ] Shift has a readable forward takeoff, dive, landing/fall and gradual get-up sequence.
- [ ] Impacts visibly push and topple the target; a single dive does not repeatedly hit the same target.
- [ ] Falling releases held objects; holding a mouse button through recovery does not immediately re-grab them.
- [ ] A fallen wearer drops the head and stops earning legitimacy; recovery restores normal walking and grabbing.
- [ ] Camera orientation remains readable during falling and recovery; mouse look and view-driven arm raising still work.
- [ ] Out-of-bounds recovery and match end do not leave the character diving, stuck, or tethered to objects.

## Per-Match Checks

- [ ] Keep moving after starting: the upper body first leans back, overshoots forward and settles; stopping adds a smaller sway.
- [ ] Small upper-body contacts wobble without an unwanted fall; shoulders and worn head stay attached while the camera remains readable.
- [ ] Press F5 during play to restart with zero legitimacy, a fresh 3-minute timer, and working movement/grabs.
- [ ] Press Esc and click the quick reset button; repeat from the result screen to confirm it remains reachable.
- [ ] The king head is visible dropping from above the center within the first 5 seconds.
- [ ] The player understands within 30 seconds that wearing the king head scores points.
- [ ] The BOT moves toward the loose king head.
- [ ] The BOT chases the player when the player wears the head.
- [ ] A strong collision can knock the king head off the carrier.
- [ ] A fall or tumble can occasionally knock the king head off without feeling random.
- [ ] The head rolls down at least one ramp or step path and remains reachable.
- [ ] The loop of wear, score, knockoff, roll, chase, and re-wear completes at least 3 times.
- [ ] The match logs at least 2 reversal events.
- [ ] The final result shows a winner or tie after 3 minutes.

## Notes

Record one sentence for each issue:

- What was confusing?
- What caused the funniest reversal?
- What made the head hard to see or chase?
- Did the carrier feel too safe, too weak, or about right?
- Did the BOT feel present without feeling unfair?

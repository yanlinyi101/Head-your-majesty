# Soft Torso Implementation Plan

> **For agentic workers:** Use subagent-driven-development for implementation and independent review. User has authorized continuous execution and acceptance testing.

**Goal:** Lower-body-led movement with a collidable upper body that lags, overshoots during walking and settles.

**Architecture:** Keep CharacterBody3D locomotion as the stable lower-body controller. Add a rigid upper body supported at the waist, attach shoulder joints to it, and use damped restoring torque with bounded inclination. Integrate acceleration/contact response, head attachment and action-state lifecycle.

**Tech Stack:** Godot 4.6.2, GDScript, existing PinJoint3D physical limbs.

## 1. Implementation and behavior tests

- [x] Add `tests/test_soft_torso.gd`; demonstrate missing upper-body structure / missing lag response before implementation.
- [x] Implement upper-body support in `scripts/characters/physical_rig.gd` or a focused companion script; preserve leg anchors, expose upper-body/head transform for consumers.
- [x] Adjust `scenes/Character.tscn`, `scripts/characters/character_actor.gd`, `scripts/game/head_system.gd`, `scripts/game/main_game.gd` only as needed for collision, mesh, attachment and lifecycle integration.
- [x] Test actual signed upper-body tilt during continuous movement (negative/positive excursion and settling), stop, small collision, strong hit, finite positions, joint separation, reset and match freeze.
- [x] Run `godot --headless --path . --fixed-fps 60 --quit-after 18000 -s res://tests/test_soft_torso.gd` and require explicit PASS / exit 0.

## 2. Compatibility and visual verification

- [x] Run existing rig, gait, hands, automatic wear, single-hand wear, mouse-lift, dive recovery/integration, main-scene, HUD and rule tests. Adapt structural assumptions for the extra body only; retain behavior tolerances unless justified by measured evidence.
- [x] Add `tests/capture_soft_torso.gd`, graphically capture walking phases and inspect the actual mesh/shoulder motion.
- [x] Run graphical `test_quick_reset.gd` to verify the new body also resets.

## 3. Independent acceptance and reporting

- [x] Independent review checks requirements then physics/lifecycle code quality; fix findings before completion.
- [x] Main agent independently reruns affected tests and records measurements/logs.
- [x] Update `docs/project-progress-board.md`, README and a dated verification record. Distinguish automated success from pending human feel assessment. Do not commit unrelated preexisting changes.

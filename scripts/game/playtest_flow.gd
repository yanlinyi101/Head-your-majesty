extends RefCounted

const ACTIVE := &"public_playtest"
const MENU := "res://scenes/PlaytestMenu.tscn"
const PRACTICE := "res://scenes/AbilityPlaytest.tscn"
const STAGES := ["photo", "delivery", "bowling", "crown"]
const TITLES := ["皇家合照", "断头快递", "皇家保龄球", "抢头决赛"]
const HANDOFF := &"royal_stage_handoff"
const DEFAULT_TEAM_SIZE := 2
const MAX_TEAM_SIZE := 3
const SCENES := {
	"photo": "res://scenes/RoyalPhoto.tscn",
	"delivery": "res://scenes/HeadDelivery.tscn",
	"bowling": "res://scenes/RoyalBowling.tscn",
	"crown": "res://scenes/TeamMain.tscn",
}

static func build_id() -> String:
	return str(ProjectSettings.get_setting("application/config/version")) + "-net3"

static func next_stage(current: String) -> String:
	return STAGES[(STAGES.find(current) + 1) % STAGES.size()]

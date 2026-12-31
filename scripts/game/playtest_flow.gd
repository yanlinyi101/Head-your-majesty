extends RefCounted

const ACTIVE := &"public_playtest"
const MENU := "res://scenes/PlaytestMenu.tscn"
const PRACTICE := "res://scenes/AbilityPlaytest.tscn"
const STAGES := ["photo", "delivery", "bowling", "crown"]
const TITLES := ["皇家合照", "断头快递", "皇家保龄球", "抢头决赛"]
const HANDOFF := &"royal_stage_handoff"
const DEFAULT_TEAM_SIZE := 2
const MAX_TEAM_SIZE := 3
const ID_LIMIT := 10
static var _id_edges := RegEx.create_from_string("^[\\s\\p{Z}]+|[\\s\\p{Z}]+$")
static var _id_invalid := RegEx.create_from_string("[\\p{C}\\p{Zl}\\p{Zp}]")
static var _id_visible := RegEx.create_from_string("[\\p{L}\\p{N}\\p{P}\\p{S}]")
const SCENES := {
	"photo": "res://scenes/RoyalPhoto.tscn",
	"delivery": "res://scenes/HeadDelivery.tscn",
	"bowling": "res://scenes/RoyalBowling.tscn",
	"crown": "res://scenes/TeamMain.tscn",
}

static func build_id() -> String:
	return str(ProjectSettings.get_setting("application/config/version")) + "-net4"

static func clean_id(value: String) -> String:
	var trimmed := _id_edges.sub(value, "", true)
	if trimmed.length() > ID_LIMIT or _id_invalid.search(trimmed) or not _id_visible.search(trimmed):
		return ""
	return trimmed

static func next_stage(current: String) -> String:
	return STAGES[(STAGES.find(current) + 1) % STAGES.size()]

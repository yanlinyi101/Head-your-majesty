extends RefCounted

# Client requests have a fixed schema. A peer never supplies an actor, position or score.
enum Request { HELLO, LOADED, INPUT, PICK, PING, LEAVE, CONFIRM_ID, CLEAR_STREAM_ID }
const Flow := preload("res://scripts/game/playtest_flow.gd")
const Replica := preload("res://scripts/network/world_replica.gd")
const MAX_STATE := 131072

static func request(kind: int, round_id: int, sequence: int, values: Array = []) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(9)
	data[0] = kind
	data.encode_u32(1, round_id)
	data.encode_u32(5, sequence)
	match kind:
		Request.HELLO, Request.CONFIRM_ID:
			data.append_array(values[0].to_utf8_buffer())
		Request.INPUT:
			data.resize(27)
			data.encode_float(9, values[0].x)
			data.encode_float(13, values[0].y)
			data.encode_float(17, values[1].x)
			data.encode_float(21, values[1].y)
			data[25] = values[2]
			data[26] = values[3]
		Request.PICK:
			data.resize(14)
			data.encode_u32(9, values[0])
			data[13] = values[1]
	return data

static func input(data: PackedByteArray) -> Array:
	return [Vector2(data.decode_float(9), data.decode_float(13)),
		Vector2(data.decode_float(17), data.decode_float(21)), data[25], data[26]]

static func message(fields: Array) -> PackedByteArray:
	var raw := var_to_bytes(fields)
	var packet := PackedByteArray()
	packet.resize(4)
	if raw.size() >= 512:
		packet.encode_u32(0, raw.size())
		raw = raw.compress(FileAccess.COMPRESSION_ZSTD)
	packet.append_array(raw)
	return packet

static func read_message(data: PackedByteArray) -> Array:
	if data.size() <= 4 or data.size() > MAX_STATE:
		return []
	var length := data.decode_u32(0)
	if length > MAX_STATE:
		return []
	var raw := data.slice(4)
	if length > 0:
		raw = raw.decompress(length, FileAccess.COMPRESSION_ZSTD)
		if raw.size() != length:
			return []
	# Object decoding must remain disabled for network data.
	var fields: Variant = bytes_to_var(raw)
	if not fields is Array or fields.size() != 4 or not fields[0] is String or not fields[1] is int or not fields[2] is int or not fields[3] is Array:
		return []
	return fields

static func valid_payload(kind: String, payload: Array, seat: int, stream_guest := 0, team_size := Flow.DEFAULT_TEAM_SIZE) -> bool:
	match kind:
		"welcome":
			if payload.size() != 4 or not payload[0] is int or not payload[1] is String:
				return false
			var allowed: bool = payload[0] == stream_guest - 1 if stream_guest else payload[0] > 0
			return allowed and _valid_seats(payload[2], payload[0], stream_guest > 0, payload[3])
		"seats":
			return payload.size() == 2 and _valid_seats(payload[0], seat, stream_guest > 0, payload[1])
		"ids":
			if payload.size() != 1 or not payload[0] is Dictionary or payload[0].size() > team_size * 2:
				return false
			for slot in payload[0]:
				if not slot is int or slot < 0 or slot >= team_size * 2:
					return false
				var value: Variant = payload[0][slot]
				if not value is String or value == "" or Flow.clean_id(value) != value:
					return false
			return true
		"closed", "load", "play", "room":
			return payload.is_empty()
		"reject":
			return payload.size() == 1 and payload[0] is String
		"pong":
			return payload.size() == 1 and payload[0] is int
		"spin":
			return payload.size() == 3 and payload[0] is Dictionary and payload[1] in CharacterLoadout.SPECIES and payload[2] is float
		"cards":
			if payload.size() != 3 or not payload[0] is int or not payload[1] is Array or not payload[2] is int or payload[1].size() != (3 if payload[2] > 0 else 0):
				return false
			for card in payload[1]:
				if not card is Dictionary or card.get("species") not in CharacterLoadout.SPECIES or card.get("limbs") not in ["fore", "hind"]:
					return false
			return true
		"state", "crown":
			return payload.size() == 2 and payload[0] is int and _valid_state(payload[1], team_size)
		"result":
			if payload.size() != 2 or not _valid_state(payload[0], team_size) or not payload[1] is Dictionary:
				return false
			var result: Dictionary = payload[1]
			if not result.has_all(["finish_reason", "winners", "team_scores", "is_tie", "contributions", "favorite_heads", "hits", "blocks"]):
				return false
			if not result.contributions is Dictionary or not result.favorite_heads is Dictionary or result.contributions.size() != team_size * 2:
				return false
			for id in result.contributions:
				var head: Variant = result.favorite_heads.get(id)
				if head != "" and head not in CharacterLoadout.SPECIES:
					return false
			return true
	return false

static func _valid_seats(values: Variant, seat: int, streaming: bool, team_size: Variant) -> bool:
	if not team_size is int or team_size < 1 or team_size > Flow.MAX_TEAM_SIZE:
		return false
	if not values is Array or values.size() > team_size * 2 or (not streaming and not values.has(0)) or not values.has(seat):
		return false
	for value in values:
		if not value is int or value < 0 or value >= team_size * 2 or values.count(value) != 1:
			return false
	return true

static func _valid_state(s: Variant, team_size: int) -> bool:
	var actor_count := team_size * 2
	if not s is Array or s.size() != 12 or not s[6] is Array or s[6].size() != actor_count or not s[7] is Dictionary or s[7].size() > 8:
		return false
	var bodies: int = 3 + actor_count * (2 + PhysicalRig.LIMB_NAMES.size()) + s[7].size()
	if not s[10] is PackedByteArray or s[10].size() != bodies * Replica.POSE_BYTES or not s[11] is Array:
		return false
	for event in s[11]:
		if not event is Array or event.size() != 5 or not event[0] is int or not event[1] is String:
			return false
		if not event[2] is int or event[2] < 0 or event[2] >= actor_count:
			return false
		if event[1] == "tongue":
			if not event[3] is Vector3 or not event[4] is Vector3:
				return false
		elif event[1] in Replica.LUNGE_EFFECTS or event[1] in ["skill", "block", "double_drop"]:
			if not event[3] is int or event[3] < 0 or event[3] >= actor_count or not event[4] is float:
				return false
		else:
			return false
	for species in s[7].values():
		if species not in CharacterLoadout.SPECIES:
			return false
	for actor in s[6]:
		if not actor is Dictionary or not actor.has_all(["slots", "bot", "action", "velocity", "lunge", "rig", "grips", "ultra", "eagle", "lift", "stun", "tongue"]):
			return false
		if not actor.slots is PackedByteArray or actor.slots.size() != CharacterLoadout.SLOTS.size() or actor.action not in [0, 1, 2, 3]:
			return false
		for part in actor.slots:
			if part > CharacterLoadout.SPECIES.size():
				return false
		for key in ["lunge", "rig", "ultra", "eagle", "grips"]:
			if not actor[key] is Array or actor[key].size() != (2 if key == "grips" else 4):
				return false
		for grip in actor.grips:
			if grip is int and (grip < -1 or grip >= bodies):
				return false
			if grip is NodePath and (grip.is_absolute() or str(grip).contains("..")):
				return false
	return s[0] is float and s[1] is Dictionary and s[2] is Dictionary and s[2].has_all(["teal", "coral"]) and s[3] in [0, 1, 2] and s[4] is String and s[5] is float and s[8] is PackedVector3Array and s[9] is Dictionary

extends RefCounted
## Loads the JSON files in res://data once and answers lookups by id.

const DATA_DIR := "res://data/"
## The last act in the prototype. Beating its boss wins the run.
const FINAL_ACT := 2
## Cards every run starts with; rewards and shops don't offer them.
const STARTER_BASICS := ["strike", "guard", "mend", "tag_out", "rally"]

var champions: Dictionary = {}   ## id -> dict
var leaders: Array = []
var starters: Array = []
var recruits_by_act: Dictionary = {}  ## act (int) -> Array of champion ids
var enemies: Dictionary = {}     ## id -> dict
var encounters_by_act: Dictionary = {}  ## act (int) -> pool name -> Array of Array of enemy ids
var pool_hp_by_act: Dictionary = {}     ## act (int) -> pool name -> float
var cards: Dictionary = {}       ## id -> dict
var starter_deck: Array = []
var arenas: Dictionary = {}      ## id -> dict
var events: Dictionary = {}      ## id -> dict


static func load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Could not read %s" % path)
		return {}
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("%s is not a JSON object" % path)
	return {}


func load_all(dir: String = DATA_DIR) -> void:
	var c := load_json(dir + "champions.json")
	for entry in c.get("champions", []):
		champions[entry["id"]] = entry
	leaders = c.get("leaders", [])
	starters = c.get("starters", [])
	var recruits: Dictionary = c.get("recruits", {})
	for act_key in recruits:
		recruits_by_act[int(act_key)] = recruits[act_key]

	var e := load_json(dir + "enemies.json")
	for entry in e.get("enemies", []):
		enemies[entry["id"]] = entry
	var acts: Dictionary = e.get("acts", {})
	for act_key in acts:
		encounters_by_act[int(act_key)] = acts[act_key].get("encounters", {})
		pool_hp_by_act[int(act_key)] = acts[act_key].get("pool_hp_multiplier", {})

	var a := load_json(dir + "actions.json")
	for entry in a.get("cards", []):
		cards[entry["id"]] = entry
	starter_deck = a.get("starter_deck", [])

	var r := load_json(dir + "arenas.json")
	for entry in r.get("arenas", []):
		arenas[entry["id"]] = entry

	var v := load_json(dir + "events.json")
	for entry in v.get("events", []):
		events[entry["id"]] = entry


func card(card_id: String) -> Dictionary:
	return cards.get(card_id, {})


func card_ids_by_rarity(rarity: int, exclude_starter_basics: bool = true) -> Array:
	var out: Array = []
	for card_id in cards:
		var d: Dictionary = cards[card_id]
		if int(d.get("rarity", 0)) != rarity:
			continue
		if exclude_starter_basics and card_id in STARTER_BASICS:
			continue
		out.append(card_id)
	return out


func encounters(act: int) -> Dictionary:
	return encounters_by_act.get(act, {})


func pool_hp_multiplier(act: int, pool: String) -> float:
	return float(pool_hp_by_act.get(act, {}).get(pool, 1.0))


func recruits(act: int) -> Array:
	return recruits_by_act.get(act, [])


func _in_act(entry: Dictionary, act: int) -> bool:
	var acts: Array = entry.get("acts", [])
	for a in acts:
		if int(a) == act:
			return true
	return false


func normal_arena_ids(act: int = 1) -> Array:
	var out: Array = []
	for arena_id in arenas:
		var d: Dictionary = arenas[arena_id]
		if not d.get("boss_only", false) and _in_act(d, act):
			out.append(arena_id)
	return out


func boss_arena_ids(act: int = 1) -> Array:
	var out: Array = []
	for arena_id in arenas:
		var d: Dictionary = arenas[arena_id]
		if d.get("boss_only", false) and _in_act(d, act):
			out.append(arena_id)
	return out


func event_ids(act: int) -> Array:
	var out: Array = []
	for event_id in events:
		if _in_act(events[event_id], act):
			out.append(event_id)
	return out

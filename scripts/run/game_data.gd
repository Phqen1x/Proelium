extends RefCounted
## Loads the JSON files in res://data once and answers lookups by id.

const DATA_DIR := "res://data/"

var champions: Dictionary = {}   ## id -> dict
var leaders: Array = []
var starters: Array = []
var recruits: Array = []
var enemies: Dictionary = {}     ## id -> dict
var encounters: Dictionary = {}  ## pool name -> Array of Array of enemy ids
var pool_hp_multiplier: Dictionary = {}  ## pool name -> float
var cards: Dictionary = {}       ## id -> dict
var starter_deck: Array = []
var arenas: Dictionary = {}      ## id -> dict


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
	recruits = c.get("recruits", [])

	var e := load_json(dir + "enemies.json")
	for entry in e.get("enemies", []):
		enemies[entry["id"]] = entry
	encounters = e.get("encounters", {})
	pool_hp_multiplier = e.get("pool_hp_multiplier", {})

	var a := load_json(dir + "actions.json")
	for entry in a.get("cards", []):
		cards[entry["id"]] = entry
	starter_deck = a.get("starter_deck", [])

	var r := load_json(dir + "arenas.json")
	for entry in r.get("arenas", []):
		arenas[entry["id"]] = entry


func card(card_id: String) -> Dictionary:
	return cards.get(card_id, {})


func card_ids_by_rarity(rarity: int, exclude_starter_basics: bool = true) -> Array:
	var out: Array = []
	for card_id in cards:
		var d: Dictionary = cards[card_id]
		if int(d.get("rarity", 0)) != rarity:
			continue
		if exclude_starter_basics and card_id in ["strike", "guard", "mend", "tag_out", "rally"]:
			continue
		out.append(card_id)
	return out


func normal_arena_ids() -> Array:
	var out: Array = []
	for arena_id in arenas:
		if not arenas[arena_id].get("boss_only", false):
			out.append(arena_id)
	return out


func boss_arena_ids() -> Array:
	var out: Array = []
	for arena_id in arenas:
		if arenas[arena_id].get("boss_only", false):
			out.append(arena_id)
	return out

extends RefCounted
## Everything about one run: the party, the deck, the act map and where you are
## on it. Builds each fight from the node you step on.
##
## This prototype covers Act 1 only. Beating its boss wins the run.

const Rules = preload("res://scripts/combat/rules.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const Battle = preload("res://scripts/combat/battle.gd")
const ActMap = preload("res://scripts/run/act_map.gd")

const PARTY_SIZE := 3
const REST_HEAL_SHARE := 0.3
## A champion knocked out in a fight you win gets back up with this share of HP.
const REVIVE_SHARE := 0.1
## Chance of each card rarity in rewards: [Common, Uncommon, Rare]
const REWARD_RARITY_WEIGHTS := {
	"fight": [60, 32, 8],
	"elite": [25, 50, 25],
	"boss": [0, 40, 60],
}

var data = null  ## GameData
var rng := RandomNumberGenerator.new()
var seed_value: int = 0
var party: Array = []
var deck_ids: Array = []
var act_map = null
var act := 1
var current_node_id := -1
var visited: Array = []
var fights_won := 0
var battle = null
var won := false
var lost := false


func start(p_data, leader_id: String, p_seed: int) -> void:
	data = p_data
	seed_value = p_seed
	rng.seed = p_seed
	act_map = ActMap.new()
	act_map.generate(rng)
	party = [make_champion(leader_id)]
	var starter_pool: Array = data.starters.duplicate()
	_shuffle(starter_pool)
	for i in mini(PARTY_SIZE - 1, starter_pool.size()):
		party.append(make_champion(starter_pool[i]))
	deck_ids = data.starter_deck.duplicate()


func make_champion(champion_id: String):
	return Combatant.from_dict(data.champions[champion_id])


func reachable_node_ids() -> Array:
	if current_node_id < 0:
		return act_map.start_node_ids()
	return act_map.node_at(current_node_id)["next"]


func current_kind() -> String:
	if current_node_id < 0:
		return ""
	return act_map.node_at(current_node_id)["kind"]


## Moves onto a node. Fight nodes return a ready Battle; others return null.
func enter_node(node_id: int):
	if not (node_id in reachable_node_ids()):
		push_warning("Node %d is not reachable from here." % node_id)
		return null
	current_node_id = node_id
	visited.append(node_id)
	var kind := current_kind()
	if kind in ["fight", "elite", "boss"]:
		battle = _make_battle(kind)
		return battle
	battle = null
	return null


func _make_battle(kind: String):
	var pool_name := kind
	if kind == "fight" and act_map.node_at(current_node_id)["row"] <= 1:
		pool_name = "fight_easy"
	var groups: Array = data.encounters.get(pool_name, [])
	var group: Array = groups[rng.randi_range(0, groups.size() - 1)]
	var foes: Array = []
	for enemy_id in group:
		var foe = Combatant.from_dict(data.enemies[enemy_id])
		if kind == "boss":
			foe.make_boss()
		foe.hp_multiplier *= float(data.pool_hp_multiplier.get(pool_name, 1.0))
		foe.hp = foe.max_hp()
		foes.append(foe)
	var arena := {}
	if kind == "boss":
		var ids: Array = data.boss_arena_ids()
		if not ids.is_empty():
			arena = data.arenas[ids[rng.randi_range(0, ids.size() - 1)]]
	elif kind == "elite":
		var ids: Array = data.normal_arena_ids()
		if not ids.is_empty():
			arena = data.arenas[ids[rng.randi_range(0, ids.size() - 1)]]
	var b = Battle.new()
	var fight_rng := RandomNumberGenerator.new()
	fight_rng.seed = rng.randi()
	b.setup(party, foes, deck_ids, data.cards, arena, fight_rng)
	return b


## Call once the current battle is over. Returns true if the run goes on.
func finish_battle() -> bool:
	if battle == null:
		return true
	if battle.state == Battle.State.LOST:
		lost = true
		return false
	fights_won += 1
	for c in party:
		c.reset_fight_state()
		if not c.is_alive():
			c.hp = maxi(1, int(c.max_hp() * REVIVE_SHARE))
	if current_kind() == "boss":
		won = true
		return false
	return true


func card_reward_choices(kind: String, count: int = 3) -> Array:
	var weights: Array = REWARD_RARITY_WEIGHTS.get(kind, REWARD_RARITY_WEIGHTS["fight"])
	var picks: Array = []
	var guard := 0
	while picks.size() < count and guard < 100:
		guard += 1
		var rarity := _weighted_index(weights)
		var options: Array = data.card_ids_by_rarity(rarity)
		if options.is_empty():
			continue
		var card_id = options[rng.randi_range(0, options.size() - 1)]
		if not (card_id in picks):
			picks.append(card_id)
	return picks


func add_card(card_id: String) -> void:
	deck_ids.append(card_id)


func remove_card(card_id: String) -> void:
	deck_ids.erase(card_id)


func rest_heal() -> void:
	for c in party:
		c.heal(maxi(1, int(c.max_hp() * REST_HEAL_SHARE)))


func prestige_options() -> Array:
	var out: Array = []
	for i in party.size():
		if party[i].can_prestige():
			out.append(i)
	return out


func prestige(party_pos: int) -> void:
	party[party_pos].add_prestige()


func recruit_choices(count: int = 2) -> Array:
	var in_party: Array = []
	for c in party:
		in_party.append(c.id)
	var pool: Array = []
	for champion_id in data.recruits:
		if not (champion_id in in_party):
			pool.append(champion_id)
	_shuffle(pool)
	return pool.slice(0, mini(count, pool.size()))


## Replaces the champion at `party_pos` with a new recruit at full HP.
func recruit(champion_id: String, party_pos: int) -> void:
	party[party_pos] = make_champion(champion_id)


func _weighted_index(weights: Array) -> int:
	var total := 0
	for w in weights:
		total += int(w)
	var roll := rng.randi_range(1, maxi(1, total))
	for i in weights.size():
		roll -= int(weights[i])
		if roll <= 0:
			return i
	return 0


func _shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp

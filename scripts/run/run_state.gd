extends RefCounted
## Everything about one run: the party, the deck, gold, the act map and where
## you are on it. Builds each fight from the node you step on.
##
## The prototype has three acts. Beating an act's boss takes you to the next;
## beating Act 3's boss (GameData.FINAL_ACT) wins the run.

const Rules = preload("res://scripts/combat/rules.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const Battle = preload("res://scripts/combat/battle.gd")
const ActMap = preload("res://scripts/run/act_map.gd")
const GameData = preload("res://scripts/run/game_data.gd")

const PARTY_SIZE := 3
const REST_HEAL_SHARE := 0.3
## A champion knocked out in a fight you win gets back up with this share of HP.
const REVIVE_SHARE := 0.1
## Between acts every champion heals this share of max HP.
const ACT_HEAL_SHARE := 0.5
## Chance of each card rarity in rewards, per act: [Common, Uncommon, Rare, Legendary]
const REWARD_RARITY_WEIGHTS := {
	1: {
		"fight": [60, 32, 8],
		"elite": [25, 50, 25],
		"boss": [0, 40, 60],
	},
	2: {
		"fight": [35, 42, 20, 3],
		"elite": [10, 40, 35, 15],
		"boss": [0, 15, 50, 35],
	},
	3: {
		"fight": [20, 40, 30, 10],
		"elite": [0, 30, 40, 30],
		"boss": [0, 0, 40, 60],
	},
}
## Gold for winning, [low, high] per battle kind. Later acts pay more (ACT_GOLD_SCALE).
const GOLD_REWARD := {
	"fight": [12, 20],
	"elite": [30, 40],
	"boss": [60, 75],
}
const ACT_GOLD_SCALE := {1: 1.0, 2: 1.25, 3: 1.5}
## Shop prices by card rarity: Common, Uncommon, Rare, Legendary.
const SHOP_CARD_PRICES := [35, 55, 85, 130]
## Shop card slots by rarity, in order.
const SHOP_CARD_RARITIES := [0, 0, 1, 1, 2]
## From Act 2 on, the Rare slot is Legendary one time in this many.
const SHOP_LEGENDARY_ODDS := 4
## Removing a card costs this much, plus SHOP_REMOVE_STEP for each one removed before.
const SHOP_REMOVE_PRICE := 50
const SHOP_REMOVE_STEP := 25
const SHOP_HEAL_PRICE := 40
const SHOP_HEAL_SHARE := 0.25

var data = null  ## GameData
var rng := RandomNumberGenerator.new()
var seed_value: int = 0
var party: Array = []
var deck_ids: Array = []
var gold := 0
var act_map = null
var act := 1
var current_node_id := -1
var visited: Array = []
var fights_won := 0
var battle = null
## What the current battle is: "fight", "elite", "boss" or "exhibition".
var battle_kind := ""
## Gold the current event fight pays on a win, on top of the usual reward.
var battle_bonus_gold := 0
## Gold paid out by the last battle you won.
var last_gold_reward := 0
## True after an act's boss falls, until start_next_act().
var act_cleared := false
var acts_cleared := 0
var won := false
var lost := false
## The shop at the current node: {"cards": [{"id", "price", "sold"}], "remove_used", "heal_used"}
var shop: Dictionary = {}
var removals_bought := 0
## The event at the current node (a dict from events.json), or {}.
var event: Dictionary = {}


func start(p_data, leader_id: String, p_seed: int) -> void:
	data = p_data
	seed_value = p_seed
	rng.seed = p_seed
	act = 1
	act_map = ActMap.new()
	act_map.generate(rng, act)
	party = [make_champion(leader_id)]
	var starter_pool: Array = data.starters.duplicate()
	_shuffle(starter_pool)
	for i in mini(PARTY_SIZE - 1, starter_pool.size()):
		party.append(make_champion(starter_pool[i]))
	deck_ids = data.starter_deck.duplicate()


func make_champion(champion_id: String):
	return Combatant.from_dict(data.champions[champion_id])


func is_final_act() -> bool:
	return act >= GameData.FINAL_ACT


func reachable_node_ids() -> Array:
	if current_node_id < 0:
		return act_map.start_node_ids()
	return act_map.node_at(current_node_id)["next"]


func current_kind() -> String:
	if current_node_id < 0:
		return ""
	return act_map.node_at(current_node_id)["kind"]


## Moves onto a node. Fight nodes return a ready Battle; others return null.
## A shop node fills `shop`; an event node fills `event`.
func enter_node(node_id: int):
	if act_cleared:
		push_warning("This act is over. Call start_next_act() first.")
		return null
	if not (node_id in reachable_node_ids()):
		push_warning("Node %d is not reachable from here." % node_id)
		return null
	current_node_id = node_id
	visited.append(node_id)
	battle = null
	battle_kind = ""
	shop = {}
	event = {}
	var kind := current_kind()
	match kind:
		"fight", "elite", "boss":
			var pool_name := kind
			if kind == "fight" and act_map.node_at(current_node_id)["row"] <= 1:
				pool_name = "fight_easy"
			battle = _make_battle(kind, pool_name, _pick_arena(kind))
			return battle
		"shop":
			_stock_shop()
		"event":
			var ids: Array = data.event_ids(act)
			if not ids.is_empty():
				event = data.events[ids[rng.randi_range(0, ids.size() - 1)]]
	return null


func _pick_arena(kind: String) -> Dictionary:
	var ids: Array = []
	if kind == "boss":
		ids = data.boss_arena_ids(act)
	elif kind == "elite":
		ids = data.normal_arena_ids(act)
	if ids.is_empty():
		return {}
	return data.arenas[ids[rng.randi_range(0, ids.size() - 1)]]


func _make_battle(kind: String, pool_name: String, arena: Dictionary):
	battle_kind = kind
	battle_bonus_gold = 0
	var groups: Array = data.encounters(act).get(pool_name, [])
	var group: Array = groups[rng.randi_range(0, groups.size() - 1)]
	var foes: Array = []
	for enemy_id in group:
		var foe = Combatant.from_dict(data.enemies[enemy_id])
		if kind == "boss":
			foe.make_boss()
		foe.hp_multiplier *= data.pool_hp_multiplier(act, pool_name)
		foe.hp = foe.max_hp()
		foes.append(foe)
	var b = Battle.new()
	var fight_rng := RandomNumberGenerator.new()
	fight_rng.seed = rng.randi()
	b.setup(party, foes, deck_ids, data.cards, arena, fight_rng)
	return b


## Call once the current battle is over. Returns true if the run goes on.
## Beating a boss sets act_cleared (or won, in the final act).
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
	last_gold_reward = _roll_gold(battle_kind) + battle_bonus_gold
	gold += last_gold_reward
	if battle_kind == "boss":
		acts_cleared += 1
		if is_final_act():
			won = true
			return false
		act_cleared = true
	return true


func _roll_gold(kind: String) -> int:
	var band: Array = GOLD_REWARD.get(kind, GOLD_REWARD["fight"])
	var scale: float = ACT_GOLD_SCALE.get(act, 1.0)
	return int(round(rng.randi_range(band[0], band[1]) * scale))


## Moves on to the next act: a new map, and every champion heals ACT_HEAL_SHARE.
func start_next_act() -> void:
	if not act_cleared:
		return
	act_cleared = false
	act += 1
	for c in party:
		c.heal(maxi(1, int(c.max_hp() * ACT_HEAL_SHARE)))
	act_map = ActMap.new()
	act_map.generate(rng, act)
	current_node_id = -1
	visited = []
	battle = null
	battle_kind = ""


func reward_weights(kind: String) -> Array:
	var by_kind: Dictionary = REWARD_RARITY_WEIGHTS.get(act, REWARD_RARITY_WEIGHTS[REWARD_RARITY_WEIGHTS.keys().max()])
	if kind == "exhibition":
		kind = "fight"
	return by_kind.get(kind, by_kind["fight"])


func card_reward_choices(kind: String, count: int = 3) -> Array:
	var weights: Array = reward_weights(kind)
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


func random_card_of_rarity(rarity: int) -> String:
	var options: Array = data.card_ids_by_rarity(rarity)
	if options.is_empty():
		return ""
	return options[rng.randi_range(0, options.size() - 1)]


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
	for champion_id in data.recruits(act):
		if not (champion_id in in_party):
			pool.append(champion_id)
	_shuffle(pool)
	return pool.slice(0, mini(count, pool.size()))


## Replaces the champion at `party_pos` with a new recruit at full HP.
func recruit(champion_id: String, party_pos: int) -> void:
	party[party_pos] = make_champion(champion_id)


# ---------------------------------------------------------------------------
# Shop
# ---------------------------------------------------------------------------

func _stock_shop() -> void:
	var cards: Array = []
	var taken: Array = []
	for rarity in SHOP_CARD_RARITIES:
		var r: int = rarity
		if r == 2 and act >= 2 and rng.randi_range(1, SHOP_LEGENDARY_ODDS) == 1:
			r = 3
		var options: Array = []
		for card_id in data.card_ids_by_rarity(r):
			if not (card_id in taken):
				options.append(card_id)
		if options.is_empty():
			continue
		var card_id: String = options[rng.randi_range(0, options.size() - 1)]
		taken.append(card_id)
		cards.append({"id": card_id, "price": SHOP_CARD_PRICES[r], "sold": false})
	shop = {"cards": cards, "remove_used": false, "heal_used": false}


func remove_price() -> int:
	return SHOP_REMOVE_PRICE + SHOP_REMOVE_STEP * removals_bought


## Returns "" if the shop card in `slot` can be bought, else why not.
func why_cant_buy_card(slot: int) -> String:
	if shop.is_empty() or slot < 0 or slot >= shop["cards"].size():
		return "No such card."
	var offer: Dictionary = shop["cards"][slot]
	if offer["sold"]:
		return "Sold."
	if gold < int(offer["price"]):
		return "Not enough gold."
	return ""


func buy_card(slot: int) -> String:
	var reason := why_cant_buy_card(slot)
	if reason != "":
		return reason
	var offer: Dictionary = shop["cards"][slot]
	gold -= int(offer["price"])
	offer["sold"] = true
	add_card(offer["id"])
	return ""


func why_cant_buy_removal() -> String:
	if shop.is_empty():
		return "No shop here."
	if shop["remove_used"]:
		return "Already used."
	if gold < remove_price():
		return "Not enough gold."
	if deck_ids.size() <= 1:
		return "Your deck is too small."
	return ""


func buy_removal(card_id: String) -> String:
	var reason := why_cant_buy_removal()
	if reason != "":
		return reason
	if not (card_id in deck_ids):
		return "That card isn't in your deck."
	gold -= remove_price()
	removals_bought += 1
	shop["remove_used"] = true
	remove_card(card_id)
	return ""


func why_cant_buy_heal() -> String:
	if shop.is_empty():
		return "No shop here."
	if shop["heal_used"]:
		return "Already used."
	if gold < SHOP_HEAL_PRICE:
		return "Not enough gold."
	return ""


func buy_heal() -> String:
	var reason := why_cant_buy_heal()
	if reason != "":
		return reason
	gold -= SHOP_HEAL_PRICE
	shop["heal_used"] = true
	for c in party:
		c.heal(maxi(1, int(c.max_hp() * SHOP_HEAL_SHARE)))
	return ""


# ---------------------------------------------------------------------------
# Arena events
# ---------------------------------------------------------------------------

func event_options() -> Array:
	return event.get("options", [])


## Returns "" if option `index` of the current event can be chosen, else why not.
func why_cant_choose(index: int) -> String:
	var options := event_options()
	if index < 0 or index >= options.size():
		return "No such option."
	var option: Dictionary = options[index]
	if gold < int(option.get("cost", 0)):
		return "Not enough gold."
	for effect in option.get("effects", []):
		match effect.get("kind", ""):
			"remove_card":
				if deck_ids.size() <= 1:
					return "Your deck is too small."
			"prestige":
				if prestige_options().is_empty():
					return "No champion can train further."
	return ""


## Applies option `index` of the current event and returns what happened:
##   {"error": String, "lines": Array of String,
##    "next": "" | "remove_card" | "prestige" | "fight", "hurt_share": float}
## For "remove_card" and "prestige" the UI asks the player to pick, then calls
## event_remove_card() or event_prestige(). For "fight", `battle` is ready.
func choose_event_option(index: int) -> Dictionary:
	var result := {"error": why_cant_choose(index), "lines": [], "next": "", "hurt_share": 0.0}
	if result["error"] != "":
		return result
	var option: Dictionary = event_options()[index]
	var cost := int(option.get("cost", 0))
	if cost > 0:
		gold -= cost
		result["lines"].append("You pay %d gold." % cost)
	for effect in option.get("effects", []):
		var share := float(effect.get("share", 0.0))
		match effect.get("kind", ""):
			"gold":
				gold += int(effect.get("amount", 0))
				result["lines"].append("+%d gold." % int(effect.get("amount", 0)))
			"hurt_all":
				for c in party:
					if c.is_alive():
						c.hp = maxi(1, c.hp - int(c.max_hp() * share))
				result["lines"].append("Every champion loses %d%% of max HP." % int(round(share * 100)))
			"heal_all":
				for c in party:
					c.heal(maxi(1, int(c.max_hp() * share)))
				result["lines"].append("Every champion heals %d%% of max HP." % int(round(share * 100)))
			"card":
				var card_id := random_card_of_rarity(int(effect.get("rarity", 0)))
				if card_id != "":
					add_card(card_id)
					result["lines"].append("%s joins your deck." % data.card(card_id).get("name", card_id))
			"remove_card":
				result["next"] = "remove_card"
			"prestige":
				result["next"] = "prestige"
				result["hurt_share"] = float(effect.get("hurt_share", 0.0))
			"fight":
				var arena: Dictionary = data.arenas.get(str(effect.get("arena", "")), {})
				battle = _make_battle("exhibition", str(effect.get("pool", "exhibition")), arena)
				battle_bonus_gold = int(effect.get("gold", 0))
				result["next"] = "fight"
	event = {}
	return result


func event_remove_card(card_id: String) -> void:
	if card_id in deck_ids and deck_ids.size() > 1:
		remove_card(card_id)


## Prestige +1 for one champion, who then loses `hurt_share` of max HP (never below 1).
func event_prestige(party_pos: int, hurt_share: float) -> void:
	var c = party[party_pos]
	c.add_prestige()
	c.hp = maxi(1, c.hp - int(c.max_hp() * hurt_share))


# ---------------------------------------------------------------------------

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

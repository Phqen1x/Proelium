extends SceneTree
## Plays many whole runs headless, with no UI, and prints how far they get.
## Use it to check balance after changing enemies, cards or rewards.
##   godot --headless --path . -s tests/balance_sim.gd -- 300
##
## The bot is deliberately simple: it plays the first card it can afford,
## swaps only when the front champion is below a third of its HP, takes the
## first card reward, rests when hurt, recruits the first offer in place of the
## weakest champion, buys the first card it can afford in a shop, and takes the
## first event option it can.

const GameData = preload("res://scripts/run/game_data.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const Battle = preload("res://scripts/combat/battle.gd")


func _initialize() -> void:
	var runs := 300
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		runs = int(args[0])
	var data = GameData.new()
	data.load_all()
	var reached := {1: 0, 2: 0, 3: 0}
	var cleared := {1: 0, 2: 0, 3: 0}
	var rounds := {}   ## "act kind" -> [fights, rounds]
	var boss_tries := {1: 0, 2: 0, 3: 0}
	for r in runs:
		var run = RunState.new()
		run.start(data, data.leaders[r % data.leaders.size()], 5000 + r)
		reached[1] += 1
		var guard := 0
		while not run.won and not run.lost and guard < 600:
			guard += 1
			if run.act_cleared:
				cleared[run.act] += 1
				run.start_next_act()
				reached[run.act] += 1
			var choices: Array = run.reachable_node_ids()
			var b = run.enter_node(choices[r % choices.size()])
			match run.current_kind():
				"fight", "elite", "boss":
					_fight(run, b, rounds, boss_tries)
				"rest":
					var hurt := false
					for c in run.party:
						if c.hp * 2 < c.max_hp():
							hurt = true
					if hurt or run.prestige_options().is_empty():
						run.rest_heal()
					else:
						run.prestige(run.prestige_options()[0])
				"recruit":
					var picks: Array = run.recruit_choices()
					if not picks.is_empty():
						run.recruit(picks[0], _weakest(run))
				"shop":
					for slot in run.shop["cards"].size():
						if run.buy_card(slot) == "":
							break
					if run.deck_ids.count("strike") > 2:
						run.buy_removal("strike")
					run.buy_heal()
				"event":
					var options: Array = run.event_options()
					for i in options.size():
						if run.why_cant_choose(i) != "":
							continue
						var result: Dictionary = run.choose_event_option(i)
						match result["next"]:
							"fight":
								_fight(run, run.battle, rounds, boss_tries)
							"remove_card":
								run.event_remove_card("strike")
							"prestige":
								run.event_prestige(run.prestige_options()[0], result["hurt_share"])
						break
		if run.won:
			cleared[run.act] += 1
	print("runs: %d" % runs)
	for act in [1, 2, 3]:
		print("act %d: reached %d, cleared %d (%.0f%% of runs that reached it), boss fights %d" % [
			act, reached[act], cleared[act], 100.0 * cleared[act] / maxf(1, reached[act]), boss_tries[act]])
	var keys: Array = rounds.keys()
	keys.sort()
	for key in keys:
		print("  %s: %d fights, %.1f rounds on average" % [key, rounds[key][0], float(rounds[key][1]) / maxf(1, rounds[key][0])])
	quit(0)


func _fight(run, b, rounds: Dictionary, boss_tries: Dictionary) -> void:
	var guard := 0
	while not b.is_over() and guard < 2000:
		guard += 1
		var played := false
		for pos in b.deck.hand.size():
			if b.why_unplayable(pos) != "":
				continue
			if b.card_needs_swap_target(b.deck.hand[pos]):
				if b.active_champion().hp * 3 > b.active_champion().max_hp():
					continue
				b.play_card(pos, b.swap_targets()[0])
			else:
				b.play_card(pos)
			played = true
			break
		if not played:
			b.end_turn()
	var key := "act %d %s" % [run.act, run.battle_kind]
	if not rounds.has(key):
		rounds[key] = [0, 0]
	rounds[key][0] += 1
	rounds[key][1] += b.round_num
	if run.battle_kind == "boss":
		boss_tries[run.act] += 1
	var kind: String = run.battle_kind
	if run.finish_battle() and not run.act_cleared:
		var cards: Array = run.card_reward_choices(kind)
		if not cards.is_empty():
			run.add_card(cards[0])
		if kind == "elite" and not run.prestige_options().is_empty():
			run.prestige(run.prestige_options()[0])
	elif run.act_cleared:
		var cards: Array = run.card_reward_choices(kind)
		if not cards.is_empty():
			run.add_card(cards[0])


func _weakest(run) -> int:
	var worst := 0
	for i in run.party.size():
		if run.party[i].rarity < run.party[worst].rarity:
			worst = i
	return worst

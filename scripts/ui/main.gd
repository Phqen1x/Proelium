extends Control
## The whole prototype UI, built in code so it is easy to read and edit
## without the Godot editor. One screen at a time: title, leader pick, map,
## battle, reward, rest, recruit, shop, arena event, the break between acts,
## and the end of the run.
##
## Art: res://art/cards/<id>.png is shown for a champion, enemy, card or event
## (rendered by tools/blender/). A missing image shows a box marked
## "PLACEHOLDER ART". Behind the UI, ArenaStage draws the arena in 3D.

const Rules = preload("res://scripts/combat/rules.gd")
const Battle = preload("res://scripts/combat/battle.gd")
const GameData = preload("res://scripts/run/game_data.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const MapView = preload("res://scripts/ui/map_view.gd")
const ArenaStage = preload("res://scripts/ui/arena_stage.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const ART_DIR := "res://art/cards/"
const PANEL_COLOR := Color(0.14, 0.12, 0.14, 0.9)
const ACTIVE_COLOR := Color(0.95, 0.8, 0.3)
const TYPE_COLORS := [
	Color(0.6, 0.25, 0.2),   # Force Melee
	Color(0.2, 0.45, 0.6),   # Dexterous Melee
	Color(0.3, 0.55, 0.25),  # Long Range
	Color(0.5, 0.4, 0.3),    # Hand-to-Hand
]
const EFFECT_COLORS := {
	"strike": Color(0.6, 0.25, 0.2),
	"block": Color(0.3, 0.4, 0.6),
	"heal": Color(0.3, 0.6, 0.35),
	"stun": Color(0.6, 0.55, 0.2),
	"poison": Color(0.45, 0.6, 0.2),
	"attack_bonus": Color(0.7, 0.4, 0.15),
	"swap": Color(0.4, 0.35, 0.6),
	"disarm": Color(0.5, 0.5, 0.5),
	"draw": Color(0.3, 0.55, 0.6),
}

var data = null
var run = null
var _screen: Control = null
var _stage = null              ## ArenaStage, the 3D backdrop
var _pending_swap_card := -1   ## Hand slot of a swap card waiting for a target
var _log_seen := 0
var _log_lines: Array = []


func _ready() -> void:
	data = GameData.new()
	data.load_all()
	theme = UiTheme.build()
	_stage = ArenaStage.new()
	add_child(_stage)
	show_title()


# ---------------------------------------------------------------------------
# Building blocks
# ---------------------------------------------------------------------------

func _new_screen(place: String = "courtyard") -> VBoxContainer:
	_stage.show_place(place)
	if _screen != null:
		_screen.queue_free()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	_screen = margin
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	return box


## A one-line label. Use _para() for text that should wrap.
func _label(text: String, font_size: int = 18, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## A wrapping paragraph. Needs a parent that gives it a width (a VBox, or a
## custom_minimum_size), or it collapses to one letter per line.
func _para(text: String, font_size: int = 16, color: Color = Color.WHITE) -> Label:
	var l := _label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String, on_press: Callable, font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.pressed.connect(on_press)
	return b


func _centered(child: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.add_child(child)
	return c


func _panel(color: Color = PANEL_COLOR, border: Color = Color.TRANSPARENT) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	if border.a > 0:
		style.border_color = border
		style.set_border_width_all(3)
	p.add_theme_stylebox_override("panel", style)
	return p


## An image from res://art/cards/<id>.png if one exists, else a labelled
## placeholder box in `color`.
func _art(art_id: String, color: Color, art_size: Vector2) -> Control:
	var path := ART_DIR + art_id + ".png"
	if art_id != "" and ResourceLoader.exists(path):
		var tex := TextureRect.new()
		tex.texture = load(path)
		tex.custom_minimum_size = art_size
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		return tex
	var box := ColorRect.new()
	box.color = color
	box.custom_minimum_size = art_size
	var tag := _para("PLACEHOLDER ART", 10, Color(1, 1, 1, 0.55))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(tag)
	return box


func _hp_bar(c) -> Control:
	var box := VBoxContainer.new()
	var bar := ProgressBar.new()
	bar.max_value = c.max_hp()
	bar.value = c.hp
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.75, 0.2, 0.2) if c.hp * 3 < c.max_hp() else Color(0.3, 0.7, 0.3)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	box.add_child(_label("HP %d / %d" % [c.hp, c.max_hp()], 14))
	return box


## A champion or enemy card. `on_press` (optional) adds a button at the bottom.
func _fighter_panel(c, highlight: bool = false, button_text: String = "", on_press: Callable = Callable(), width: float = 220.0, art_height: float = 70.0) -> Control:
	var p := _panel(PANEL_COLOR, ACTIVE_COLOR if highlight else Color.TRANSPARENT)
	p.custom_minimum_size = Vector2(width, 0)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	p.add_child(box)
	box.add_child(_label(c.display_name + ("  (front)" if highlight else ""), 18, ACTIVE_COLOR if highlight else Color.WHITE))
	box.add_child(_art(c.art if c.art != "" else c.id, TYPE_COLORS[c.eff_attack_type()], Vector2(width - 20, art_height)))
	var traits := "%s · %s" % [Rules.RARITY_NAMES[c.rarity], Rules.ATTACK_TYPE_NAMES[c.eff_attack_type()]]
	if c.eff_weapon_property() != Rules.WeaponProperty.NONE:
		traits += " · " + Rules.WEAPON_PROPERTY_NAMES[c.eff_weapon_property()]
	box.add_child(_para(traits, 13, Color(0.85, 0.85, 0.85)))
	box.add_child(_label("ATK %d  DEF %d  SPD %d%s" % [c.eff_attack(), c.eff_defense(), c.speed,
		("  Prestige %d" % c.prestige) if c.prestige > 0 else ""], 13, Color(0.85, 0.85, 0.85)))
	box.add_child(_hp_bar(c))
	var status: String = c.status_text()
	if status != "":
		box.add_child(_para(status, 13, Color(1, 0.75, 0.4)))
	if not c.is_alive():
		box.add_child(_label("Knocked out", 14, Color(1, 0.4, 0.4)))
	if button_text != "":
		box.add_child(_button(button_text, on_press, 15))
	return p


func _card_panel(card_id: String, button_text: String, on_press: Callable, enabled: bool = true) -> Control:
	var d: Dictionary = data.card(card_id)
	var kind: String = d.get("effects", [{}])[0].get("kind", "strike")
	var p := _panel(PANEL_COLOR.lightened(0.05), Color(0.6, 0.6, 0.7))
	p.custom_minimum_size = Vector2(150, 0)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	p.add_child(box)
	var head := HBoxContainer.new()
	head.add_child(_label("%d" % int(d.get("cost", 0)), 20, Color(0.5, 0.8, 1.0)))
	var name_label := _label(d.get("name", card_id), 16)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	box.add_child(head)
	box.add_child(_art(card_id, EFFECT_COLORS.get(kind, Color.DIM_GRAY), Vector2(130, 50)))
	var text := _para(d.get("text", ""), 12, Color(0.9, 0.9, 0.9))
	text.custom_minimum_size = Vector2(130, 48)
	box.add_child(text)
	box.add_child(_label(Rules.RARITY_NAMES[int(d.get("rarity", 0))], 11, Color(0.7, 0.7, 0.7)))
	var b := _button(button_text, on_press, 15)
	b.disabled = not enabled
	box.add_child(b)
	return p


func _party_row(button_text: String = "", on_press_for: Callable = Callable(), only: Array = []) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for i in run.party.size():
		var label := button_text if (button_text != "" and (only.is_empty() or i in only)) else ""
		var cb := on_press_for.bind(i) if label != "" else Callable()
		row.add_child(_fighter_panel(run.party[i], false, label, cb))
	return row


# ---------------------------------------------------------------------------
# Title and leader pick
# ---------------------------------------------------------------------------

func show_title() -> void:
	var box := _new_screen()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := _label("PROELIUM", 64, ACTIVE_COLOR)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("A Roguelike Card Game", 26)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var note := _label("Three-act prototype. Working names.", 14, Color(0.7, 0.7, 0.7))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	var buttons := VBoxContainer.new()
	buttons.add_child(_button("Start a run", show_leader_pick, 24))
	buttons.add_child(_button("Quit", func(): get_tree().quit(), 18))
	box.add_child(_centered(buttons))
	var line_up: Array = []
	for n in data.leaders.size():
		line_up.append([data.leaders[n], [0.18, 0.3, 0.76][n % 3], 0.86, [25.0, 10.0, -25.0][n % 3]])
	_stage.set_fighters(line_up)


func show_leader_pick() -> void:
	var box := _new_screen()
	box.add_child(_label("Choose your leader", 32, ACTIVE_COLOR))
	box.add_child(_para("Your leader starts at the front. Two more champions join you at random.", 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for leader_id in data.leaders:
		var c = load("res://scripts/combat/combatant.gd").from_dict(data.champions[leader_id])
		var col := VBoxContainer.new()
		col.add_child(_fighter_panel(c, false, "Lead with " + c.display_name, _start_run.bind(leader_id), 260))
		var flavor := _para(c.flavor, 14, Color(0.75, 0.75, 0.75))
		flavor.custom_minimum_size = Vector2(260, 0)
		col.add_child(flavor)
		row.add_child(col)
	box.add_child(row)
	box.add_child(_para("Type matchups: Force Melee beats Dexterous Melee, Dexterous beats Long Range, Long Range beats Force Melee (1.3x, and 0.7x the other way). All three beat Hand-to-Hand.", 14, Color(0.75, 0.75, 0.75)))
	box.add_child(_button("Back", show_title))


func _start_run(leader_id: String) -> void:
	run = RunState.new()
	run.start(data, leader_id, randi())
	show_map()


# ---------------------------------------------------------------------------
# Map
# ---------------------------------------------------------------------------

func show_map() -> void:
	var box := _new_screen()
	var head := HBoxContainer.new()
	var title := _label("Act %d  ·  choose your next stop" % run.act, 26, ACTIVE_COLOR)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_label("Gold: %d  ·  Deck: %d cards  ·  Fights won: %d  ·  Seed %d" % [run.gold, run.deck_ids.size(), run.fights_won, run.seed_value], 14, Color(0.75, 0.75, 0.75)))
	box.add_child(head)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	box.add_child(body)

	var view := MapView.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.size_flags_stretch_ratio = 2.0
	body.add_child(view)
	view.show_map(run.act_map, run.reachable_node_ids(), run.visited, run.current_node_id)
	view.node_chosen.connect(_on_node_chosen)

	var side_panel := _panel()
	side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := VBoxContainer.new()
	side_panel.add_child(side)
	side.add_child(_label("Your party", 20))
	for c in run.party:
		side.add_child(_para("%s  ·  HP %d/%d%s" % [c.display_name, c.hp, c.max_hp(), ("  ·  Prestige %d" % c.prestige) if c.prestige > 0 else ""], 15))
	side.add_child(_label("Deck", 20))
	side.add_child(_para(_deck_summary(), 14, Color(0.8, 0.8, 0.8)))
	body.add_child(side_panel)


func _deck_summary() -> String:
	var counts := {}
	for card_id in run.deck_ids:
		counts[card_id] = counts.get(card_id, 0) + 1
	var parts := PackedStringArray()
	for card_id in counts:
		parts.append("%s x%d" % [data.card(card_id).get("name", card_id), counts[card_id]])
	return ", ".join(parts)


func _on_node_chosen(node_id: int) -> void:
	var b = run.enter_node(node_id)
	match run.current_kind():
		"fight", "elite", "boss":
			_log_seen = 0
			_log_lines.clear()
			show_battle()
		"rest":
			show_rest()
		"recruit":
			show_recruit()
		"shop":
			show_shop()
		"event":
			show_event()
		_:
			show_map()


# ---------------------------------------------------------------------------
# Battle
# ---------------------------------------------------------------------------

func show_battle() -> void:
	var b = run.battle
	var box := _new_screen(str(b.arena.get("id", "courtyard")))

	# Enemies
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var enemy_head := VBoxContainer.new()
	enemy_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kind: String = run.battle_kind
	enemy_head.add_child(_label("Act %d  ·  " % run.act + {"fight": "Fight", "elite": "Elite fight", "boss": "Boss fight", "exhibition": "Exhibition bout"}.get(kind, "Fight") + "  ·  Round %d" % b.round_num, 22, ACTIVE_COLOR))
	if not b.arena.is_empty():
		enemy_head.add_child(_para("Arena: %s. %s" % [b.arena.get("name", ""), b.arena.get("text", "")], 14, Color(1, 0.7, 0.4)))
	if not b.is_over():
		enemy_head.add_child(_para("Intent: " + b.intent_text(), 16, Color(1, 0.55, 0.55)))
	top.add_child(enemy_head)
	for i in b.enemies.size():
		var e = b.enemies[i]
		if e.is_alive() or i == b.enemy_index:
			top.add_child(_fighter_panel(e, i == b.enemy_index and e.is_alive(), "", Callable(), 190, 56))
	box.add_child(top)

	# Party and log
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 12)
	var targets: Array = b.swap_targets() if _pending_swap_card >= 0 else []
	for i in b.party.size():
		var c = b.party[i]
		var label := "Swap in" if i in targets else ""
		middle.add_child(_fighter_panel(c, i == b.active_index, label, _on_swap_target.bind(i), 190, 56))
	# A gap where the two front fighters stand in the 3D arena behind.
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(gap)
	var duel: Array = []
	if b.active_champion().is_alive():
		duel.append([b.active_champion().id, 0.55, 0.6, 55.0])
	if b.active_enemy().is_alive():
		duel.append([b.active_enemy().id, 0.655, 0.6, -55.0])
	_stage.set_fighters(duel)
	var log_box := _panel(Color(0.08, 0.08, 0.1))
	log_box.custom_minimum_size = Vector2(320, 0)
	var log_label := _para(_battle_log(b), 13, Color(0.85, 0.85, 0.85))
	log_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	log_box.add_child(log_label)
	middle.add_child(log_box)
	box.add_child(middle)

	# Hand and controls
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	var info := VBoxContainer.new()
	info.add_child(_label("Energy %d / %d" % [b.energy, Battle.ENERGY_PER_ROUND], 22, Color(0.5, 0.8, 1.0)))
	info.add_child(_label("Draw %d  ·  Discard %d" % [b.deck.draw_pile.size(), b.deck.discard.size()], 13, Color(0.75, 0.75, 0.75)))
	bottom.add_child(info)
	if b.is_over():
		var won: bool = b.state == Battle.State.WON
		bottom.add_child(_label("Victory!" if won else "Defeat.", 28, ACTIVE_COLOR if won else Color(1, 0.4, 0.4)))
		bottom.add_child(_button("Continue", _after_battle, 22))
	elif _pending_swap_card >= 0:
		bottom.add_child(_label("Choose a benched champion to swap in.", 18, ACTIVE_COLOR))
		bottom.add_child(_button("Cancel", _cancel_swap))
	else:
		for pos in b.deck.hand.size():
			var card_id: String = b.deck.hand[pos]
			var why: String = b.why_unplayable(pos)
			bottom.add_child(_card_panel(card_id, "Play" if why == "" else "Can't play", _on_play.bind(pos), why == ""))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom.add_child(spacer)
		var end_turn := _button("End turn", _on_end_turn, 22)
		end_turn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		end_turn.custom_minimum_size = Vector2(140, 60)
		bottom.add_child(end_turn)
	box.add_child(bottom)


func _battle_log(b) -> String:
	while _log_seen < b.messages.size():
		_log_lines.append(b.messages[_log_seen])
		_log_seen += 1
	var start := maxi(0, _log_lines.size() - 14)
	return "\n".join(PackedStringArray(_log_lines.slice(start)))


func _on_play(pos: int) -> void:
	var b = run.battle
	if b.card_needs_swap_target(b.deck.hand[pos]):
		_pending_swap_card = pos
		show_battle()
		return
	b.play_card(pos)
	show_battle()


func _cancel_swap() -> void:
	_pending_swap_card = -1
	show_battle()


func _on_swap_target(party_pos: int) -> void:
	var pos := _pending_swap_card
	_pending_swap_card = -1
	run.battle.play_card(pos, party_pos)
	show_battle()


func _on_end_turn() -> void:
	run.battle.end_turn()
	show_battle()


func _after_battle() -> void:
	var kind: String = run.battle_kind
	if not run.finish_battle():
		show_run_end()
		return
	show_card_reward(kind)


# ---------------------------------------------------------------------------
# Rewards, rest, recruit
# ---------------------------------------------------------------------------

func show_card_reward(kind: String) -> void:
	var box := _new_screen("reward")
	box.add_child(_label("Victory! Add a card to your deck", 30, ACTIVE_COLOR))
	box.add_child(_para("+%d gold (you have %d)." % [run.last_gold_reward, run.gold], 16, Color(1, 0.85, 0.4)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	for card_id in run.card_reward_choices(kind):
		row.add_child(_card_panel(card_id, "Take", _take_card.bind(card_id, kind)))
	box.add_child(row)
	box.add_child(_centered(_button("Skip", _after_reward.bind(kind))))


func _take_card(card_id: String, kind: String) -> void:
	run.add_card(card_id)
	_after_reward(kind)


func _after_reward(kind: String) -> void:
	if kind == "elite" and not run.prestige_options().is_empty():
		show_prestige("The crowd roars. Train one champion: Prestige +1 (stats x1.1).", show_map)
	elif run.act_cleared:
		show_act_cleared()
	else:
		show_map()


func show_prestige(message: String, then: Callable) -> void:
	var box := _new_screen("prestige")
	box.add_child(_label("Train a champion", 30, ACTIVE_COLOR))
	box.add_child(_para(message, 16))
	box.add_child(_party_row("Train", func(i): _train_and_continue(i, then), run.prestige_options()))
	box.add_child(_centered(_button("Skip", then)))


func _train_and_continue(party_pos: int, then: Callable) -> void:
	run.prestige(party_pos)
	then.call()


func _rest_heal() -> void:
	run.rest_heal()
	show_map()


func _show_rest_training() -> void:
	show_prestige("Prestige +1 raises Attack, Defense and Health by 10%.", show_map)


func show_rest() -> void:
	var box := _new_screen("rest")
	box.add_child(_label("A quiet corner of the arena", 30, ACTIVE_COLOR))
	box.add_child(_para("Rest to heal every champion 30% of their max HP (knocked out champions get back up), or train one champion instead.", 16))
	box.add_child(_party_row())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	row.add_child(_button("Rest (heal 30%)", _rest_heal, 22))
	if not run.prestige_options().is_empty():
		row.add_child(_button("Train (Prestige +1)", _show_rest_training, 22))
	box.add_child(row)


func show_recruit() -> void:
	var box := _new_screen("recruit")
	box.add_child(_label("A champion offers to join you", 30, ACTIVE_COLOR))
	box.add_child(_para("Pick one, then choose who leaves your party. Recruits arrive at full HP.", 16))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	for champion_id in run.recruit_choices():
		var c = run.make_champion(champion_id)
		var col := VBoxContainer.new()
		col.add_child(_fighter_panel(c, false, "Recruit " + c.display_name, _choose_replacement.bind(champion_id), 240))
		var flavor := _para(c.flavor, 13, Color(0.75, 0.75, 0.75))
		flavor.custom_minimum_size = Vector2(240, 0)
		col.add_child(flavor)
		row.add_child(col)
	box.add_child(row)
	box.add_child(_centered(_button("Keep my party", show_map)))


func _choose_replacement(champion_id: String) -> void:
	var box := _new_screen()
	var newcomer = run.make_champion(champion_id)
	box.add_child(_label("Who makes room for %s?" % newcomer.display_name, 30, ACTIVE_COLOR))
	box.add_child(_party_row("Replace", func(i): _replace_with(i, champion_id)))
	box.add_child(_centered(_button("Changed my mind", show_map)))


func _replace_with(party_pos: int, champion_id: String) -> void:
	run.recruit(champion_id, party_pos)
	show_map()


# ---------------------------------------------------------------------------
# Shop
# ---------------------------------------------------------------------------

func show_shop() -> void:
	var box := _new_screen("shop")
	box.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	var title := _label("The armourer's stall", 30, ACTIVE_COLOR)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_label("Gold: %d" % run.gold, 24, Color(1, 0.85, 0.4)))
	box.add_child(head)
	box.add_child(_para("Buy cards for your deck, pay to remove one, or patch up the party. Each service once per visit.", 16))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	for slot in run.shop.get("cards", []).size():
		var offer: Dictionary = run.shop["cards"][slot]
		var why: String = run.why_cant_buy_card(slot)
		var label := "Sold" if offer["sold"] else "Buy (%d gold)" % offer["price"]
		row.add_child(_card_panel(offer["id"], label, _shop_buy.bind(slot), why == ""))
	box.add_child(row)
	var services := HBoxContainer.new()
	services.alignment = BoxContainer.ALIGNMENT_CENTER
	services.add_theme_constant_override("separation", 20)
	var remove := _button("Remove a card (%d gold)" % run.remove_price(), _shop_pick_removal, 18)
	remove.disabled = run.why_cant_buy_removal() != ""
	services.add_child(remove)
	var heal := _button("Patch up: heal everyone %d%% (%d gold)" % [int(RunState.SHOP_HEAL_SHARE * 100), RunState.SHOP_HEAL_PRICE], _shop_heal, 18)
	heal.disabled = run.why_cant_buy_heal() != ""
	services.add_child(heal)
	box.add_child(services)
	box.add_child(_party_row())
	box.add_child(_centered(_button("Leave the shop", show_map, 20)))


func _shop_buy(slot: int) -> void:
	run.buy_card(slot)
	show_shop()


func _shop_heal() -> void:
	run.buy_heal()
	show_shop()


func _shop_pick_removal() -> void:
	show_card_picker("Remove a card for %d gold" % run.remove_price(), "Remove", _shop_remove, show_shop)


func _shop_remove(card_id: String) -> void:
	run.buy_removal(card_id)
	show_shop()


## Shows every distinct card in the deck with a button; calls on_pick(card_id).
func show_card_picker(title: String, button_text: String, on_pick: Callable, on_cancel: Callable, cancel_text: String = "Cancel") -> void:
	var box := _new_screen()
	box.add_child(_label(title, 30, ACTIVE_COLOR))
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var seen := {}
	for card_id in run.deck_ids:
		if seen.has(card_id):
			continue
		seen[card_id] = true
		var count: int = run.deck_ids.count(card_id)
		grid.add_child(_card_panel(card_id, button_text + (" (x%d)" % count if count > 1 else ""), on_pick.bind(card_id)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	box.add_child(scroll)
	box.add_child(_centered(_button(cancel_text, on_cancel)))


# ---------------------------------------------------------------------------
# Arena events
# ---------------------------------------------------------------------------

func show_event() -> void:
	var box := _new_screen("event_" + str(run.event.get("id", "")))
	var head := HBoxContainer.new()
	var title := _label(run.event.get("name", "Something happens"), 30, ACTIVE_COLOR)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_label("Gold: %d" % run.gold, 22, Color(1, 0.85, 0.4)))
	box.add_child(head)
	box.add_child(_art("event_" + str(run.event.get("id", "")), Color(0.35, 0.3, 0.45), Vector2(0, 170)))
	box.add_child(_para(run.event.get("text", ""), 18))
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 8)
	for i in run.event_options().size():
		var option: Dictionary = run.event_options()[i]
		var why: String = run.why_cant_choose(i)
		var b := _button("%s: %s%s" % [option.get("label", ""), option.get("text", ""), ("  (" + why + ")") if why != "" else ""], _choose_event.bind(i), 18)
		b.disabled = why != ""
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		options.add_child(b)
	box.add_child(options)
	box.add_child(_party_row())


func _choose_event(index: int) -> void:
	var result: Dictionary = run.choose_event_option(index)
	if result["error"] != "":
		show_event()
		return
	match result["next"]:
		"fight":
			_log_seen = 0
			_log_lines.clear()
			show_battle()
		"remove_card":
			show_card_picker("Remove a card from your deck", "Remove", _event_remove, show_map, "Keep every card")
		"prestige":
			_show_event_prestige(result["hurt_share"])
		_:
			show_event_result(result["lines"])


func _event_remove(card_id: String) -> void:
	run.event_remove_card(card_id)
	show_event_result(["%s leaves your deck." % data.card(card_id).get("name", card_id)])


func _show_event_prestige(hurt_share: float) -> void:
	var box := _new_screen()
	box.add_child(_label("Who trains?", 30, ACTIVE_COLOR))
	box.add_child(_para("Prestige +1 (stats x1.1), then they lose %d%% of max HP." % int(round(hurt_share * 100)), 16))
	box.add_child(_party_row("Train", func(i): _event_train(i, hurt_share), run.prestige_options()))


func _event_train(party_pos: int, hurt_share: float) -> void:
	run.event_prestige(party_pos, hurt_share)
	show_event_result(["%s reaches Prestige %d." % [run.party[party_pos].display_name, run.party[party_pos].prestige]])


func show_event_result(lines: Array) -> void:
	var box := _new_screen()
	box.add_child(_label("Done", 30, ACTIVE_COLOR))
	box.add_child(_para("\n".join(PackedStringArray(lines)) if not lines.is_empty() else "You walk on.", 18))
	box.add_child(_party_row())
	box.add_child(_centered(_button("Back to the map", show_map, 20)))


# ---------------------------------------------------------------------------
# Between acts
# ---------------------------------------------------------------------------

func show_act_cleared() -> void:
	var box := _new_screen("victory")
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := _label("Act %d cleared!" % run.act, 44, ACTIVE_COLOR)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var text := _para("The crowd carries you out of the arena. Before Act %d, every champion heals %d%% of max HP. Act %d has tougher enemies. Gold: %d." % [
		run.act + 1, int(RunState.ACT_HEAL_SHARE * 100), run.act + 1, run.gold], 18)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	box.add_child(_centered(_party_row()))
	box.add_child(_centered(_button("Go on to Act %d" % (run.act + 1), _start_next_act, 24)))


func _start_next_act() -> void:
	run.start_next_act()
	show_map()


# ---------------------------------------------------------------------------
# End of run
# ---------------------------------------------------------------------------

func show_run_end() -> void:
	var box := _new_screen("victory" if run.won else "deep_sand")
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := _label("Act %d cleared! You win this prototype." % run.act if run.won else "Your run ends here, in Act %d." % run.act, 40, ACTIVE_COLOR if run.won else Color(1, 0.45, 0.45))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var stats := _label("Acts cleared: %d  ·  Fights won: %d  ·  Deck size: %d  ·  Gold: %d  ·  Seed %d" % [run.acts_cleared, run.fights_won, run.deck_ids.size(), run.gold, run.seed_value], 18)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(stats)
	var buttons := VBoxContainer.new()
	buttons.add_child(_button("Start another run", show_leader_pick, 22))
	buttons.add_child(_button("Title screen", show_title, 18))
	box.add_child(_centered(buttons))

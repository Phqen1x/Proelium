extends Control
## Draws one act's map: a button per node, lines for the paths between them.
## Row 0 sits at the bottom and the boss at the top. Emits node_chosen when you
## click a node you can reach.

signal node_chosen(node_id: int)

const KIND_LABELS := {
	"fight": "Fight",
	"elite": "Elite",
	"rest": "Rest",
	"recruit": "Recruit",
	"shop": "Shop",
	"event": "Event",
	"boss": "BOSS",
}
const KIND_COLORS := {
	"fight": Color(0.55, 0.27, 0.27),
	"elite": Color(0.75, 0.45, 0.1),
	"rest": Color(0.25, 0.5, 0.35),
	"recruit": Color(0.3, 0.4, 0.7),
	"shop": Color(0.6, 0.5, 0.15),
	"event": Color(0.4, 0.3, 0.55),
	"boss": Color(0.55, 0.1, 0.45),
}
const NODE_SIZE := Vector2(96, 40)

var act_map = null
var reachable: Array = []
var visited: Array = []
var current_id := -1
var _buttons := {}


func show_map(p_map, p_reachable: Array, p_visited: Array, p_current: int) -> void:
	act_map = p_map
	reachable = p_reachable
	visited = p_visited
	current_id = p_current
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	for n in act_map.nodes:
		var b := Button.new()
		b.text = KIND_LABELS.get(n["kind"], n["kind"])
		if n["id"] == current_id:
			b.text = "> " + b.text + " <"
		elif n["id"] in visited:
			b.text += " (done)"
		b.custom_minimum_size = NODE_SIZE
		b.size = NODE_SIZE
		b.disabled = not (n["id"] in reachable)
		b.tooltip_text = _tooltip(n["kind"])
		var style := StyleBoxFlat.new()
		style.bg_color = KIND_COLORS.get(n["kind"], Color.DIM_GRAY)
		style.set_corner_radius_all(6)
		if n["id"] in reachable:
			style.border_color = Color.WHITE
			style.set_border_width_all(3)
		b.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate()
		hover.bg_color = style.bg_color.lightened(0.2)
		b.add_theme_stylebox_override("hover", hover)
		var dim := style.duplicate()
		dim.bg_color = style.bg_color.darkened(0.5)
		b.add_theme_stylebox_override("disabled", dim)
		var node_id: int = n["id"]
		b.pressed.connect(func(): node_chosen.emit(node_id))
		add_child(b)
		_buttons[node_id] = b
	_layout()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and act_map != null:
		_layout()
		queue_redraw()


func _node_center(n: Dictionary) -> Vector2:
	var row_count: int = act_map.rows.size()
	var margin := Vector2(NODE_SIZE.x, NODE_SIZE.y)
	var usable := size - margin * 2
	var x: float = margin.x + usable.x * n["x"]
	var y: float = margin.y + usable.y * (1.0 - float(n["row"]) / maxf(1.0, row_count - 1))
	return Vector2(x, y)


func _layout() -> void:
	for n in act_map.nodes:
		var b: Button = _buttons.get(n["id"])
		if b:
			b.position = _node_center(n) - NODE_SIZE / 2


func _draw() -> void:
	if act_map == null:
		return
	for n in act_map.nodes:
		for next_id in n["next"]:
			var from := _node_center(n)
			var to := _node_center(act_map.node_at(next_id))
			var col := Color(1, 1, 1, 0.25)
			if n["id"] == current_id and next_id in reachable:
				col = Color(1, 1, 1, 0.9)
			draw_line(from, to, col, 3.0, true)


func _tooltip(kind: String) -> String:
	match kind:
		"fight":
			return "A regular fight. Win to pick a new card."
		"elite":
			return "A tough fight in a hazardous arena. Better cards, and a Prestige upgrade."
		"rest":
			return "Heal every champion 30%, or train one (Prestige +1)."
		"recruit":
			return "Swap a champion in your party for a stronger recruit."
		"shop":
			return "Spend gold on cards, a card removal or healing."
		"event":
			return "Something is happening in the arena. Choose what to do."
		"boss":
			return "The act boss, in its own hazardous arena."
	return ""

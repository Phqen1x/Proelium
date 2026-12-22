extends RefCounted
## One act's branching map: rows of nodes, each linked to one or two nodes in
## the next row, ending in a single boss node. About 15 nodes per act.
## From Act 2 on, the map also has arena events and a shop.

const REGULAR_ROWS := 6

## act -> kind -> [weight, earliest row]. Acts past the last entry use the last one.
const KIND_WEIGHTS_BY_ACT := {
	1: {
		"fight": [45, 0],
		"recruit": [20, 1],
		"elite": [15, 2],
		"rest": [20, 2],
	},
	2: {
		"fight": [38, 0],
		"event": [20, 1],
		"recruit": [12, 1],
		"elite": [15, 2],
		"rest": [15, 2],
		"shop": [10, 2],
	},
	3: {
		"fight": [34, 0],
		"event": [20, 1],
		"recruit": [12, 1],
		"elite": [18, 2],
		"rest": [16, 2],
		"shop": [12, 2],
	},
}
## Kinds every map of that act has at least one of, placed on rows 2 to 4.
const REQUIRED_KINDS_BY_ACT := {
	1: ["elite"],
	2: ["elite", "shop"],
	3: ["elite", "shop"],
}

## Each node: {"id", "row", "col", "kind", "x" (0..1 across the row), "next": [ids]}
var nodes: Array = []
var rows: Array = []  ## row index -> Array of node ids
var act := 1
var _weights: Dictionary = {}


func generate(rng: RandomNumberGenerator, p_act: int = 1) -> void:
	act = p_act
	_weights = KIND_WEIGHTS_BY_ACT.get(act, KIND_WEIGHTS_BY_ACT[KIND_WEIGHTS_BY_ACT.keys().max()])
	nodes.clear()
	rows.clear()
	for r in REGULAR_ROWS + 1:
		var count := 1
		if r == 0:
			count = 3
		elif r < REGULAR_ROWS:
			count = rng.randi_range(2, 3)
		var row_ids: Array = []
		for c in count:
			var kind := "boss"
			if r == 0:
				kind = "fight"
			elif r == REGULAR_ROWS - 1:
				kind = "rest"
			elif r < REGULAR_ROWS:
				kind = _pick_kind(r, rng)
			var new_node := {"id": nodes.size(), "row": r, "col": c, "kind": kind, "x": (c + 0.5) / count, "next": []}
			nodes.append(new_node)
			row_ids.append(new_node["id"])
		rows.append(row_ids)
	for kind in REQUIRED_KINDS_BY_ACT.get(act, ["elite"]):
		_ensure_kind(kind, rng)
	_link_rows(rng)


func _pick_kind(row: int, rng: RandomNumberGenerator) -> String:
	var total := 0
	for kind in _weights:
		if row >= _weights[kind][1]:
			total += _weights[kind][0]
	var roll := rng.randi_range(1, total)
	for kind in _weights:
		if row < _weights[kind][1]:
			continue
		roll -= _weights[kind][0]
		if roll <= 0:
			return kind
	return "fight"


## Makes sure the map has at least one node of `kind`, on rows 2 to 4. It
## only turns a plain fight into it, so one required kind never replaces another.
func _ensure_kind(kind: String, rng: RandomNumberGenerator) -> void:
	for n in nodes:
		if n["kind"] == kind:
			return
	var required: Array = REQUIRED_KINDS_BY_ACT.get(act, ["elite"])
	var fights: Array = []
	var others: Array = []
	for r in range(2, REGULAR_ROWS - 1):
		for node_id in rows[r]:
			if nodes[node_id]["kind"] == "fight":
				fights.append(node_id)
			elif not (nodes[node_id]["kind"] in required):
				others.append(node_id)
	var candidates: Array = fights if not fights.is_empty() else others
	var pick: int = candidates[rng.randi_range(0, candidates.size() - 1)]
	nodes[pick]["kind"] = kind


func _link_rows(rng: RandomNumberGenerator) -> void:
	for r in rows.size() - 1:
		var here: Array = rows[r]
		var there: Array = rows[r + 1]
		for node_id in here:
			var from: Dictionary = nodes[node_id]
			var from_x: float = from["x"]
			var by_distance := there.duplicate()
			by_distance.sort_custom(func(a, b): return absf(nodes[a]["x"] - from_x) < absf(nodes[b]["x"] - from_x))
			from["next"].append(by_distance[0])
			if by_distance.size() > 1 and rng.randf() < 0.5:
				from["next"].append(by_distance[1])
		# Every node in the next row must be reachable.
		for target_id in there:
			if _has_incoming(target_id, here):
				continue
			var nearest = here[0]
			for node_id in here:
				if absf(nodes[node_id]["x"] - nodes[target_id]["x"]) < absf(nodes[nearest]["x"] - nodes[target_id]["x"]):
					nearest = node_id
			nodes[nearest]["next"].append(target_id)


func _has_incoming(target_id: int, from_ids: Array) -> bool:
	for node_id in from_ids:
		if target_id in nodes[node_id]["next"]:
			return true
	return false


func node_at(node_id: int) -> Dictionary:
	return nodes[node_id]


func boss_node_id() -> int:
	return rows[rows.size() - 1][0]


func start_node_ids() -> Array:
	return rows[0]

extends RefCounted
## One act's branching map: rows of nodes, each linked to one or two nodes in
## the next row, ending in a single boss node. About 15 nodes per act.

const REGULAR_ROWS := 6

## kind -> [weight, earliest row]
const KIND_WEIGHTS := {
	"fight": [45, 0],
	"recruit": [20, 1],
	"elite": [15, 2],
	"rest": [20, 2],
}

## Each node: {"id", "row", "col", "kind", "x" (0..1 across the row), "next": [ids]}
var nodes: Array = []
var rows: Array = []  ## row index -> Array of node ids


func generate(rng: RandomNumberGenerator) -> void:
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
	_ensure_an_elite(rng)
	_link_rows(rng)


func _pick_kind(row: int, rng: RandomNumberGenerator) -> String:
	var total := 0
	for kind in KIND_WEIGHTS:
		if row >= KIND_WEIGHTS[kind][1]:
			total += KIND_WEIGHTS[kind][0]
	var roll := rng.randi_range(1, total)
	for kind in KIND_WEIGHTS:
		if row < KIND_WEIGHTS[kind][1]:
			continue
		roll -= KIND_WEIGHTS[kind][0]
		if roll <= 0:
			return kind
	return "fight"


## Every act gets at least one elite fight, on rows 2 to 4.
func _ensure_an_elite(rng: RandomNumberGenerator) -> void:
	for n in nodes:
		if n["kind"] == "elite":
			return
	var row: int = rng.randi_range(2, REGULAR_ROWS - 2)
	var ids: Array = rows[row]
	nodes[ids[rng.randi_range(0, ids.size() - 1)]]["kind"] = "elite"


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

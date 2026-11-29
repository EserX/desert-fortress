extends RefCounted
## Short movements for objects (v2.10.5): gates, metal doors and hatches swing,
## switch levers flip, chest lids lift while the chest is open, crate lids
## tumble off when searched, the well bucket dips when you draw water.
##
## Only looks: the game state (open, opened, on) changes at once and the tween
## only moves the mesh to match, so saving, nav and the rules never wait for
## it. Each tween is made by the node it moves, so it dies with that node (a
## piece taken down mid-swing leaves nothing behind to check).

## When true everything snaps to its end pose at once (tests that look at a
## pose straight after an action set this).
static var instant := false
## Running tweens, for finish_all. Pruned on every call (a handful at a time).
static var _live: Array = []


## Moves node's property `prop` ("rotation:x", "position"...) to `to` over secs.
## A second call on the same node and property replaces the first, from where
## the first had got to. Snaps when the node is not in the tree yet.
static func swing(node: Node3D, prop: String, to: Variant, secs := 0.4,
		trans := Tween.TRANS_CUBIC, ease_type := Tween.EASE_OUT) -> Tween:
	return steps(node, prop, [[to, secs, trans, ease_type]])


## Like swing but through several poses in turn: each step is
## [to, secs] or [to, secs, trans, ease]. Ends on the last step's pose.
static func steps(node: Node3D, prop: String, list: Array) -> Tween:
	if node == null or not is_instance_valid(node) or list.is_empty():
		return null
	stop(node, prop)
	var total := 0.0
	for s in list:
		total += float(s[1])
	if instant or total <= 0.0 or not node.is_inside_tree():
		node.set_indexed(prop, list[-1][0])
		return null
	var tw := node.create_tween()
	for s in list:
		var t := tw.tween_property(node, prop, s[0], float(s[1]))
		t.set_trans(s[2] if s.size() > 2 else Tween.TRANS_CUBIC)
		t.set_ease(s[3] if s.size() > 3 else Tween.EASE_OUT)
	node.set_meta(_meta(prop), tw)
	_prune()
	_live.append(tw)
	return tw


## Stops a running move of node's prop where it is (nothing if none).
static func stop(node: Node3D, prop: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	var m := _meta(prop)
	if node.has_meta(m):
		var old = node.get_meta(m)
		if old is Tween and old.is_valid():
			old.kill()
		node.remove_meta(m)


## True while node's prop is still moving.
static func moving(node: Node3D, prop: String) -> bool:
	if node == null or not is_instance_valid(node) or not node.has_meta(_meta(prop)):
		return false
	var tw = node.get_meta(_meta(prop))
	return tw is Tween and tw.is_valid() and tw.is_running()


## Jumps every running move to its end pose (tests, screenshots).
static func finish_all() -> void:
	for tw in _live.duplicate():
		if tw is Tween and tw.is_valid():
			tw.custom_step(1000.0)
	_live.clear()


static func _prune() -> void:
	_live = _live.filter(func(tw): return tw is Tween and tw.is_valid() and tw.is_running())


static func _meta(prop: String) -> String:
	return "anim_" + prop.replace(":", "_")

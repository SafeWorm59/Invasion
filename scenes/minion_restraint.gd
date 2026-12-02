extends RefCounted


static func count_nearby_minions(target: Node2D, radius: float) -> int:
	if not is_instance_valid(target) or radius <= 0.0:
		return 0

	var nearby_count := 0
	var radius_squared := radius * radius
	for node in target.get_tree().get_nodes_in_group("minions"):
		if not is_instance_valid(node) or not node is Node2D:
			continue
		if (
			node.get("dying") == true
			or node.get("being_engulfed") == true
			or node.get("dissolved") == true
			or not node.has_method("is_contributing_to_restraint")
			or not node.is_contributing_to_restraint(target)
		):
			continue
		if target.global_position.distance_squared_to(
			node.global_position
		) <= radius_squared:
			nearby_count += 1
	return nearby_count

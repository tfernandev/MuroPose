extends SceneTree
func _init():
	var s = load("res://assets/muneco.glb").instantiate()
	root.add_child(s)
	_dump(s, 0)
	var sk: Skeleton3D = s.find_children("*", "Skeleton3D", true, false)[0]
	for i in sk.get_bone_count():
		var g = sk.get_bone_global_rest(i)
		print("BONE ", i, " ", sk.get_bone_name(i), " parent=", sk.get_bone_parent(i), " origin=", g.origin, " y=", g.basis.y, " x=", g.basis.x)
	quit()
func _dump(n, d):
	if d < 4 or n is MeshInstance3D:
		print("  ".repeat(d), n.name, " [", n.get_class(), "]", (" bone=" + n.bone_name) if n is BoneAttachment3D else "")
	for c in n.get_children(): _dump(c, d + 1)

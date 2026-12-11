extends SceneTree
## Test headless: godot --headless --path . -s tools/test_game.gd
## 1) cada pose entra en su propio agujero y no en los de otras poses
## 2) el ragdoll respeta límites de codos/rodillas y no se desarma

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		print("FAIL ", msg)


func _states() -> Array:
	var out := []
	for a in 5:
		for b in 5:
			for c in 3:
				out.append([a, b, c])
	return out


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	world.add_child(floor_body)
	var rig := PoseRig.new()
	world.add_child(rig)
	await process_frame

	# ---- 1) silueta
	var states := _states()
	var holes := {}
	for s in states:
		holes[str(s)] = rig.target_silhouette(s)
	var self_ok := 0
	var false_pos := []
	for s in states:
		rig.set_state(s, true)
		if rig.fits(holes[str(s)], PoseWall.PAD):
			self_ok += 1
		else:
			_check(false, "pose %s no entra en su propio agujero" % [s])
		for t in states:
			if t != s and rig.fits(holes[str(t)], PoseWall.PAD):
				false_pos.append([s, t])
	print("SILUETA: %d/%d poses entran en su agujero; falsos positivos: %d de %d pares" %
		[self_ok, states.size(), false_pos.size(), states.size() * (states.size() - 1)])
	for fp in false_pos.slice(0, 8):
		print("  entra ", rig.state_label(fp[0]), "  en agujero de  ", rig.state_label(fp[1]))
	# pose a mitad de transición no debe entrar
	rig.set_state([0, 0, 0], true)
	rig.set_state([1, 1, 0])
	rig._process(0.03)
	_check(not rig.fits(holes[str([1, 1, 0])], PoseWall.PAD), "pose a mitad de transición entró")

	# ---- 2) ragdoll
	var worst_gap := 0.0
	for s in [[0, 0, 0], [3, 3, 2], [4, 1, 1], [2, 3, 2]]:
		rig.set_state(s, true)
		var rd := Ragdoll.new()
		world.add_child(rd)
		rd.build(rig, Vector3(0, 2.2, -6.0))
		var anchors := {}
		for bname in rd.joints:
			var j: Joint3D = rd.joints[bname]
			var pa: RigidBody3D = j.get_node(j.node_a)
			anchors[bname] = [pa, pa.global_transform.affine_inverse() * j.global_position]
		var rng := {}
		for bname in ["Forearm.L", "Forearm.R", "Shin.L", "Shin.R"]:
			rng[bname] = [999.0, -999.0]
		var start := {}
		for bname in rng:
			start[bname] = rd.hinge_angle(bname)
		var gap := 0.0
		var bad_pos := false
		for f in 360:  # 3 s a 120 Hz
			await physics_frame
			for bname in rng:
				var a := rd.hinge_angle(bname)
				rng[bname][0] = minf(rng[bname][0], a)
				rng[bname][1] = maxf(rng[bname][1], a)
			for bname in anchors:
				var pa: RigidBody3D = anchors[bname][0]
				var child: RigidBody3D = rd.bodies[bname]
				gap = maxf(gap, (pa.global_transform * anchors[bname][1]).distance_to(child.global_position))
			for b in rd.bodies.values():
				var p: Vector3 = b.global_position
				if not p.is_finite() or p.y < -0.3 or p.y > 6.0:
					bad_pos = true
		worst_gap = maxf(worst_gap, gap)
		var line := "RAGDOLL %s: sep max %.1f cm" % [rig.state_label(s), gap * 100.0]
		for bname in rng:
			var lim: Array = Ragdoll.HINGES[Ragdoll.kind(bname)]
			line += " | %s %.0f° (%.0f..%.0f)" % [bname, start[bname], rng[bname][0], rng[bname][1]]
			_check(rng[bname][0] >= lim[0] - 8.0 and rng[bname][1] <= lim[1] + 8.0,
				"%s fuera de límites en %s: %.0f..%.0f" % [bname, s, rng[bname][0], rng[bname][1]])
		print(line)
		_check(not bad_pos, "ragdoll con posiciones inválidas en %s" % [s])
		_check(gap < 0.06, "articulación separada %.1f cm en %s" % [gap * 100.0, s])
		rd.queue_free()
		await physics_frame

	# ---- 3) agua: sin piso, el ragdoll cae al agua, salpica y flota
	floor_body.queue_free()
	await physics_frame
	# misma altura y empuje que en el juego (muñeco sobre el muelle, y=0)
	rig.set_state([1, 1, 1], true)
	rig.position.y = 0.0
	var rd := Ragdoll.new()
	world.add_child(rd)
	var splashes := [0]
	rd.splashed.connect(func(_p, _s): splashes[0] += 1)
	rd.build(rig, Vector3(1.9, 2.8, -3.2))
	var deepest := 0.0
	var hips_at_2s := 0.0
	for f in 720:  # 6 s
		await physics_frame
		deepest = minf(deepest, rd.bodies["Hips"].global_position.y)
		if f == 240:
			hips_at_2s = rd.bodies["Hips"].global_position.y
	print("AGUA: cadera más hundida %.2f, a los 2 s %.2f" % [deepest, hips_at_2s])
	_check(hips_at_2s > Ragdoll.WATER_Y - 0.4, "a los 2 s el muñeco sigue bajo el agua (%.2f)" % hips_at_2s)
	var ys := 0.0
	var speed := 0.0
	for b in rd.bodies.values():
		ys += b.global_position.y
		speed = maxf(speed, b.linear_velocity.length())
	ys /= rd.bodies.size()
	print("AGUA: salpicaduras %d, altura media %.2f (agua %.2f), vel max %.2f m/s" % [splashes[0], ys, Ragdoll.WATER_Y, speed])
	_check(splashes[0] > 0, "no hubo salpicadura")
	_check(absf(ys - Ragdoll.WATER_Y) < 0.35, "el ragdoll no flota en la superficie")
	_check(speed < 1.5, "el ragdoll no se calma en el agua")

	print("RESULTADO: ", "OK" if failures == 0 else "%d fallas" % failures)
	quit(1 if failures else 0)

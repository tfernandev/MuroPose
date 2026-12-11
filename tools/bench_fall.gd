extends SceneTree
## Mide cuánto tarda el frame del choque (crear ragdoll + salpicaduras).
##   godot --path . -s tools/bench_fall.gd
var main: Node

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()

func _run() -> void:
	for i in 90:
		await process_frame
	for round in 2:
		var t0 := Time.get_ticks_usec()
		var rd := Ragdoll.new()
		main.add_child(rd)
		rd.build(main.rig, Vector3(0, 2, -3))
		var t1 := Time.get_ticks_usec()
		main.splash(Vector3(2, -1, -1), 1.0)
		var t2 := Time.get_ticks_usec()
		var worst := 0.0
		for i in 120:
			var f0 := Time.get_ticks_usec()
			await process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - f0) / 1000.0)
		print("RONDA %d: ragdoll.build %.1f ms | splash %.1f ms | peor frame siguiente %.1f ms" % [round + 1, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, worst])
		rd.queue_free()
		await process_frame
	quit()

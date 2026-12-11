extends SceneTree
## Captura de pantallas jugando solo (necesita ventana, no --headless):
##   godot --path . -s tools/capture.gd -- <carpeta_salida>

var out_dir := "user://capturas"
var main: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await process_frame
		t += root.get_process_delta_time()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := out_dir.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _new_wall(target: Array, z: float, y := 0.0) -> void:
	if main.wall:
		main.wall.queue_free()
	main._spawn_wall(target)
	main.wall.position.z = z
	main.wall.position.y = y


func _run() -> void:
	while main.skin != 0:
		main.next_skin()
	await _wait(0.25)
	await _shot("0_aparece")
	await _wait(0.9)
	# 1) Pared "codo / agachado / codo" saliendo del agua; el muñeco está parado.
	_new_wall([3, 3, 2], 20.0, -2.0)
	await _wait(0.35)
	await _shot("1_sale_del_agua")
	for slot in [0, 0, 0, 1, 1, 1, 2, 2]:
		main._on_limb(slot)
	await _wait(1.0)
	await _shot("2_pose_lista")
	while main.wall and not main.wall.checked:
		await process_frame
	await _wait(0.25)
	await _shot("3_festejo")
	await _wait(1.5)
	# 2) Pared "arriba / abierto / arriba" con el muñeco en otra pose: al agua.
	_new_wall([2, 2, 1], 7.0)
	main.wall.speed = 8.0
	while main.phase == 0:
		await process_frame
	await _wait(0.9)
	await _shot("4_al_agua")
	await _wait(1.6)
	await _shot("5_flota")
	await _wait(1.5)
	# 3) Skins
	for i in range(1, 4):
		main.next_skin()
		await _wait(0.3)
		await _shot("6_skin_%d" % i)
	main.next_skin()
	print("score=", main.score, " lives=", main.lives)
	quit()

extends Node

## Root scene controller wiring CameraRig, WorldBuilder, HUD, and keyboard shortcuts.

var camera_rig: CameraRig
var world_builder: WorldBuilder
var hud: HUD


func _ready() -> void:
	camera_rig = CameraRig.new()
	add_child(camera_rig)

	world_builder = WorldBuilder.new()
	world_builder.camera_rig = camera_rig
	add_child(world_builder)

	hud = HUD.new()
	hud.camera_rig = camera_rig
	hud.world_builder = world_builder
	add_child(hud)

	world_builder.hover_shadow_feedback.connect(hud.set_hover_feedback)
	get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud and hud.handle_back_pressed():
			return
		get_tree().quit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	var k := (event as InputEventKey).keycode
	match k:
		KEY_TAB:
			GameState.cycle_selected_piece()
		KEY_X, KEY_1:
			GameState.rotate_selected_piece("x")
		KEY_Y, KEY_2:
			GameState.rotate_selected_piece("y")
		KEY_C, KEY_3:
			GameState.rotate_selected_piece("z")
		KEY_LEFT, KEY_A:
			GameState.nudge_selected(Vector3i(-1, 0, 0))
		KEY_RIGHT, KEY_D:
			GameState.nudge_selected(Vector3i(1, 0, 0))
		KEY_UP, KEY_W:
			GameState.nudge_selected(Vector3i(0, 0, -1))
		KEY_DOWN, KEY_S:
			GameState.nudge_selected(Vector3i(0, 0, 1))
		KEY_B:
			GameState.select_next_blank_block()
		KEY_V:
			GameState.toggle_sun_rays()
		KEY_G:
			camera_rig.cycle_preset()
		KEY_H:
			GameState.request_blueprint_hint()
		KEY_Z:
			GameState.undo()
		KEY_R:
			GameState.reset_level()
		KEY_M:
			SoundManager.toggle_mute()
			hud.refresh()
		KEY_ESCAPE:
			hud.handle_back_pressed()
			GameState.clear_hint()

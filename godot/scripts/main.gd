extends Control

var _repo: DataRepo
var _state: GameState

var _root_vbox: VBoxContainer
var _top_bar: TopAuditBar
var _view_host: Control
var _overwatch_view: SorenOverwatchView
var _story_view: StoryTheaterView
var _battle_view: TacticalBattleView
var _workshop_modal: WorkshopModal
var _evidence_drawer: EvidenceDrawer

var _active_mode: String = "overwatch"
var _active_node_id: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = ThemeFactory.build_theme()

	_repo = DataRepo.new()
	var loaded: bool = _repo.load_all()

	_state = GameState.new()
	if loaded:
		_state.sync_from_repo(_repo)

	_build_ui_tree()
	_wire_signals()

	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var is_selftest: bool = false
	var capture_dir: String = ""
	for i in range(user_args.size()):
		var arg: String = str(user_args[i])
		if arg == "--selftest":
			is_selftest = true
		elif arg == "--capture-showcase" and i + 1 < user_args.size():
			capture_dir = str(user_args[i + 1])

	if is_selftest:
		call_deferred("_run_selftest", loaded)
	elif not capture_dir.is_empty():
		call_deferred("_run_capture_showcase", loaded, capture_dir)
	else:
		if loaded:
			_show_overwatch()
		else:
			push_error("[Main] Failed to load DataRepo!")


func _build_ui_tree() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = ThemeFactory.COLOR_CHARCOAL_DEEP
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_root_vbox = VBoxContainer.new()
	_root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_vbox.add_theme_constant_override("separation", 0)
	add_child(_root_vbox)

	_top_bar = TopAuditBar.new()
	_root_vbox.add_child(_top_bar)

	_view_host = Control.new()
	_view_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view_host.clip_contents = true
	_root_vbox.add_child(_view_host)

	_overwatch_view = SorenOverwatchView.new()
	_overwatch_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_host.add_child(_overwatch_view)

	_story_view = StoryTheaterView.new()
	_story_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_story_view.visible = false
	_view_host.add_child(_story_view)

	_battle_view = TacticalBattleView.new()
	_battle_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_view.visible = false
	_view_host.add_child(_battle_view)

	_workshop_modal = WorkshopModal.new()
	_workshop_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_workshop_modal.visible = false
	_view_host.add_child(_workshop_modal)

	_evidence_drawer = EvidenceDrawer.new()
	_evidence_drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_evidence_drawer.visible = false
	add_child(_evidence_drawer)


func _wire_signals() -> void:
	_top_bar.back_to_overwatch.connect(_show_overwatch)
	_top_bar.open_evidence.connect(_on_open_evidence_default)
	_top_bar.toggle_unlock_all.connect(_on_toggle_unlock_all)

	_overwatch_view.launch_node.connect(_launch_node)
	_overwatch_view.open_evidence.connect(_on_open_evidence_default)

	_story_view.node_finished.connect(_on_node_finished)
	_story_view.back_to_overwatch.connect(_show_overwatch)
	_story_view.open_evidence.connect(_on_open_evidence_card)

	_workshop_modal.workshop_finished.connect(_on_node_finished)
	_workshop_modal.back_to_overwatch.connect(_show_overwatch)
	_workshop_modal.state_changed.connect(_on_subview_state_changed)

	_battle_view.battle_finished.connect(_on_battle_finished)
	_battle_view.proceed_after_battle.connect(_on_node_finished)
	_battle_view.back_to_overwatch.connect(_show_overwatch)


func _show_overwatch() -> void:
	_active_mode = "overwatch"
	_active_node_id = ""
	_overwatch_view.visible = true
	_story_view.visible = false
	_battle_view.visible = false
	_workshop_modal.visible = false
	_battle_view.close_cutin()

	_overwatch_view.setup(_repo, _state)
	var dist_id: String = _state.selected_district_id if not _state.selected_district_id.is_empty() else "d1_monastery"
	_overwatch_view.select_district(dist_id)
	_top_bar.refresh(_repo, _state, "圣城索伦战略沙盘 · 第一卷《灰塔与腐骨》", false)


func _launch_node(node_id: String) -> void:
	var meta: Dictionary = _repo.get_node_meta(node_id)
	if meta.is_empty() and node_id == "vol02_prelude_skirmish":
		meta = _repo.get_node_meta("Skirmish-01")
		node_id = "Skirmish-01"

	var resolved_id: String = str(meta.get("node_id", node_id))
	var node_type: String = str(meta.get("node_type", ""))
	if node_type.is_empty():
		if resolved_id.begins_with("S"):
			node_type = "story_node"
		elif resolved_id.begins_with("W"):
			node_type = "workshop_intermission"
		else:
			node_type = "tactical_stage"

	_active_node_id = resolved_id
	_state.current_node_id = resolved_id
	_overwatch_view.visible = false
	_story_view.visible = false
	_battle_view.visible = false
	_workshop_modal.visible = false
	_evidence_drawer.visible = false

	var title_txt: String = str(meta.get("title", resolved_id))
	_top_bar.refresh(_repo, _state, "%s · %s" % [resolved_id, title_txt], true)

	if node_type == "story_node":
		_active_mode = "story"
		_story_view.visible = true
		_story_view.start_story(resolved_id, _repo, _state)
	elif node_type == "workshop_intermission":
		_active_mode = "workshop"
		_workshop_modal.visible = true
		_workshop_modal.start_workshop(resolved_id, _repo, _state)
	else:
		_active_mode = "battle"
		_battle_view.visible = true
		_battle_view.start_stage(resolved_id, _repo, _state)


func _on_node_finished(node_id: String, next_node_id: String) -> void:
	_state.complete_node(node_id)
	if _repo != null and bool(_repo.manifest.get("playable_slice_only", false)) and not _state.unlock_all_demo:
		var slice_nodes: Array = _repo.manifest.get("playable_slice_nodes", [])
		if next_node_id.is_empty() or not slice_nodes.has(next_node_id):
			_show_overwatch()
			return
	if next_node_id.is_empty() or next_node_id == "S2-01":
		_show_overwatch()
		return
	_launch_node(next_node_id)


func _on_battle_finished(victory: bool, node_id: String, next_node_id: String) -> void:
	_top_bar.refresh(_repo, _state, "%s · %s" % [node_id, "战役胜利" if victory else "战役失败"], true)
	if victory and not next_node_id.is_empty() and next_node_id != "S2-01":
		_state.current_node_id = next_node_id


func _on_subview_state_changed() -> void:
	if _active_mode == "overwatch" or _active_node_id.is_empty():
		return
	var meta: Dictionary = _repo.get_node_meta(_active_node_id) if _repo != null else {}
	var title_txt: String = str(meta.get("title", _active_node_id))
	_top_bar.refresh(_repo, _state, "%s · %s" % [_active_node_id, title_txt], true)


func _on_open_evidence_default() -> void:
	_open_evidence("")


func _on_open_evidence_card(card_id: String) -> void:
	_open_evidence(card_id)


func _open_evidence(focus_card_id: String) -> void:
	if _evidence_drawer.has_method("open_drawer"):
		_evidence_drawer.call("open_drawer", _repo, _state, focus_card_id)
	elif _evidence_drawer.has_method("open_evidence"):
		_evidence_drawer.call("open_evidence", _repo, _state, focus_card_id)
	elif _evidence_drawer.has_method("show_cards"):
		_evidence_drawer.call("show_cards", _repo, _state, focus_card_id)
	elif _evidence_drawer.has_method("refresh"):
		_evidence_drawer.call("refresh", _repo, _state, focus_card_id)
		_evidence_drawer.visible = true
	else:
		_evidence_drawer.visible = true


func _on_toggle_unlock_all() -> void:
	_state.unlock_all_demo = not _state.unlock_all_demo
	if _active_mode == "overwatch":
		_overwatch_view.setup(_repo, _state)
		_overwatch_view.select_district(_state.selected_district_id)
	_top_bar.refresh(_repo, _state, "演示模式：" + ("全节点开放" if _state.unlock_all_demo else "顺序推进"), _active_mode != "overwatch")


func _find_adjacent_walkable_for_julian() -> Vector2i:
	var julian: Dictionary = _battle_view.get_unit_by_id("julian_mohr")
	if julian.is_empty():
		return Vector2i(15, 8)
	var jx: int = int(julian["x"])
	var jy: int = int(julian["y"])
	var stage: Dictionary = _repo.load_tactical_stage("B1-01")
	var grid: Dictionary = CombatRules.parse_ascii_map(stage)
	var cands: Array = [
		Vector2i(jx - 1, jy),
		Vector2i(jx, jy - 1),
		Vector2i(jx, jy + 1),
		Vector2i(jx + 1, jy),
	]
	var stage_occ: Dictionary = {}
	for u in stage.get("units_player", []):
		if u is Dictionary:
			var sp: Array = u.get("spawn", [])
			if sp.size() >= 2:
				stage_occ[Vector2i(int(sp[0]), int(sp[1]))] = true
	for u2 in stage.get("units_enemy", []):
		if u2 is Dictionary:
			var sp2: Array = u2.get("spawn", [])
			if sp2.size() >= 2:
				stage_occ[Vector2i(int(sp2[0]), int(sp2[1]))] = true
	for p in cands:
		var t: Dictionary = CombatRules.get_tile_at(grid, p.x, p.y)
		if not t.is_empty() and CombatRules.is_tile_walkable(t) and not stage_occ.has(p):
			return p
	for p2 in cands:
		var t2: Dictionary = CombatRules.get_tile_at(grid, p2.x, p2.y)
		if not t2.is_empty() and CombatRules.is_tile_walkable(t2):
			return p2
	return Vector2i(jx - 1, jy)


func _fail_selftest(msg: String) -> void:
	printerr("GODOT_SELFTEST_FAIL: " + msg)
	get_tree().quit(1)


func _run_selftest(loaded: bool) -> void:
	await get_tree().process_frame
	if not loaded:
		_fail_selftest("DataRepo.load_all() returned false")
		return

	var nodes_arr: Array = _repo.manifest.get("nodes", [])
	if nodes_arr.size() != 18:
		_fail_selftest("Expected 18 nodes in volume_01_manifest, got %d" % nodes_arr.size())
		return

	if _repo.districts.size() != 6:
		_fail_selftest("Expected 6 overwatch districts, got %d" % _repo.districts.size())
		return

	if _state.unlock_all_demo:
		_fail_selftest("Expected unlock_all_demo == false in slice mode")
		return

	if not _state.is_node_accessible("S1-01", _repo) or _state.is_node_accessible("S1-03", _repo):
		_fail_selftest("Expected strict slice node accessibility gating")
		return

	_show_overwatch()
	await get_tree().process_frame

	_story_view.suppress_transitions = true
	_launch_node("S1-01")
	if _story_view.get_total_lines() != 24:
		_fail_selftest("Expected S1-01 total lines == 24, got %d" % _story_view.get_total_lines())
		return
	await get_tree().process_frame
	_story_view.advance_line()
	_story_view.advance_line()
	await get_tree().process_frame
	if _story_view.get_current_line_index() != 2:
		_fail_selftest("Expected S1-01 line_index == 2 after 2 advances, got %d" % _story_view.get_current_line_index())
		return

	_launch_node("B1-01")
	await get_tree().process_frame
	var gsize: Vector2i = _battle_view.get_grid_size()
	if gsize != Vector2i(16, 12):
		_fail_selftest("Expected B1-01 size 16x12, got %dx%d" % [gsize.x, gsize.y])
		return
	if not _battle_view.has_tileset_active():
		_fail_selftest("Expected B1-01 to have active TileMapLayer tileset")
		return

	var calvin_pre: Dictionary = _battle_view.get_unit_by_id("calvin_claudius")
	if calvin_pre.is_empty():
		_fail_selftest("Failed to locate calvin_claudius in B1-01")
		return
	calvin_pre["hp"] = 70
	var heal_res: Dictionary = _battle_view.execute_scripted_strike(
		"hannah_weiss", Vector2i(-1, -1), "field_medkit_toss", "calvin_claudius", false
	)
	if not bool(heal_res.get("ok", false)) or not bool(heal_res.get("is_heal", false)) or int(heal_res.get("heal", 0)) != 32:
		_fail_selftest("Expected hannah_weiss field_medkit_toss heal == 32, got " + str(heal_res))
		return
	if int(_battle_view.get_unit_by_id("calvin_claudius").get("hp", 0)) != 102:
		_fail_selftest("Expected calvin HP == 102 after Hannah heal")
		return

	if not _battle_view.select_unit_by_id("calvin_claudius"):
		_fail_selftest("Failed to select calvin_claudius")
		return

	if not _battle_view.preview_skill_by_id("heavy_cleave"):
		_fail_selftest("Failed to preview heavy_cleave")
		return

	var adj: Vector2i = _find_adjacent_walkable_for_julian()
	var strike_res: Dictionary = _battle_view.execute_scripted_strike(
		"calvin_claudius", adj, "heavy_cleave", "julian_mohr", false
	)
	if not bool(strike_res.get("ok", false)):
		_fail_selftest("execute_scripted_strike failed: " + str(strike_res.get("reason", "")))
		return

	if not bool(strike_res.get("shield_shattered", false)):
		_fail_selftest("Expected julian_mohr shield to be shattered by heavy_cleave")
		return

	if int(strike_res.get("damage", 0)) <= 0:
		_fail_selftest("Expected positive damage from heavy_cleave")
		return

	var calvin_after: Dictionary = _battle_view.get_unit_by_id("calvin_claudius")
	if int(calvin_after.get("silver_erosion_pct", 0)) != 18:
		_fail_selftest("Expected calvin silver_erosion_pct locked at 18 on B1-01, got %d" % int(calvin_after.get("silver_erosion_pct", 0)))
		return

	_battle_view.close_cutin()
	_battle_view.quick_resolve_victory()
	await get_tree().process_frame
	if not _state.is_node_completed("B1-01") or _state.silver_quota != 2 or _state.purse_coppers != 38:
		_fail_selftest("Expected B1-01 completed, quota=2, coppers=38, got quota=%d coppers=%d" % [_state.silver_quota, _state.purse_coppers])
		return

	_launch_node("W1-01")
	await get_tree().process_frame
	if not _workshop_modal.purchase_upgrade_by_id("smoothbore_polishing"):
		_fail_selftest("Expected W1-01 purchase_upgrade_by_id('smoothbore_polishing') to succeed")
		return
	if _state.silver_quota != 1 or _state.purse_coppers != 38:
		_fail_selftest("Expected quota=1 and coppers=38 after purchase, got quota=%d coppers=%d" % [_state.silver_quota, _state.purse_coppers])
		return

	print("GODOT_SELFTEST_PASS")
	get_tree().quit(0)


func _wait_and_save_png(out_path: String) -> void:
	for _i in range(8):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var tex: ViewportTexture = get_viewport().get_texture()
	if tex != null:
		var img: Image = tex.get_image()
		if img != null and not img.is_empty():
			img.save_png(out_path)


func _run_capture_showcase(loaded: bool, out_dir: String) -> void:
	if not loaded:
		printerr("CAPTURE_SHOWCASE_FAIL: DataRepo failed to load")
		get_tree().quit(1)
		return

	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	for _i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var win: Window = get_window()
	var tex_check: ViewportTexture = get_viewport().get_texture()
	if win != null and (tex_check == null or tex_check.get_width() != 1920 or tex_check.get_height() != 1080):
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		win.content_scale_size = Vector2i(1920, 1080)
		for _j in range(3):
			await get_tree().process_frame

	DirAccess.make_dir_recursive_absolute(out_dir)

	# 1. Soren Overwatch Map (Slice 3 nodes)
	_show_overwatch()
	_overwatch_view.select_district("d1_monastery")
	await _wait_and_save_png(out_dir.path_join("01_overwatch_slice_3nodes.png"))

	# 2. Story Theater S1-01 (Line 3 Roland half-body bust on audit hall)
	_story_view.suppress_transitions = true
	_launch_node("S1-01")
	_story_view.advance_line()
	_story_view.advance_line()
	await _wait_and_save_png(out_dir.path_join("02_s1_01_story_bust.png"))

	# 3. Tactical Battle B1-01 (16x12 tileset + circular tokens)
	_launch_node("B1-01")
	_battle_view.select_unit_by_id("calvin_claudius")
	_battle_view.preview_skill_by_id("heavy_cleave")
	await _wait_and_save_png(out_dir.path_join("03_b1_01_tactical_16x12_tileset.png"))

	# 4. Workshop Intermission W1-01
	_battle_view.quick_resolve_victory()
	_launch_node("W1-01")
	_workshop_modal.purchase_upgrade_by_id("smoothbore_polishing")
	await _wait_and_save_png(out_dir.path_join("04_w1_01_workshop_intermission.png"))

	get_tree().quit(0)

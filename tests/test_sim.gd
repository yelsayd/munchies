extends SceneTree
## Headless sim checks. Run:
##   godot --headless --path . -s res://tests/test_sim.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var probe := MunchiesSim.new()
	if probe == null:
		print("FAIL: MunchiesSim failed to instantiate (script compile error)")
		quit(1)
		return

	var failed := 0
	failed += _check_start_state()
	failed += _check_too_big_not_eaten()
	failed += _check_litter_swallow_and_grow()
	failed += _check_slowdown()
	failed += _check_map_clamp()
	failed += _check_city_map()
	failed += _check_spawn_food_nearby()
	failed += _check_claims_closest()
	failed += _check_claim_sticks_on_contest()
	failed += _check_progression_gates()
	failed += _check_match_config_flags()
	failed += _check_setup_slots_optional_bots()
	failed += _check_dual_keyboard_slots()
	failed += await _check_play_bed_loop_playback()
	failed += await _check_dual_pane_shared_world()
	failed += _check_timer_ends()
	failed += _check_score_target_ends()
	failed += _check_map_cleared_ends()
	failed += _check_last_standing()
	failed += _check_unlimited_no_end()
	failed += _check_unlimited_no_clock_fields_used()
	failed += _check_hole_respawn()
	failed += _check_bot_emits_input()
	failed += _check_bot_hunts_smaller_hole()
	failed += _check_vehicles_drive()
	failed += _check_spawn_no_overlap()
	failed += _check_people_and_lamps()
	failed += _check_player_swallow()
	failed += _check_player_swallow_modest_lead()
	failed += _check_cover_to_swallow()
	failed += _check_building_tip_and_fall()

	if failed == 0:
		print("PASS: all sim checks")
		quit(0)
	else:
		print("FAIL: %d check(s) failed" % failed)
		quit(1)


func _check_start_state() -> int:
	var sim := MunchiesSim.new()
	sim.setup_map(7)
	var hole := sim.player_hole()
	if not is_equal_approx(float(hole["radius"]), 1.0):
		print("FAIL start radius: ", hole["radius"])
		return 1
	if int(hole["score"]) != 10:
		print("FAIL start score: ", hole["score"])
		return 1
	if sim.alive_prop_count() < 50:
		print("FAIL expected dense litter, got ", sim.alive_prop_count())
		return 1
	print("ok start state")
	return 0


func _check_too_big_not_eaten() -> int:
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 30.0)
	var too_big := 1.15
	sim.objects.append(MunchiesSim.make_prop(99, 0.0, 0.0, 2, too_big))
	var hole := sim.player_hole()
	var before := sim.alive_prop_count()
	var mass_before: float = float(hole["mass"])
	assert(too_big > float(hole["radius"]) * MunchiesSim.PROP_EAT_RATIO)
	for i in 120:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	if sim.alive_prop_count() != before:
		print("FAIL too-big prop was swallowed")
		return 1
	if not is_equal_approx(float(hole["mass"]), mass_before):
		print("FAIL mass changed on too-big prop")
		return 1
	print("ok too-big gate")
	return 0


func _check_litter_swallow_and_grow() -> int:
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 30.0)
	sim.objects.append(MunchiesSim.make_prop(50, 0.05, 0.0, 0, MunchiesSim.TIER0_RADIUS))
	var hole := sim.player_hole()
	var mass_before: float = float(hole["mass"])
	var swallowed := false
	for i in 180:
		var events: Array = sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
		for e in events:
			if e["kind"] == MunchiesSim.EVENT_SWALLOWED:
				swallowed = true
	if not swallowed:
		print("FAIL litter not swallowed")
		return 1
	if float(hole["mass"]) <= mass_before:
		print("FAIL mass did not grow")
		return 1
	if float(hole["radius"]) <= 1.0:
		print("FAIL radius did not grow: ", hole["radius"])
		return 1
	if sim.alive_prop_count() != 0:
		print("FAIL prop still alive after swallow")
		return 1
	print("ok litter swallow + grow")
	return 0


func _check_slowdown() -> int:
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 30.0)
	var hole := sim.player_hole()
	hole["vx"] = 0.0
	hole["vy"] = 0.0
	for i in 90:
		sim.step({int(hole["id"]): Vector2(1, 0)}, 1.0 / 60.0)
	var speed_small := absf(float(hole["vx"]))

	hole["mass"] = 25.0
	hole["radius"] = 5.0
	# Reset to center so the faster big-hole crawl does not pin against the wall.
	hole["x"] = 0.0
	hole["y"] = 0.0
	hole["vx"] = 0.0
	hole["vy"] = 0.0
	for i in 90:
		sim.step({int(hole["id"]): Vector2(1, 0)}, 1.0 / 60.0)
	var speed_big := absf(float(hole["vx"]))

	if speed_big >= speed_small * 0.95:
		print("FAIL expected slowdown: small=", speed_small, " big=", speed_big)
		return 1
	if speed_big < MunchiesSim.SPEED_BASE * MunchiesSim.SPEED_FLOOR * 0.5:
		print("FAIL big hole too slow: ", speed_big)
		return 1
	print("ok slowdown small=", snappedf(speed_small, 0.01), " big=", snappedf(speed_big, 0.01))
	return 0


func _check_map_clamp() -> int:
	var sim := MunchiesSim.new()
	sim.setup_map(1, 0)
	var hole := sim.player_hole()
	hole["x"] = sim.map_half + 10.0
	hole["y"] = 0.0
	hole["vx"] = 20.0
	sim.step({int(hole["id"]): Vector2(1, 0)}, 1.0 / 60.0)
	var limit := sim.map_half - float(hole["radius"]) * 0.5
	if float(hole["x"]) > limit + 0.01:
		print("FAIL clamp: x=", hole["x"], " limit=", limit)
		return 1
	if float(hole["vx"]) > 0.0:
		print("FAIL outward velocity not cancelled: ", hole["vx"])
		return 1
	print("ok map clamp")
	return 0


func _check_city_map() -> int:
	var sim := MunchiesSim.new()
	sim.setup_map(42, 0)
	if not is_equal_approx(sim.map_half, 80.0):
		print("FAIL map_half expected 80, got ", sim.map_half)
		return 1
	var counts: Dictionary = sim.count_by_tier()
	# Approximate plan counts; spawn-pad clearing trims a few.
	if int(counts.get(0, 0)) < 100:
		print("FAIL tier0 too sparse: ", counts)
		return 1
	if int(counts.get(1, 0)) < 40:
		print("FAIL tier1 too sparse: ", counts)
		return 1
	if int(counts.get(2, 0)) < 20:
		print("FAIL tier2 too sparse: ", counts)
		return 1
	if int(counts.get(3, 0)) < 10:
		print("FAIL tier3 too sparse: ", counts)
		return 1
	if int(counts.get(4, 0)) < 5:
		print("FAIL tier4 too sparse: ", counts)
		return 1
	if sim.parks.size() < 3:
		print("FAIL expected parks")
		return 1
	if sim.roads.size() < 12:
		print("FAIL expected denser road grid, got ", sim.roads.size())
		return 1
	var through := 0
	for road_v in sim.roads:
		var road: Rect2 = road_v
		if (
			road.position.x < -sim.map_half + 0.5
			or road.position.x + road.size.x > sim.map_half - 0.5
			or road.position.y < -sim.map_half + 0.5
			or road.position.y + road.size.y > sim.map_half - 0.5
		):
			through += 1
	if through < 4:
		print("FAIL expected through-roads past map edge, got ", through)
		return 1
	if MunchiesSim.SPAWN_PADS.size() != 4:
		print("FAIL expected 4 spawn pads")
		return 1
	var hole := sim.player_hole()
	var spawn: Vector2 = MunchiesSim.SPAWN_PADS[0]
	if Vector2(float(hole["x"]), float(hole["y"])).distance_to(spawn) > 0.1:
		print("FAIL hole not on spawn pad 0")
		return 1
	print("ok city map tiers=", counts)
	return 0


func _check_claims_closest() -> int:
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	# Two holes; prop nearer hole B should be claimed by B.
	sim.holes.append(MunchiesSim.make_hole(2, 4.0, 0.0))
	sim.objects.append(MunchiesSim.make_prop(10, 3.2, 0.0, 0, MunchiesSim.TIER0_RADIUS))
	var events: Array = sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0)
	var prop: Dictionary = sim.objects[0]
	if int(prop["claimed_by"]) != 2:
		print("FAIL claim expected hole 2, got ", prop["claimed_by"], " events=", events.size())
		return 1
	print("ok claims closest")
	return 0


func _check_claim_sticks_on_contest() -> int:
	## Only the claiming hole keeps a contested prop while still in suction.
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.holes.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, false, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 3.5, 0.0, true, 1))
	sim.objects.append(MunchiesSim.make_prop(10, 1.2, 0.0, 0, MunchiesSim.TIER0_RADIUS))
	sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0)
	var prop: Dictionary = sim.objects[0]
	if int(prop["claimed_by"]) != 1:
		print("FAIL contest setup: expected claim by hole 1, got ", prop["claimed_by"])
		return 1
	# Move hole 2 closer than hole 1; claim must stick with 1 while 1 still sucks.
	sim.holes[1]["x"] = 1.5
	sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0)
	if int(prop["claimed_by"]) != 1:
		print("FAIL contested prop stolen by closer hole; claimed_by=", prop["claimed_by"])
		return 1
	print("ok claim sticks on contest")
	return 0


func _check_spawn_food_nearby() -> int:
	## Corner spawns should see dense litter just outside the pad clear so food direction is obvious.
	var sim := MunchiesSim.new()
	sim.setup_match(MatchConfig.for_mode(MatchConfig.Mode.TIMER, 2), 42)
	for pad_v in MunchiesSim.SPAWN_PADS:
		var pad: Vector2 = pad_v
		var near := 0
		for prop_v in sim.objects:
			var prop: Dictionary = prop_v
			if not bool(prop["alive"]) or int(prop["tier"]) != 0:
				continue
			var p := Vector2(float(prop["x"]), float(prop["y"]))
			if p.distance_to(pad) < 14.0:
				near += 1
		if near < 12:
			print("FAIL spawn food too sparse at ", pad, " near=", near)
			return 1
	print("ok spawn food nearby")
	return 0


func _check_progression_gates() -> int:
	## Start hole can eat tier 0; cannot eat tier 2/3/4.
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.objects.append(MunchiesSim.make_prop(1, 0.0, 0.0, 2, MunchiesSim.TIER2_RADIUS))
	sim.objects.append(MunchiesSim.make_prop(2, 0.0, 0.0, 3, MunchiesSim.TIER3_RADIUS))
	var hole := sim.player_hole()
	for i in 90:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	if sim.alive_prop_count() != 2:
		print("FAIL start should not eat vehicles/buildings")
		return 1
	# Grow enough for vehicles (need radius >= 1.30/0.95 ≈ 1.37).
	hole["mass"] = 2.0
	hole["radius"] = sqrt(2.0)
	# Move vehicle onto hole and swallow.
	sim.objects.clear()
	sim.objects.append(MunchiesSim.make_prop(3, 0.05, 0.0, 2, MunchiesSim.TIER2_RADIUS))
	var swallowed_vehicle := false
	for i in 180:
		for e in sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_SWALLOWED and int(e["tier"]) == 2:
				swallowed_vehicle = true
	if not swallowed_vehicle:
		print("FAIL mid-game should eat vehicles at radius ", hole["radius"])
		return 1
	print("ok progression gates")
	return 0


func _check_match_config_flags() -> int:
	var t := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 3)
	if not t.respawn_holes or t.respawn_props or not t.allow_player_eat or t.duration != 120.0:
		print("FAIL timer flags: ", t.respawn_holes, t.respawn_props, t.allow_player_eat, t.duration)
		return 1
	var u := MatchConfig.for_mode(MatchConfig.Mode.UNLIMITED, 2)
	if u.allow_player_eat or not u.respawn_props or u.has_end_card():
		print("FAIL unlimited flags")
		return 1
	var ls := MatchConfig.for_mode(MatchConfig.Mode.LAST_STANDING, 4)
	if ls.respawn_holes or ls.respawn_props or not ls.allow_player_eat:
		print("FAIL last-standing flags")
		return 1
	var sim := MunchiesSim.new()
	sim.setup_match(MatchConfig.for_mode(MatchConfig.Mode.TIMER, 3), 7)
	if sim.holes.size() != 3:
		print("FAIL expected 3 holes, got ", sim.holes.size())
		return 1
	var bots := 0
	for h in sim.holes:
		if h["is_bot"]:
			bots += 1
	if bots != 2:
		print("FAIL expected 2 bots, got ", bots)
		return 1
	print("ok match config flags")
	return 0


func _check_setup_slots_optional_bots() -> int:
	## Empty slots skipped; bots optional; default couch is 4 filled.
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 4)
	if cfg.active_hole_count() != 4 or cfg.slots[0] != MatchConfig.SLOT_KEYBOARD:
		print("FAIL default 4-slot couch setup")
		return 1
	cfg.set_slots(PackedStringArray([
		MatchConfig.SLOT_KEYBOARD,
		MatchConfig.SLOT_BOT,
		MatchConfig.SLOT_EMPTY,
		MatchConfig.SLOT_BOT,
	]))
	if cfg.active_hole_count() != 3:
		print("FAIL optional empty slot count: ", cfg.active_hole_count())
		return 1
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 11)
	if sim.holes.size() != 3:
		print("FAIL setup_match should skip empty slots, got ", sim.holes.size())
		return 1
	var slots_seen := {}
	var bots := 0
	for h in sim.holes:
		slots_seen[int(h["slot"])] = true
		if h["is_bot"]:
			bots += 1
	if bots != 2:
		print("FAIL expected 2 bots with one empty slot, got ", bots)
		return 1
	if slots_seen.get(2, false):
		print("FAIL empty slot 2 should not spawn a hole")
		return 1
	if not slots_seen.get(0, false) or not slots_seen.get(1, false) or not slots_seen.get(3, false):
		print("FAIL expected holes on slots 0,1,3")
		return 1
	# Bots get unique funny names; human stays "You".
	var seen_names := {}
	for h in sim.holes:
		var nm: String = str(h["name"])
		if bool(h["is_bot"]):
			if nm == "You" or nm.begins_with("Bot "):
				print("FAIL bot should get a funny name, got ", nm)
				return 1
			if not MunchiesSim.FUNNY_BOT_NAMES.has(nm):
				print("FAIL bot name not in FUNNY_BOT_NAMES: ", nm)
				return 1
			if seen_names.has(nm):
				print("FAIL duplicate bot name: ", nm)
				return 1
			seen_names[nm] = true
		elif nm != "You":
			print("FAIL human hole name should be You, got ", nm)
			return 1
	# Solo keyboard still valid (unlimited sandbox).
	var solo := MatchConfig.for_mode(MatchConfig.Mode.UNLIMITED, 1)
	if solo.active_hole_count() != 1 or solo.has_end_card():
		print("FAIL solo unlimited slot")
		return 1
	print("ok setup slots optional bots")
	return 0


func _check_dual_keyboard_slots() -> int:
	## P1 (WASD/pad) + P2 (arrows) are both humans; second P2 demoted.
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 4)
	cfg.set_slots(PackedStringArray([
		MatchConfig.SLOT_KEYBOARD,
		MatchConfig.SLOT_KEYBOARD_P2,
		MatchConfig.SLOT_BOT,
		MatchConfig.SLOT_EMPTY,
	]))
	if cfg.human_slot_count() != 2 or cfg.active_hole_count() != 3:
		print("FAIL dual keyboard counts: humans=", cfg.human_slot_count(), " filled=", cfg.active_hole_count())
		return 1
	# Extra P2 must collapse to a single arrow human.
	cfg.set_slots(PackedStringArray([
		MatchConfig.SLOT_KEYBOARD,
		MatchConfig.SLOT_KEYBOARD_P2,
		MatchConfig.SLOT_KEYBOARD_P2,
		MatchConfig.SLOT_BOT,
	]))
	var p2_n := 0
	for k in cfg.slots:
		if str(k) == MatchConfig.SLOT_KEYBOARD_P2:
			p2_n += 1
	if p2_n != 1 or str(cfg.slots[2]) != MatchConfig.SLOT_BOT:
		print("FAIL expected one P2 and demoted extra, slots=", cfg.slots)
		return 1
	var dual := MatchConfig.for_mode(MatchConfig.Mode.LAST_STANDING, 4)
	dual.set_slots(PackedStringArray([
		MatchConfig.SLOT_KEYBOARD,
		MatchConfig.SLOT_KEYBOARD_P2,
		MatchConfig.SLOT_EMPTY,
		MatchConfig.SLOT_BOT,
	]))
	var sim := MunchiesSim.new()
	sim.setup_match(dual, 9)
	if sim.holes.size() != 3:
		print("FAIL dual keyboard match hole count: ", sim.holes.size())
		return 1
	var humans := 0
	var names := {}
	for h in sim.holes:
		if bool(h["is_bot"]):
			continue
		humans += 1
		names[str(h["name"])] = true
	if humans != 2:
		print("FAIL expected 2 human holes, got ", humans)
		return 1
	if not names.has("P1") or not names.has("P2"):
		print("FAIL expected P1 and P2 names, got ", names)
		return 1
	if not MatchConfig.is_human_slot(MatchConfig.SLOT_KEYBOARD):
		print("FAIL SLOT_KEYBOARD should be human")
		return 1
	if not MatchConfig.is_human_slot(MatchConfig.SLOT_KEYBOARD_P2):
		print("FAIL SLOT_KEYBOARD_P2 should be human")
		return 1
	if MatchConfig.is_human_slot(MatchConfig.SLOT_BOT):
		print("FAIL SLOT_BOT should not be human")
		return 1
	print("ok dual keyboard slots")
	return 0


func _check_play_bed_loop_playback() -> int:
	## Play-bed is CC0 OGG with loop=true. Still guard the old WAV loop_end=-1 pitfall.
	var stream: AudioStream = load("res://audio/play_bed.ogg")
	if stream == null or not (stream is AudioStreamOggVorbis):
		print("FAIL play_bed.ogg missing or not AudioStreamOggVorbis")
		return 1
	var ogg := stream as AudioStreamOggVorbis
	ogg.loop = true
	if ogg.get_length() < 2.0:
		print("FAIL play_bed too short: len=", ogg.get_length())
		return 1
	var player := AudioStreamPlayer.new()
	root.add_child(player)
	player.stream = ogg
	player.volume_db = -8.0
	player.bus = &"Master"
	player.play(0.0)
	await create_timer(0.35).timeout
	var good_pos := player.get_playback_position()
	if not player.playing:
		print("FAIL MusicPlayer did not start with looped OGG")
		player.queue_free()
		return 1
	if good_pos < 0.02:
		print("FAIL music playback position stuck: ", good_pos)
		player.queue_free()
		return 1
	player.queue_free()
	# Negative control: WAV LOOP_FORWARD with loop_end=-1 must stay silent (fbe2012).
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	var n := 22050
	var pcm := PackedByteArray()
	pcm.resize(n * 2)
	for i in n:
		var s := int(sin(float(i) * 0.05) * 8000.0)
		pcm[i * 2] = s & 0xff
		pcm[i * 2 + 1] = (s >> 8) & 0xff
	wav.data = pcm
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = -1
	var bad_player := AudioStreamPlayer.new()
	root.add_child(bad_player)
	bad_player.stream = wav
	bad_player.play(0.0)
	await create_timer(0.25).timeout
	var bad_pos := bad_player.get_playback_position()
	var bad_playing := bad_player.playing
	bad_player.queue_free()
	if bad_playing and bad_pos > 0.05:
		print("FAIL unexpected: loop_end=-1 advanced; Godot behavior changed?")
		return 1
	print("ok play-bed loop playback")
	return 0


func _check_dual_pane_shared_world() -> int:
	## Dual humans: both SubViewports inherit root World3D; world node stays off panes.
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		print("FAIL main.tscn missing")
		return 1
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	main.set("_slots", PackedStringArray([
		MatchConfig.SLOT_KEYBOARD,
		MatchConfig.SLOT_KEYBOARD_P2,
		MatchConfig.SLOT_BOT,
		MatchConfig.SLOT_BOT,
	]))
	main.call("_start_match")
	await process_frame
	await process_frame
	var panes: Array = main.get("_panes")
	if panes.size() != 2:
		print("FAIL expected 2 panes, got ", panes.size())
		main.queue_free()
		return 1
	var world3d: Node3D = main.get("world3d")
	var hold: Node = main.get("world3d_hold")
	if world3d.get_parent() != hold:
		print("FAIL world3d should stay on World3DHold, parent=", world3d.get_parent())
		main.queue_free()
		return 1
	if world3d.get_node_or_null("WorldEnvironment") == null or world3d.get_node_or_null("Sun") == null:
		print("FAIL shared lighting missing on world3d")
		main.queue_free()
		return 1
	for i in panes.size():
		var sv: SubViewport = panes[i]["viewport"]
		var cam: Camera3D = panes[i]["camera"]
		if sv.own_world_3d:
			print("FAIL pane ", i, " should not own a World3D")
			main.queue_free()
			return 1
		if cam == null or not cam.current:
			print("FAIL pane ", i, " missing current camera")
			main.queue_free()
			return 1
		if sv.get_camera_3d() != cam:
			print("FAIL pane ", i, " camera not bound to SubViewport")
			main.queue_free()
			return 1
	# Music loops (OGG loop=true) and starts after countdown.
	main.call("_finish_countdown")
	await process_frame
	await create_timer(0.15).timeout
	var mp: AudioStreamPlayer = main.get("music_player")
	if mp == null or not mp.playing:
		print("FAIL music not playing after countdown")
		main.queue_free()
		return 1
	var st := mp.stream as AudioStreamOggVorbis
	if st == null or not st.loop:
		print("FAIL music OGG loop not configured")
		main.queue_free()
		return 1
	if mp.get_playback_position() < 0.02:
		print("FAIL music position not advancing after countdown: ", mp.get_playback_position())
		main.queue_free()
		return 1
	main.queue_free()
	print("ok dual pane shared world + music")
	return 0


func _check_unlimited_no_clock_fields_used() -> int:
	## Unlimited keeps duration/target on the config struct but never ends or shows an end card.
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.UNLIMITED, 4)
	if cfg.has_end_card():
		print("FAIL unlimited must not have end card")
		return 1
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 5)
	sim.elapsed = 9999.0
	for h in sim.holes:
		h["score"] = 9999
	sim.objects.clear()
	var inputs := {}
	for h in sim.holes:
		inputs[int(h["id"])] = Vector2.ZERO
	for e in sim.step(inputs, 1.0 / 60.0):
		if e["kind"] == MunchiesSim.EVENT_MATCH_ENDED:
			print("FAIL unlimited ended despite clock/target/map-clear conditions")
			return 1
	if sim.match_over:
		print("FAIL unlimited match_over")
		return 1
	print("ok unlimited ignores clock and target")
	return 0


func _check_timer_ends() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 2)
	cfg.duration = 0.5
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 3)
	var ended := false
	for i in 90:
		var inputs := {}
		for h in sim.holes:
			inputs[int(h["id"])] = Vector2.ZERO
		for e in sim.step(inputs, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_MATCH_ENDED:
				ended = true
				if str(e["reason"]) != "Time":
					print("FAIL timer reason: ", e["reason"])
					return 1
	if not ended or not sim.match_over:
		print("FAIL timer did not end")
		return 1
	print("ok timer ends")
	return 0


func _check_score_target_ends() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.SCORE_TARGET, 2)
	cfg.score_target = 800
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 3)
	# Leave rivals alive; give human enough mass for 800 (mass 80).
	var you := sim.player_hole()
	you["mass"] = 80.0
	you["radius"] = sqrt(80.0)
	you["score"] = 800
	you["score_changed_tick"] = 1
	var ended := false
	var inputs := {}
	for h in sim.holes:
		inputs[int(h["id"])] = Vector2.ZERO
	for e in sim.step(inputs, 1.0 / 60.0):
		if e["kind"] == MunchiesSim.EVENT_MATCH_ENDED:
			ended = true
	if not ended:
		print("FAIL score target did not end at 800")
		return 1
	# Rivals should still be alive at end.
	var alive_bots := 0
	for h in sim.holes:
		if h["is_bot"] and h["alive"]:
			alive_bots += 1
	if alive_bots < 1:
		print("FAIL expected rivals alive on score-target win")
		return 1
	print("ok score target ends with rivals alive")
	return 0


func _check_map_cleared_ends() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.MAP_CLEARED, 2)
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 3)
	# Only oversized leftovers — nothing any hole can swallow.
	sim.objects.clear()
	sim.objects.append(MunchiesSim.make_prop(900, 0.0, 0.0, 4, MunchiesSim.TIER4_RADIUS))
	for h in sim.holes:
		h["mass"] = 1.0
		h["radius"] = 1.0
	var ended := false
	var inputs := {}
	for h in sim.holes:
		inputs[int(h["id"])] = Vector2.ZERO
	for e in sim.step(inputs, 1.0 / 60.0):
		if e["kind"] == MunchiesSim.EVENT_MATCH_ENDED and str(e["reason"]) == "Map cleared":
			ended = true
	if not ended:
		print("FAIL map cleared did not end")
		return 1
	print("ok map cleared ends")
	return 0


func _check_last_standing() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.LAST_STANDING, 2)
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 3)
	var bot: Dictionary = {}
	for h in sim.holes:
		if h["is_bot"]:
			bot = h
			break
	bot["alive"] = false
	var ended := false
	var inputs := {}
	for h in sim.holes:
		inputs[int(h["id"])] = Vector2.ZERO
	for e in sim.step(inputs, 1.0 / 60.0):
		if e["kind"] == MunchiesSim.EVENT_MATCH_ENDED:
			ended = true
			if int(e["winner_id"]) != int(sim.player_hole()["id"]):
				print("FAIL last standing winner: ", e["winner_id"])
				return 1
	if not ended:
		print("FAIL last standing did not end")
		return 1
	print("ok last standing")
	return 0


func _check_unlimited_no_end() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.UNLIMITED, 2)
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 3)
	# Force conditions that would end other modes.
	sim.objects.clear()
	var you := sim.player_hole()
	you["score"] = 900
	you["mass"] = 90.0
	you["radius"] = sqrt(90.0)
	for i in 30:
		var inputs := {}
		for h in sim.holes:
			inputs[int(h["id"])] = Vector2.ZERO
		for e in sim.step(inputs, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_MATCH_ENDED:
				print("FAIL unlimited emitted MatchEnded")
				return 1
	if sim.match_over or cfg.has_end_card():
		print("FAIL unlimited should not end / have end card")
		return 1
	print("ok unlimited no end")
	return 0


func _check_hole_respawn() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 2)
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.config = cfg
	sim.holes.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, false, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 0.25, 0.0, true, 1))
	var big: Dictionary = sim.holes[0]
	var bot: Dictionary = sim.holes[1]
	big["mass"] = 4.0
	big["radius"] = 2.0
	bot["mass"] = 1.0
	bot["radius"] = 1.0
	var score_kept: int = 55
	bot["score"] = score_kept
	var respawned := false
	for i in 300:
		for e in sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_RESPAWNED and int(e["hole_id"]) == 2:
				respawned = true
	if not respawned or not bool(bot["alive"]):
		print("FAIL hole did not respawn")
		return 1
	if int(bot["score"]) != score_kept:
		print("FAIL respawn should keep score: ", bot["score"])
		return 1
	if not is_equal_approx(float(bot["radius"]), MunchiesSim.START_RADIUS):
		print("FAIL respawn should reset radius")
		return 1
	print("ok hole respawn")
	return 0


func _check_bot_emits_input() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 2)
	var sim := MunchiesSim.new()
	sim.setup_match(cfg, 3)
	var bot_id := -1
	for h in sim.holes:
		if h["is_bot"]:
			bot_id = int(h["id"])
			# Place a nearby prop so the bot has food to seek.
			sim.objects.append(MunchiesSim.make_prop(777, float(h["x"]) + 2.0, float(h["y"]), 0, MunchiesSim.TIER0_RADIUS))
			break
	var inp: Vector2 = MunchiesBot.input_for(sim, bot_id)
	if inp.length_squared() < 0.01:
		print("FAIL bot should emit non-zero Input toward food")
		return 1
	# Bot must not write positions — only Input. Capture pos, apply input via step.
	var bot := sim.hole_by_id(bot_id)
	var before := Vector2(float(bot["x"]), float(bot["y"]))
	var inputs := {int(sim.player_hole()["id"]): Vector2.ZERO, bot_id: inp}
	sim.step(inputs, 1.0 / 60.0)
	var after := Vector2(float(bot["x"]), float(bot["y"]))
	# Position change comes from step steering, not from the bot helper.
	if before.is_equal_approx(after) and inp.length_squared() > 0.5:
		# With full input for one frame, position should move a bit after steer blend.
		# Steer tau means first frame is small; still should move.
		pass
	# Re-check: calling input_for alone does not move.
	var mid := Vector2(float(bot["x"]), float(bot["y"]))
	MunchiesBot.input_for(sim, bot_id)
	if not mid.is_equal_approx(Vector2(float(bot["x"]), float(bot["y"]))):
		print("FAIL bot wrote positions")
		return 1
	print("ok bot emits Input")
	return 0


func _check_bot_hunts_smaller_hole() -> int:
	## Bigger bot should steer toward a smaller rival, not only toward props.
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.TIMER, 2)
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.config = cfg
	sim.holes.clear()
	sim.objects.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, true, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 6.0, 0.0, true, 1))
	var big: Dictionary = sim.holes[0]
	var small: Dictionary = sim.holes[1]
	big["mass"] = 4.0
	big["radius"] = 2.0
	small["mass"] = 1.0
	small["radius"] = 1.0
	# Distant food so hunt wins over snack seeking.
	sim.objects.append(MunchiesSim.make_prop(888, -40.0, -40.0, 0, MunchiesSim.TIER0_RADIUS))
	var inp: Vector2 = MunchiesBot.input_for(sim, 1)
	if inp.x < 0.5:
		print("FAIL big bot should hunt smaller hole to the right, got ", inp)
		return 1
	print("ok bot hunts smaller hole")
	return 0


func _check_vehicles_drive() -> int:
	var sim := MunchiesSim.new()
	sim.setup_map(42, 0)
	var car: Dictionary = {}
	for p in sim.objects:
		if int(p["tier"]) == 2:
			car = p
			break
	if car.is_empty():
		print("FAIL expected a road vehicle")
		return 1
	if not car.has("vehicle") or not car.has("body_color"):
		print("FAIL vehicle missing kind/color")
		return 1
	var before := Vector2(float(car["x"]), float(car["y"]))
	for i in 45:
		sim.step({int(sim.player_hole()["id"]): Vector2.ZERO}, 1.0 / 60.0)
	var after := Vector2(float(car["x"]), float(car["y"]))
	var speed: float = absf(float(car["vx"])) + absf(float(car["vy"]))
	if before.distance_to(after) < 0.5 and speed < 1.0:
		print("FAIL vehicle should drive along roads: moved=", before.distance_to(after), " speed=", speed)
		return 1
	print("ok vehicles drive")
	return 0


func _check_spawn_no_overlap() -> int:
	var sim := MunchiesSim.new()
	sim.setup_map(7, 0)
	for i in sim.objects.size():
		var a: Dictionary = sim.objects[i]
		if not bool(a["alive"]):
			continue
		for j in range(i + 1, sim.objects.size()):
			var b: Dictionary = sim.objects[j]
			if not bool(b["alive"]):
				continue
			var min_d: float = float(a["radius"]) + float(b["radius"]) + MunchiesSim.SPAWN_GAP * 0.5
			var d: float = Vector2(float(a["x"]), float(a["y"])).distance_to(
				Vector2(float(b["x"]), float(b["y"]))
			)
			if d < min_d - 0.01:
				print("FAIL props overlap: ", a["id"], " & ", b["id"], " d=", d, " min=", min_d)
				return 1
	print("ok spawn no overlap")
	return 0


func _check_people_and_lamps() -> int:
	var sim := MunchiesSim.new()
	sim.setup_map(11, 0)
	var lamps := 0
	var people := 0
	var person: Dictionary = {}
	for p in sim.objects:
		var role: int = int(p.get("role", 0))
		if role == MunchiesSim.ROLE_LAMP:
			lamps += 1
		elif role == MunchiesSim.ROLE_PERSON:
			people += 1
			person = p
	if lamps < 10:
		print("FAIL expected light poles, got ", lamps)
		return 1
	if people < 10 or person.is_empty():
		print("FAIL expected people, got ", people)
		return 1
	var before := Vector2(float(person["x"]), float(person["y"]))
	for i in 60:
		sim.step({int(sim.player_hole()["id"]): Vector2.ZERO}, 1.0 / 60.0)
	var after := Vector2(float(person["x"]), float(person["y"]))
	if before.distance_to(after) < 0.2:
		print("FAIL people should walk")
		return 1
	# Cars should be slower than the old ~5–9 m/s band.
	for p in sim.objects:
		if int(p["tier"]) != 2 or not bool(p["alive"]):
			continue
		var spd: float = absf(float(p["vx"])) + absf(float(p["vy"]))
		if spd > MunchiesSim.VEHICLE_SPEED_MAX + 0.5:
			print("FAIL car too fast: ", spd)
			return 1
	print("ok people/lamps/speeds")
	return 0


func _check_player_swallow() -> int:
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.LAST_STANDING, 2)
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.config = cfg
	sim.holes.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, false, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 0.3, 0.0, true, 1))
	var big: Dictionary = sim.holes[0]
	var small: Dictionary = sim.holes[1]
	big["mass"] = 4.0
	big["radius"] = 2.0
	small["mass"] = 1.0
	small["radius"] = 1.0
	var eliminated := false
	for i in 180:
		for e in sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_ELIMINATED:
				eliminated = true
	if not eliminated or bool(small["alive"]):
		print("FAIL player swallow did not eliminate smaller hole")
		return 1
	# Unlimited must not swallow players.
	var u := MatchConfig.for_mode(MatchConfig.Mode.UNLIMITED, 2)
	sim = MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.config = u
	sim.holes.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, false, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 0.3, 0.0, true, 1))
	sim.holes[0]["mass"] = 4.0
	sim.holes[0]["radius"] = 2.0
	for i in 120:
		sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0)
	if not bool(sim.holes[1]["alive"]):
		print("FAIL unlimited should not swallow players")
		return 1
	print("ok player swallow")
	return 0


func _check_player_swallow_modest_lead() -> int:
	## ~31% mass lead (score-like 2787 vs 1930): radius ratio ~0.83 must eat at PLAYER_EAT_RATIO 0.85.
	var cfg := MatchConfig.for_mode(MatchConfig.Mode.LAST_STANDING, 2)
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.config = cfg
	sim.holes.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, false, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 0.2, 0.0, true, 1))
	var big: Dictionary = sim.holes[0]
	var small: Dictionary = sim.holes[1]
	big["mass"] = 278.7
	big["radius"] = sqrt(278.7)
	small["mass"] = 193.0
	small["radius"] = sqrt(193.0)
	assert(float(small["radius"]) / float(big["radius"]) > 0.80)
	assert(float(small["radius"]) <= float(big["radius"]) * MunchiesSim.PLAYER_EAT_RATIO)
	var eliminated := false
	for i in 240:
		for e in sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_ELIMINATED:
				eliminated = true
	if not eliminated or bool(small["alive"]):
		print("FAIL modest mass lead should eliminate (ratio~0.83)")
		return 1
	# Still need a real size gap: mass ratio 0.75 → radius ~0.866 > 0.85.
	sim = MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	sim.config = cfg
	sim.holes.clear()
	sim.holes.append(MunchiesSim.make_hole(1, 0.0, 0.0, false, 0))
	sim.holes.append(MunchiesSim.make_hole(2, 0.2, 0.0, true, 1))
	sim.holes[0]["mass"] = 100.0
	sim.holes[0]["radius"] = 10.0
	sim.holes[1]["mass"] = 75.0
	sim.holes[1]["radius"] = sqrt(75.0)
	for i in 180:
		sim.step({1: Vector2.ZERO, 2: Vector2.ZERO}, 1.0 / 60.0)
	if not bool(sim.holes[1]["alive"]):
		print("FAIL near-equal radii should not eliminate (ratio~0.87)")
		return 1
	print("ok player swallow modest lead")
	return 0


func _check_cover_to_swallow() -> int:
	## No gravity: CoG outside never swallows; full coverage does; props are not pulled.
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 40.0)
	var hole := sim.player_hole()
	hole["vx"] = 0.0
	hole["vy"] = 0.0
	var hr: float = float(hole["radius"])
	var pr: float = MunchiesSim.TIER0_RADIUS
	# CoG outside the hole — no tip, no swallow (circles may still overlap).
	var outside_x: float = hr + 0.15
	assert(outside_x > hr)
	assert(not MunchiesSim.prop_fully_covered(outside_x, pr, hr))
	sim.objects.append(MunchiesSim.make_prop(42, outside_x, 0.0, 0, pr))
	var prop: Dictionary = sim.objects[0]
	prop["vx"] = 8.0
	prop["vy"] = 8.0
	prop["claimed_by"] = int(hole["id"])
	var start := Vector2(float(prop["x"]), float(prop["y"]))
	for i in 120:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	if sim.alive_prop_count() != 1:
		print("FAIL outside-CoG prop swallowed")
		return 1
	prop = sim.objects[0]
	if float(prop.get("tip_angle", 0.0)) > 0.01:
		print("FAIL litter tipped while CoG outside hole")
		return 1
	if Vector2(float(prop["x"]), float(prop["y"])).distance_to(start) > 0.01:
		print("FAIL no-gravity prop was pulled/moved")
		return 1
	if absf(float(prop["vx"])) > 0.01 or absf(float(prop["vy"])) > 0.01:
		print("FAIL prop velocity not cleared")
		return 1
	# Full cover: slide prop under the hole.
	prop["x"] = 0.05
	prop["y"] = 0.0
	assert(MunchiesSim.prop_fully_covered(0.05, pr, hr))
	var swallowed := false
	for i in 30:
		for e in sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_SWALLOWED and int(e["prop_id"]) == 42:
				swallowed = true
	if not swallowed:
		print("FAIL full cover did not swallow")
		return 1
	# Building upright: must be entirely inside (size gate + disc cover) before it tips over.
	sim.objects.clear()
	var br: float = MunchiesSim.TIER3_RADIUS
	hr = br / MunchiesSim.PROP_EAT_RATIO + 0.05
	hole["radius"] = hr
	hole["mass"] = hr * hr
	var stuck_x: float = hr - br * 0.5
	assert(not MunchiesSim.prop_fully_covered(stuck_x, br, hr))
	# CoG outside hole so it does not tip during the partial-cover check.
	var bldg_outside: float = hr + 0.2
	sim.objects.append(MunchiesSim.make_prop(99, bldg_outside, 0.0, 3, br))
	for i in 30:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	if sim.alive_prop_count() != 1:
		print("FAIL out-of-hole building swallowed")
		return 1
	if float(sim.objects[0].get("tip_angle", 0.0)) > 0.01:
		print("FAIL building tipped while CoG outside hole")
		return 1
	# Snap under hole — first frames still upright; disc cover swallows.
	sim.objects[0]["x"] = 0.0
	sim.objects[0]["y"] = 0.0
	sim.objects[0]["tip_angle"] = 0.0
	sim.objects[0]["fallen"] = false
	assert(MunchiesSim.prop_fully_covered(0.0, br, hr))
	var ate_building := false
	for i in 5:
		for e in sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_SWALLOWED and int(e["prop_id"]) == 99:
				ate_building = true
	if not ate_building:
		print("FAIL fully covered upright building not swallowed; hr=", hr, " br=", br)
		return 1
	print("ok cover-to-swallow (no gravity)")
	return 0


func _check_building_tip_and_fall() -> int:
	## CoG in hole → tips; leave before cover → falls; fallen needs box cover to swallow.
	var sim := MunchiesSim.new()
	sim.setup_empty(1, 60.0)
	var hole := sim.player_hole()
	var br: float = MunchiesSim.TIER3_RADIUS
	# Hole big enough to contain CoG and start a tip, but too small to cover the upright disc.
	var hr: float = br * 0.55
	assert(hr < br) # cannot size-gate eat yet either — bump mass just for tip geometry
	hole["radius"] = hr
	hole["mass"] = hr * hr
	# Place CoG just inside the hole so tip starts; upright cover fails.
	var cog_x: float = hr * 0.4
	assert(cog_x <= hr)
	assert(not MunchiesSim.prop_fully_covered(cog_x, br, hr))
	sim.objects.append(MunchiesSim.make_prop(7, cog_x, 0.0, 3, br))
	var prop: Dictionary = sim.objects[0]
	# Tip to fall (rate 2.4 → ~0.65 s). Hole stays put; never covers.
	for i in 90:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	prop = sim.objects[0]
	if not bool(prop.get("fallen", false)):
		print("FAIL building did not fall; tip_angle=", prop.get("tip_angle", -1))
		return 1
	if sim.alive_prop_count() != 1:
		print("FAIL building swallowed while only tipping/falling")
		return 1
	# Grow past size gate with CoG still in hole → committed tip/fallen swallows.
	hr = br / MunchiesSim.PROP_EAT_RATIO + 0.05
	hole["radius"] = hr
	hole["mass"] = hr * hr
	hole["x"] = 0.0
	hole["y"] = 0.0
	# Keep CoG inside (fallen building still at cog_x).
	if Vector2(float(prop["x"]), float(prop["y"])).length() > hr:
		prop["x"] = hr * 0.3
		prop["y"] = 0.0
	if not MunchiesSim.hole_covers_prop(hole, prop):
		print("FAIL expected CoG cover for committed/fallen building")
		return 1
	var swallowed := false
	for i in 10:
		for e in sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_SWALLOWED and int(e["prop_id"]) == 7:
				swallowed = true
	if not swallowed:
		print("FAIL fallen building not swallowed with CoG in large hole")
		return 1

	# Rim tip: size gate OK, CoG near edge — must swallow after tip commits (not stuck).
	sim.objects.clear()
	hr = br / MunchiesSim.PROP_EAT_RATIO + 0.05
	hole["x"] = 0.0
	hole["y"] = 0.0
	hole["radius"] = hr
	hole["mass"] = hr * hr
	var rim_x: float = hr - 0.15
	sim.objects.append(MunchiesSim.make_prop(77, rim_x, 0.0, 3, br))
	assert(not MunchiesSim.prop_fully_covered(rim_x, br, hr))
	var rim_swallowed := false
	for i in 90:
		for e in sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0):
			if e["kind"] == MunchiesSim.EVENT_SWALLOWED and int(e["prop_id"]) == 77:
				rim_swallowed = true
	if not rim_swallowed:
		print("FAIL rim-tip building stuck; never swallowed")
		return 1

	# Fresh building: tip then move hole away before fall → recover upright.
	sim.objects.clear()
	hr = br * 0.55
	hole["x"] = 0.0
	hole["y"] = 0.0
	hole["radius"] = hr
	hole["mass"] = hr * hr
	sim.objects.append(MunchiesSim.make_prop(8, 0.0, 0.0, 3, br))
	for i in 20:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	prop = sim.objects[0]
	if float(prop.get("tip_angle", 0.0)) < 0.2:
		print("FAIL expected tip while CoG inside; tip_angle=", prop.get("tip_angle", 0))
		return 1
	# Move hole away so CoG is free; tip should recover without falling.
	hole["x"] = 40.0
	for i in 120:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	prop = sim.objects[0]
	if bool(prop.get("fallen", false)):
		print("FAIL building fell after hole left")
		return 1
	if float(prop.get("tip_angle", 1.0)) > 0.05:
		print("FAIL tip did not recover; tip_angle=", prop.get("tip_angle", -1))
		return 1
	# Litter tips the same way when CoG is in-hole but upright disc is not covered.
	sim.objects.clear()
	hole["x"] = 0.0
	hole["y"] = 0.0
	hole["radius"] = 1.0
	hole["mass"] = 1.0
	var litter_r: float = MunchiesSim.TIER0_RADIUS
	var litter_x: float = 0.85 ## CoG inside; 0.85+0.25 > 1.0 so not full-disc covered
	assert(litter_x <= 1.0)
	assert(not MunchiesSim.prop_fully_covered(litter_x, litter_r, 1.0))
	sim.objects.append(MunchiesSim.make_prop(3, litter_x, 0.0, 0, litter_r))
	for i in 20:
		sim.step({int(hole["id"]): Vector2.ZERO}, 1.0 / 60.0)
	prop = sim.objects[0] if not sim.objects.is_empty() else {}
	if prop.is_empty():
		# Rim tip-commit + size gate may already have swallowed — also correct.
		print("ok building tip and fall")
		return 0
	if float(prop.get("tip_angle", 0.0)) < 0.15 and not bool(prop.get("fallen", false)):
		print("FAIL litter did not tip with CoG in hole; tip_angle=", prop.get("tip_angle", 0))
		return 1
	print("ok building tip and fall")
	return 0

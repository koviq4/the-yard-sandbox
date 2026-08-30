extends Node

## Autoload. Turns the game into something a critic can drive and photograph.
##
##   tools/bin/play.sh                       -> just play it
##   tools/bin/scenario.sh cart_drives       -> run tests/scenarios/cart_drives.gd,
##                                              write progress/results/cart_drives.json,
##                                              exit 0 on all-pass / 1 on any fail
##
## Extra flags (after --): --scenario=NAME  --shot-only  --timeout=SECONDS
##                         --perf=SECONDS   --seed=N

const RESULT_DIR := "res://progress/results/"

var scenario_name: String = ""
var timeout_s: float = 240.0
var perf_s: float = 0.0
var _frame_times: Array[float] = []
var _perf_active := false
var _started := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--scenario="):
			scenario_name = a.substr(11)
		elif a.begins_with("--timeout="):
			timeout_s = float(a.substr(10))
		elif a.begins_with("--perf="):
			perf_s = float(a.substr(7))
		elif a.begins_with("--seed="):
			seed(int(a.substr(7)))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RESULT_DIR))
	if scenario_name != "":
		# Let the game boot fully before the scenario starts driving it.
		await get_tree().process_frame
		await get_tree().process_frame
		_run_scenario.call_deferred()
	if perf_s > 0.0:
		_perf_active = true
		_collect_perf.call_deferred()

func _process(delta: float) -> void:
	if _perf_active:
		_frame_times.append(delta * 1000.0)

func _collect_perf() -> void:
	await get_tree().create_timer(perf_s).timeout
	_perf_active = false
	_write_perf()

func _write_perf() -> void:
	if _frame_times.is_empty():
		return
	var sorted := _frame_times.duplicate()
	sorted.sort()
	# Drop the first second of frames - startup spikes are not gameplay cost.
	var warm := sorted.slice(mini(60, sorted.size() - 1))
	if warm.is_empty():
		warm = sorted
	var total := 0.0
	for t in warm:
		total += t
	var data := {
		"samples": warm.size(),
		"avg_ms": total / warm.size(),
		"p50_ms": warm[warm.size() / 2],
		"p95_ms": warm[mini(warm.size() - 1, int(warm.size() * 0.95))],
		"max_ms": warm[warm.size() - 1],
		"avg_fps": 1000.0 / (total / warm.size()),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"video_mem_mb": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
	}
	var f := FileAccess.open(RESULT_DIR + "perf.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	print("[PERF] avg=%.2fms p95=%.2fms fps=%.1f draws=%d" % [data.avg_ms, data.p95_ms, data.avg_fps, data.draw_calls])

func _run_scenario() -> void:
	if _started:
		return
	_started = true
	var path := "res://tests/scenarios/%s.gd" % scenario_name
	if not ResourceLoader.exists(path):
		push_error("no such scenario: " + path)
		_finish({"scenario": scenario_name, "error": "missing scenario script " + path, "checks": []}, 2)
		return
	var script: GDScript = load(path)
	# A SCENARIO THAT DOES NOT PARSE MUST FAIL IN ONE LINE, NOT EAT THE WALL
	# CLOCK. `load()` on a broken GDScript returns a script whose `new()` returns
	# null, and every line after that is a silent no-op — nothing calls
	# `_finish()`, no result file is written, and `scenario.sh` sits there until
	# it hard-kills Godot several minutes later with no clue why. NOTES.md
	# records that costing a ten-minute mystery once already. It is one branch.
	if script == null or not script.can_instantiate():
		_finish({"scenario": scenario_name,
				"error": "scenario script failed to load (parse error?): " + path,
				"checks": []}, 3)
		return
	var inst = script.new()
	if inst == null:
		_finish({"scenario": scenario_name,
				"error": "scenario script could not be instanced: " + path,
				"checks": []}, 3)
		return
	inst.setup(get_tree(), scenario_name)

	# THE YARD'S FURNITURE IS OPT-IN FOR A SCENARIO — see `Scenario`'s
	# `keeps_yard_clutter`. Cleared here, in the ONE place every scenario passes
	# through, rather than in five base classes that would each have to remember.
	if not bool(inst.keeps_yard_clutter):
		var cleared := YardClutter.clear(get_tree())
		if cleared > 0:
			print("[Harness] cleared %d pieces of yard clutter for this scenario" % cleared)
		# queue_free() lands at the END of a frame, and a scenario that counts
		# props on its first line must not see them.
		await get_tree().process_frame
		await get_tree().process_frame

	# Watchdog: a scenario that hangs must not wedge the machine.
	var watchdog := get_tree().create_timer(timeout_s)
	watchdog.timeout.connect(func():
		if is_instance_valid(self) and _started:
			push_error("scenario timed out after %ss" % timeout_s)
			_finish({
				"scenario": scenario_name, "error": "TIMEOUT after %ss" % timeout_s,
				"checks": inst.checks, "shots": inst.shots, "notes": inst.notes,
			}, 3))

	var err_msgs: Array = []
	await inst.run()

	var failed := 0
	for c in inst.checks:
		if not c.ok:
			failed += 1
	_finish({
		"scenario": scenario_name,
		"checks": inst.checks,
		"shots": inst.shots,
		"notes": inst.notes,
		"passed": inst.checks.size() - failed,
		"failed": failed,
		"errors": err_msgs,
	}, 1 if failed > 0 else 0)

func _finish(data: Dictionary, code: int) -> void:
	if perf_s > 0.0:
		_perf_active = false
		_write_perf()
	var f := FileAccess.open(RESULT_DIR + scenario_name + ".json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "  "))
		f.close()
	print("[RESULT] %s passed=%s failed=%s" % [data.get("scenario", "?"), data.get("passed", 0), data.get("failed", "?")])
	print("[HARNESS_DONE] exit=%d" % code)
	await get_tree().process_frame
	get_tree().quit(code)

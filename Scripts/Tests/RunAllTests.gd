extends Node

# ── RunAllTests ───────────────────────────────────────────────────────────────
# Headless entry point for the test suite. Runs each button-driven test script
# without its button, prints its output as plain text, and exits with code 1 if
# any test fails (0 when all pass).
#
#   godot --headless --path . res://Scenes/Test/RunAllTests.tscn
#   godot --headless --path . res://Scenes/Test/RunAllTests.tscn -- --only RulesTest,RunTest
#
# Each test script expects the node layout of its scene
# (VBoxContainer/RunButton + VBoxContainer/OutputLabel) and reports through
# _pass_count / _fail_count (and optionally _known_fail_count) after awaiting
# _on_run_pressed(). This runner builds
# that layout itself instead of loading the .tscn files.
#
# Not included: CardViewTest (visual check only) and DataLayerTest (fetches from
# NetrunnerDB on a button press).

const SUITES: Array[String] = [
	"res://Scripts/Tests/RulesTest.gd",
	"res://Scripts/Tests/AbilityInterpreterTest.gd",
	"res://Scripts/Tests/AbilityTest.gd",
	"res://Scripts/Tests/RunTest.gd",
	"res://Scripts/Tests/InstallOnIceTest.gd",
	"res://Scripts/Tests/CorpAITest.gd",
	"res://Scripts/Tests/TurnManagerTest.gd",
	"res://Scripts/Tests/GameContextTest.gd",
]


func _ready() -> void:
	var only: Array = []
	var args: Array = OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--only" and i + 1 < args.size():
			only = (args[i + 1] as String).split(",", false)

	await _ensure_card_data()

	var total_pass := 0
	var total_fail := 0
	var total_known := 0
	var broken: Array[String] = []
	var summary: Array[String] = []

	for path in SUITES:
		var suite_name := path.get_file().get_basename()
		if not only.is_empty() and not only.has(suite_name):
			continue
		print("\n=== %s ===" % suite_name)
		var t0 := Time.get_ticks_msec()
		var result: Dictionary = await _run_suite(path)
		var secs := (Time.get_ticks_msec() - t0) / 1000.0
		if not result.ok:
			broken.append(suite_name)
			summary.append("  %-24s  DID NOT RUN (%s)" % [suite_name, result.error])
			continue
		total_pass += result.passed
		total_fail += result.failed
		total_known += result.known
		var known_note := ("  %d known" % result.known) if result.known > 0 else ""
		summary.append("  %-24s  %3d passed  %3d failed%s  (%.1fs)"
				% [suite_name, result.passed, result.failed, known_note, secs])

	print("\n=== Summary ===")
	for line in summary:
		print(line)
	print("  TOTAL: %d passed, %d failed, %d known failures, %d suites did not run"
			% [total_pass, total_fail, total_known, broken.size()])

	# Any effect or condition type that reached a dispatcher's fallback arm while the
	# suites ran is a failure: it means a card did nothing where it should have acted.
	var unknown: Dictionary = AbilityInterpreter.unknown_types
	if not unknown.is_empty():
		print("  UNKNOWN TYPES hit during the run (each fails the suite):")
		var unknown_keys: Array = unknown.keys()
		unknown_keys.sort()
		for key in unknown_keys:
			print("    %s  (%d times)" % [key, unknown[key]])

	get_tree().quit(1 if total_fail > 0 or not broken.is_empty() or not unknown.is_empty() else 0)


# Builds the node layout a test script expects, runs it, and collects its counts.
func _run_suite(path: String) -> Dictionary:
	var script: Script = load(path)
	if script == null:
		return {"ok": false, "error": "script failed to load"}

	var root := Control.new()
	root.name = path.get_file().get_basename()
	var box := VBoxContainer.new()
	box.name = "VBoxContainer"
	var button := Button.new()
	button.name = "RunButton"
	var label := RichTextLabel.new()
	label.name = "OutputLabel"
	label.bbcode_enabled = true
	box.add_child(button)
	box.add_child(label)
	root.add_child(box)
	root.set_script(script)
	add_child(root)

	if not root.has_method("_on_run_pressed"):
		root.queue_free()
		return {"ok": false, "error": "no _on_run_pressed()"}

	await root._on_run_pressed()
	print(label.get_parsed_text())
	var result := {
		"ok": true,
		"passed": int(root.get("_pass_count")),
		"failed": int(root.get("_fail_count")),
		# Optional: suites may track checks the AI is known to fail (not counted as failures).
		"known": int(root.get("_known_fail_count")) if "_known_fail_count" in root else 0,
	}
	root.queue_free()
	await get_tree().process_frame
	return result


# Some suites read real cards from CardRegistry. On a fresh clone there is no
# cache under user://, so fetch it once from NetrunnerDB.
func _ensure_card_data() -> void:
	if CardRegistry.is_loaded:
		return
	print("RunAllTests: no card cache, fetching card data from NetrunnerDB...")
	var importer := CardImporter.new()
	var result: Dictionary = await importer.fetch_and_cache()
	if result.get("success", false):
		CardRegistry.reload()
	else:
		push_warning("RunAllTests: card fetch failed (%s); suites that need real cards will fail"
				% result.get("error", "unknown error"))

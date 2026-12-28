extends Control

# ── RulesTest ─────────────────────────────────────────────────────────────────
# Core game rules: win and loss conditions.
#   1. An empty grip at the Runner's turn is not a loss
#   2. A whole Runner turn played from an empty grip
#   3. Damage greater than the grip flatlines the Runner
#   4. Damage equal to the grip does not
#
# Runs headless through RunAllTests, or from its own scene with the button
# (RunButton + OutputLabel in VBoxContainer).

@onready var output_label: RichTextLabel = $VBoxContainer/OutputLabel
@onready var run_button:   Button        = $VBoxContainer/RunButton

var _ability_registry: AbilityRegistry
var _pass_count: int = 0
var _fail_count: int = 0


func _ready() -> void:
	run_button.pressed.connect(_on_run_pressed)


func _on_run_pressed() -> void:
	output_label.clear()
	_pass_count = 0
	_fail_count = 0

	_ability_registry = AbilityRegistry.new()
	if not _ability_registry.load_from_file("res://Data/abilities.json"):
		_log("[color=red]Failed to load abilities.json[/color]")
		_fail_count += 1
		return

	_log("[b]── Rules Tests: win and loss ──[/b]\n")

	await _test_empty_grip_is_not_a_loss()
	await _test_runner_plays_turn_from_empty_grip()
	await _test_damage_exceeding_grip_flatlines()
	await _test_damage_equal_to_grip_does_not_flatline()

	_log("")
	_log("[b]Results: %d passed, %d failed[/b]" % [_pass_count, _fail_count])


# ── Tests ─────────────────────────────────────────────────────────────────────

func _test_empty_grip_is_not_a_loss() -> void:
	_log("[b]Test 1[/b] — Empty grip on the Runner's turn: game continues")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.active_player = "runner"
	ctx.runner_hand.clear()

	tm._check_win_conditions()

	_expect_eq("game_over", ctx.game_over, false)
	_log("")


func _test_runner_plays_turn_from_empty_grip() -> void:
	_log("[b]Test 2[/b] — Runner with an empty grip plays a full turn")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.runner_hand.clear()
	ctx.runner_credits = 0
	ctx.runner_decision_maker = _StubRunnerGainCredits.new()

	await tm._runner_turn()

	_expect_eq("game_over", ctx.game_over, false)
	_expect_eq("runner_credits after 4 clicks", ctx.runner_credits, 4)
	_log("")


func _test_damage_exceeding_grip_flatlines() -> void:
	_log("[b]Test 3[/b] — 2 net damage against a 1-card grip: flatline")
	var ctx := _make_ctx()
	_fill_grip(ctx, 1)

	await tm_interpreter(ctx)._deal_damage("net", 2, ctx)

	_expect_eq("game_over", ctx.game_over, true)
	_expect_eq("winner", ctx.winner, "corp")
	_log("")


func _test_damage_equal_to_grip_does_not_flatline() -> void:
	_log("[b]Test 4[/b] — Damage equal to the grip: no flatline, game continues")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	_fill_grip(ctx, 3)

	await tm.interpreter._deal_damage("net", 3, ctx)

	_expect_eq("game_over after damage", ctx.game_over, false)
	_expect_eq("grip size", ctx.runner_hand.size(), 0)
	ctx.active_player = "runner"
	tm._check_win_conditions()
	_expect_eq("game_over after win check", ctx.game_over, false)
	_log("")


# ── Helpers ───────────────────────────────────────────────────────────────────

func _make_ctx() -> GameContext:
	var ctx := GameContext.new()
	ctx.corp_credits   = 5
	ctx.runner_credits = 5
	ctx.servers["hq"]       = Server.make("hq")
	ctx.servers["rd"]       = Server.make("rd")
	ctx.servers["archives"] = Server.make("archives")
	return ctx


func tm_interpreter(ctx: GameContext) -> AbilityInterpreter:
	return TurnManager.new(ctx, _ability_registry).interpreter


func _fill_grip(ctx: GameContext, n: int) -> void:
	ctx.runner_hand.clear()
	for i in n:
		var r := CardRecord.new()
		r.id        = "filler_%d" % i
		r.title     = "Filler %d" % i
		r.card_type = "event"
		r.side      = "runner"
		ctx.runner_hand.append({"card_id": r.id, "card_record": r})


func _expect_eq(label: String, actual: Variant, expected: Variant) -> void:
	if actual == expected:
		_log("  [color=green]PASS[/color] %s = %s" % [label, str(actual)])
		_pass_count += 1
	else:
		_log("  [color=red]FAIL[/color] %s: expected %s, got %s" % [label, str(expected), str(actual)])
		_fail_count += 1


func _log(text: String) -> void:
	output_label.append_text(text + "\n")


# ── Stubs ─────────────────────────────────────────────────────────────────────

class _StubRunnerGainCredits:
	func choose_action(_ctx: GameContext) -> GameAction:
		return GameAction.gain_credits()

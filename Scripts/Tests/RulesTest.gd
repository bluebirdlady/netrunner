extends Control

# ── RulesTest ─────────────────────────────────────────────────────────────────
# Core game rules: win and loss conditions.
#   1. An empty grip at the Runner's turn is not a loss
#   2. A whole Runner turn played from an empty grip
#   3. Damage greater than the grip flatlines the Runner
#   4. Damage equal to the grip does not
#   5. Issuaq wins at its lowered threshold through a card that scores from HQ
#   6. Both sides reaching a winning score together is a draw (rule 1.7.1a)
#   7. The Runner's threshold follows the game's threshold (6 in starter games)
#   8. Once the game has ended, a later score check cannot change the result
#   9. A steal that reaches the threshold wins before Thule's damage flatlines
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
	await _test_issuaq_wins_at_lowered_threshold_via_card()
	_test_simultaneous_threshold_is_draw()
	_test_runner_threshold_follows_game_threshold()
	_test_first_game_end_stands()
	await _test_steal_win_beats_thule_flatline()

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


func _test_issuaq_wins_at_lowered_threshold_via_card() -> void:
	_log("[b]Test 5[/b] — Issuaq with 2 power counters (needs 5) scores from HQ to 5 points")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	var issuaq := CardRecord.new()
	issuaq.id = "issuaq_adaptics_sustaining_diversity"
	ctx.corp_identity = issuaq
	ctx.corp_identity_counters["power"] = 2
	ctx.corp_score_area.append(_agenda("scored_a", 2))
	ctx.corp_score_area.append(_agenda("scored_b", 2))
	var one_pointer := _agenda("hq_agenda", 1)
	ctx.corp_hand.append({"card_id": one_pointer.id, "card_record": one_pointer})

	await tm.interpreter.execute_trigger({"effects": [{"type": "score_agenda_from_hq_direct",
		"params": {"max_points": 1, "optional": false}}]}, ctx)

	_expect_eq("corp_points_to_win", ctx.corp_points_to_win(), 5)
	_expect_eq("corp points", ctx.corp_agenda_points(), 5)
	_expect_eq("game_over", ctx.game_over, true)
	_expect_eq("winner", ctx.winner, "corp")
	_log("")


func _test_simultaneous_threshold_is_draw() -> void:
	_log("[b]Test 6[/b] — Corp and Runner both at 7: draw, signalled once")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.corp_score_area.append(_agenda("corp_7", 7))
	ctx.runner_score_area.append(_agenda("runner_7", 7))
	var signals: Array = []
	tm.game_over.connect(func(w: String, _r: String) -> void: signals.append(w))

	tm._check_win_conditions()
	tm._check_win_conditions()

	_expect_eq("game_over", ctx.game_over, true)
	_expect_eq("winner", ctx.winner, "draw")
	_expect_eq("game_over signals", signals, ["draw"])
	_log("")


func _test_runner_threshold_follows_game_threshold() -> void:
	_log("[b]Test 7[/b] — 6-point game: the Runner wins at 6, not before")
	var ctx := _make_ctx()
	ctx.agenda_points_to_win = 6
	ctx.runner_score_area.append(_agenda("runner_5", 5))
	_expect_eq("check_win at 5", ctx.check_win(), false)
	ctx.runner_score_area.append(_agenda("runner_1", 1))
	_expect_eq("check_win at 6", ctx.check_win(), true)
	_expect_eq("winner", ctx.winner, "runner")
	_log("")


func _test_first_game_end_stands() -> void:
	_log("[b]Test 8[/b] — Runner flatlined, then a score check sees 7 Runner points")
	var ctx := _make_ctx()
	ctx.end_game("corp", "flatlined")
	ctx.runner_score_area.append(_agenda("runner_7", 7))
	ctx.check_win()
	_expect_eq("winner", ctx.winner, "corp")
	_expect_eq("win_reason", ctx.win_reason, "flatlined")
	_log("")


func _test_steal_win_beats_thule_flatline() -> void:
	_log("[b]Test 9[/b] — Thule Subsea: Runner at 5 steals a 2-pointer with an empty grip")
	var ctx := _make_ctx()
	var thule := CardRecord.new()
	thule.id = "thule_subsea_safety_below"
	ctx.corp_identity = thule
	ctx.runner_clicks = 0          # cannot pay to prevent Thule's core damage
	ctx.runner_hand.clear()        # so the damage would flatline
	ctx.runner_score_area.append(_agenda("runner_5", 5))
	var machine := RunStateMachine.new(ctx, _ability_registry)

	await machine._steal_agenda(_agenda("stolen_2", 2))

	_expect_eq("runner points", ctx.runner_agenda_points(), 7)
	_expect_eq("winner", ctx.winner, "runner")
	_log("")


# ── Helpers ───────────────────────────────────────────────────────────────────

func _make_ctx() -> GameContext:
	var ctx := GameContext.new()
	ctx.corp_credits   = 5
	ctx.runner_credits = 5
	ctx.servers["hq"]       = Server.make("hq")
	ctx.servers["rd"]       = Server.make("rd")
	ctx.servers["archives"] = Server.make("archives")
	ctx.set_meta("ability_registry", _ability_registry)   # as Main.gd does
	return ctx


func tm_interpreter(ctx: GameContext) -> AbilityInterpreter:
	return TurnManager.new(ctx, _ability_registry).interpreter


func _agenda(id: String, points: int) -> CardRecord:
	var r := CardRecord.new()
	r.id            = id
	r.title         = id
	r.card_type     = "agenda"
	r.side          = "corp"
	r.agenda_points = points
	return r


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

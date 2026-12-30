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
#  10. A card effect that makes the Corp draw from an empty R&D: the Runner wins
#  11. Drawing 2 from a 1-card R&D draws 1, then the Corp loses
#  12. The Corp's mandatory draw from an empty R&D ends the game, signalled once
#  13. Runner draws from an empty stack: nothing happens, no loss
#  14. A game ended by an effect outside a win check is still signalled by run_game
#  15. Core damage to max hand size -1 mid-turn: the game goes on (rule 1.7.2b)
#  16. Max hand size -1 at the Runner's discard step: flatlined after the turn's actions
#  17. Max hand size raised back to 0 before the discard step: no flatline
#  18. Corp draw phase order (rule 5.6.1): rez window, turn-start triggers, mandatory draw
#  19. A game that ends in a turn-start trigger runs nothing after it
#  20. The Runner AI's mode choice is an index: it takes an optional draw (plan step 3.5b)
#  21. choose_card_from_hand takes (cards, ctx, opts) everywhere (plan step 3.5c)
#  22. The same seed gives the same shuffles and random picks (plan step 2.1)
#  23. A simulation clone doesn't advance the game's rng, and clones get distinct seeds
#  24. Instance ids are unique, so two copies of a card both register listeners (plan 2.2)
#  25. Instance ids repeat after reset_instance_ids(), so a seeded game replays its ids
#  26. clone_for_sim copies every GameContext variable not in CLONE_SKIP (plan step 2.3)
#  27. Card references in a clone point at the clone's cards; real-game metas stay behind
#  28. InstalledCard.clone copies every variable (installed_turn, is_facedown, metas)
#  29. Every way a game ends records a machine-readable win_category (plan step 2.4)
#  30. Big Deal scores through the shared path: points count, event fires (plan step 3.1)
#  31. A Big Deal score that reaches 7 wins the game
#  32. Regenesis adds a facedown agenda from Archives to the score area: not a score (1.17.3e)
#  33. Kingmaking adds a 1-point agenda from HQ: not a score
#  34. Backroom Machinations adds itself as a 1-point agenda: not a score (1.17.3f)
#  35. Tree Line's counters score an agenda through score_if_able; counters return (1.17.5)
#  36. Flood the Market scores through score_if_able and respects Digital Rights Management
#  37. Every abilities.json key matches a card id or a flip face (plan step 3.2)
#  38. Tāo Salonga swaps ice when an agenda is scored or stolen, not on a successful run
#  39. Loup: first breach trash each turn gives 1 credit and 1 card; any breach trash sets the flag
#  40. Zahya: once per turn, 1 credit per access on HQ or R&D; Archives and empty breaches don't use it
#  41. M.I.C. has its third subroutine, End the run
#  42. Every effect/condition/modifier type and ability key has a handler, apart from the
#      known gaps below, which must shrink as plan step 3.3 proceeds (no stale entries)
#  43. An unknown effect or condition type is recorded, so the headless runner fails on it
#  44. Stavka, SDS Drone Deployment and Lycian: the Corp chooses the program to trash;
#      Lycian's barrier subroutine ends the run
#  45. SDS Drone Deployment: stealing costs 1 installed program; none installed, no steal
#  46. Pinhole Threading: substitute access to another server's root; agendas protected
#  47. Keiko, Marrow and Rotary give their MU bonus
#  48. Encounter abilities: the engine decides availability (Malandragem, Physarum Entangler,
#      Arruaceiras Crew), and using one runs through the normal effect dispatcher
#  49. A bypass used during the encounter stops that ice's subroutines (full run)
#  50. Thunderbolt Armaments: AP/destroyer ice rezzed during a run gets +1 strength and an
#      added subroutine for the run; the subroutine ends the run unless the Runner trashes
#  51. Breakers: power counters give strength only with strength_per_counter (Revolver,
#      Hyperbaric); Begemot, Revolver and Cat's Cradle break and boost
#  52. Ansel 2.0: lose [click][click] to break up to 2 subroutines
#  53. Vasilisa, Mestnichestvo and Backstitching register their encounter abilities;
#      Wake Implant spends counters for extra R&D accesses
#  54. "When your turn begins" Corp cards fire (Refuge Campaign, Bladderwort, Ubiquitous Vig,
#      Envelopment)
#  55. Lethe: a tag when bypassed or fully broken; its two subroutines
#  56. Let Them Dream: worth 1 less to the Runner; its search on score
#  57. Expendable actions: Tocsin's search and Eminent Domain's discounted install
#  58. Nuvem SA: look at and trash the top of R&D; 2 credits only the first time each Corp turn
#  59. Cohort Guidance Program and The Holo Man place advancement counters
#  60. Misc 3.3c: Environmental Testing counts hardware, Distributed Tracing costs a click, and
#      choice effects keep their settings under params
#  61. Trickster Taka: hosted credits on turn start and steal; take a tag or trash at 3
#  62. Marrow, Avgustina and Svyatogor fire while installed (self_is_installed)
#  63. Click-action conditions are enforced (Remastered Edition, The Wizard's Chest); the
#      Wizard's Chest finds 2 cards of a type and installs 1 free
#  64. Prepaid VoicePAD pays for events; Keiko on a companion install; Debbie's credits
#  65. The Corp's discard finishes before the discard step ends, even when the choice waits
#      (a human Corp); an effect keeps its event data after announcing a nested event
#  66. Every signal a script emits on itself is declared; TurnManager forwards the
#      interpreter's state-change signals
#  67. The coverage CSVs match the coverage auditor's output (rules and AI columns)
#  68. System Gateway cards do what their printed text says (plan step 3.7a)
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
	await _test_effect_draw_from_empty_rd_loses()
	await _test_draw_two_from_one_card_rd()
	_test_mandatory_draw_from_empty_rd()
	await _test_runner_draw_from_empty_stack()
	await _test_run_game_signals_effect_ending()
	await _test_core_damage_below_zero_not_immediate()
	await _test_hand_size_flatline_at_discard_step()
	await _test_hand_size_raised_before_discard()
	await _test_corp_draw_phase_order()
	await _test_turn_start_ending_stops_turn()
	await _test_runner_ai_takes_optional_draw()
	await _test_choose_card_from_hand_with_opts()
	_test_seed_replays_randomness()
	_test_sim_clone_leaves_game_rng_alone()
	_test_instance_ids_unique()
	_test_instance_ids_replay()
	_test_clone_copies_every_field()
	_test_clone_remaps_card_references()
	_test_installed_card_clone_complete()
	await _test_win_categories()
	await _test_big_deal_scores()
	await _test_big_deal_score_wins()
	await _test_regenesis_scores_from_archives()
	await _test_kingmaking_adds_from_hq()
	await _test_backroom_machinations_adds_itself()
	await _test_tree_line_scores_via_score_if_able()
	await _test_flood_the_market_respects_drm()
	_test_ability_keys_match_cards()
	await _test_tao_swaps_on_score_or_steal()
	await _test_loup_first_trash()
	await _test_zahya_per_access()
	_test_mic_has_etr()
	_test_no_unhandled_types()
	await _test_unknown_types_recorded()
	await _test_corp_chooses_program_to_trash()
	await _test_sds_steal_costs_program()
	await _test_pinhole_threading()
	_test_console_mu_bonus()
	await _test_encounter_ability_availability()
	await _test_mid_encounter_bypass_stops_subs()
	await _test_thunderbolt_armaments()
	_test_breaker_counters_and_blocks()
	await _test_ansel_two_click_break()
	await _test_encounter_keys_and_wake_implant()
	await _test_corp_turn_start_cards()
	await _test_lethe()
	await _test_let_them_dream()
	await _test_expendable_tocsin_and_eminent_domain()
	await _test_nuvem_sa()
	await _test_cohort_and_holo_man()
	await _test_misc_3_3c()
	await _test_trickster_taka()
	await _test_self_is_installed_cards()
	await _test_click_action_conditions_and_wizards_chest()
	await _test_voicepad_keiko_debbie()
	await _test_corp_discard_is_awaited()
	_test_emitted_signals_are_declared()
	_test_coverage_csvs_current()
	await _test_system_gateway_card_text()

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


func _test_effect_draw_from_empty_rd_loses() -> void:
	_log("[b]Test 10[/b] — Card effect: Corp draws 1 from an empty R&D")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.corp_deck.clear()

	await tm.interpreter.execute_trigger({"effects": [{"type": "draw_cards",
		"params": {"subject": "corp", "amount": 1}}]}, ctx)

	_expect_eq("game_over", ctx.game_over, true)
	_expect_eq("winner", ctx.winner, "runner")
	_expect_eq("win_reason mentions R&D", "empty R&D" in ctx.win_reason, true)
	_log("")


func _test_draw_two_from_one_card_rd() -> void:
	_log("[b]Test 11[/b] — Card effect: Corp draws 2 with 1 card in R&D")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.corp_deck.clear()
	ctx.corp_deck.append(_agenda("last_card", 1))
	ctx.corp_hand.clear()

	await tm.interpreter.execute_trigger({"effects": [{"type": "draw_cards",
		"params": {"subject": "corp", "amount": 2}}]}, ctx)

	_expect_eq("cards drawn into HQ", ctx.corp_hand.size(), 1)
	_expect_eq("winner", ctx.winner, "runner")
	_log("")


func _test_mandatory_draw_from_empty_rd() -> void:
	_log("[b]Test 12[/b] — Corp's mandatory draw from an empty R&D")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.corp_deck.clear()
	var signals: Array = []
	tm.game_over.connect(func(w: String, _r: String) -> void: signals.append(w))

	tm._corp_mandatory_draw()
	tm._check_win_conditions()

	_expect_eq("winner", ctx.winner, "runner")
	_expect_eq("game_over signals", signals, ["runner"])
	_log("")


func _test_runner_draw_from_empty_stack() -> void:
	_log("[b]Test 13[/b] — Runner draws (click and effect) from an empty stack")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.runner_deck.clear()
	ctx.runner_hand.clear()
	ctx.runner_clicks = 4
	ctx.active_player = "runner"

	await tm._do_draw_card("runner")
	await tm.interpreter.execute_trigger({"effects": [{"type": "draw_cards",
		"params": {"subject": "runner", "amount": 3}}]}, ctx)
	tm._check_win_conditions()

	_expect_eq("game_over", ctx.game_over, false)
	_expect_eq("grip size", ctx.runner_hand.size(), 0)
	_expect_eq("click spent", ctx.runner_clicks, 3)
	_log("")


func _test_run_game_signals_effect_ending() -> void:
	_log("[b]Test 14[/b] — Game already ended by an effect: run_game still signals it")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.end_game("runner", "Corp had to draw from an empty R&D")
	var signals: Array = []
	tm.game_over.connect(func(w: String, r: String) -> void: signals.append([w, r]))

	await tm.run_game(1)

	_expect_eq("game_over signals", signals, [["runner", "Corp had to draw from an empty R&D"]])
	_log("")


func _test_core_damage_below_zero_not_immediate() -> void:
	_log("[b]Test 15[/b] — 1 core damage at max hand size 0, 3 cards in grip")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.runner_core_damage_taken = 5   # max hand size 0
	_fill_grip(ctx, 3)

	await tm.interpreter._deal_damage("core", 1, ctx)

	_expect_eq("max hand size", ctx.runner_max_hand_size(), -1)
	_expect_eq("game_over", ctx.game_over, false)
	_log("")


func _test_hand_size_flatline_at_discard_step() -> void:
	_log("[b]Test 16[/b] — Runner turn at max hand size -1: 4 clicks, then flatlined")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.runner_core_damage_taken = 6   # max hand size -1
	_fill_grip(ctx, 2)
	ctx.runner_credits = 0
	ctx.runner_decision_maker = _StubRunnerGainCredits.new()
	var signals: Array = []
	tm.game_over.connect(func(w: String, _r: String) -> void: signals.append(w))

	await tm._runner_turn()

	_expect_eq("runner_credits (actions ran first)", ctx.runner_credits, 4)
	_expect_eq("winner", ctx.winner, "corp")
	_expect_eq("win_reason mentions hand size", "hand size" in ctx.win_reason, true)
	_expect_eq("win_category", ctx.win_category, "flatline_hand_size")
	_expect_eq("game_over signals", signals, ["corp"])
	_log("")


func _test_hand_size_raised_before_discard() -> void:
	_log("[b]Test 17[/b] — Max hand size -1, raised to 0 before the discard step")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.runner_core_damage_taken = 6   # max hand size -1
	ctx.runner_hand_size_bonus   = 1   # e.g. a hand-size card installed this turn
	_fill_grip(ctx, 2)

	await tm._runner_discard_to_hand_limit()

	_expect_eq("game_over", ctx.game_over, false)
	_expect_eq("grip size after discard", ctx.runner_hand.size(), 0)
	_log("")


func _test_corp_draw_phase_order() -> void:
	_log("[b]Test 18[/b] — Corp draw phase: rez window, then turn-start trigger, then draw")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.corp_deck.append(_agenda("deck_card", 1))
	ctx.runner_deck.append(_agenda("runner_card", 1))
	ctx.corp_decision_maker = _StubCorpLogsRezWindow.new()
	# Stand-in for a "when your turn begins" card: it makes the Runner draw, which logs.
	ctx.register_listener("corp_turn_start", "test_turn_start_card",
		{"effects": [{"type": "draw_cards", "params": {"subject": "runner", "amount": 1}}]})

	await tm._corp_turn()

	var rez_at:     int = _log_index(ctx, "REZ WINDOW")
	var trigger_at: int = _log_index(ctx, "draws 1 card(s)")
	var draw_at:    int = _log_index(ctx, "draws deck_card")
	_expect_eq("all three logged", rez_at >= 0 and trigger_at >= 0 and draw_at >= 0, true)
	_expect_eq("rez window before trigger", rez_at < trigger_at, true)
	_expect_eq("trigger before mandatory draw", trigger_at < draw_at, true)
	_log("")


func _test_turn_start_ending_stops_turn() -> void:
	_log("[b]Test 19[/b] — A turn-start trigger ends the game: no draw, no actions")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.corp_deck.append(_agenda("deck_card", 1))
	var dm := _StubCorpLogsRezWindow.new()
	ctx.corp_decision_maker = dm
	ctx.register_listener("corp_turn_start", "test_turn_start_card",
		{"effects": [{"type": "win_game", "params": {"winner": "runner"}}]})

	await tm._corp_turn()

	_expect_eq("winner", ctx.winner, "runner")
	_expect_eq("mandatory draw skipped (R&D size)", ctx.corp_deck.size(), 1)
	_expect_eq("choose_action calls", dm.actions_asked, 0)
	_log("")


func _test_runner_ai_takes_optional_draw() -> void:
	_log("[b]Test 20[/b] — Runner AI chooses an optional draw (draw_cards_optional)")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	ctx.runner_decision_maker = SimRunnerAI.new()
	ctx.runner_hand.clear()
	ctx.runner_deck.append(_agenda("stack_card", 1))

	_expect_eq("choose_modes returns indices",
		ctx.runner_decision_maker.choose_modes([{"label": "Draw"}, {"label": "Pass"}], 1, ctx), [0])
	await tm.interpreter.execute_trigger({"effects": [{"type": "draw_cards_optional",
		"params": {"subject": "runner", "amount": 1}}]}, ctx)

	_expect_eq("grip size", ctx.runner_hand.size(), 1)
	_log("")


func _test_choose_card_from_hand_with_opts() -> void:
	_log("[b]Test 21[/b] — choose_card_from_hand with opts: every decision maker, and Anemone")
	var ctx := _make_ctx()
	var tm  := TurnManager.new(ctx, _ability_registry)
	var card := _agenda("hq_card", 1)
	var hand: Array = [{"card_id": card.id, "card_record": card}]
	var opts := {"reason": "test"}
	_expect_eq("CorpTurnAI", ((await CorpTurnAI.new(_ability_registry).choose_card_from_hand(hand, ctx, opts)) as Dictionary).get("card_id"), "hq_card")
	_expect_eq("CorpHumanBrain", ((await CorpHumanBrain.new().choose_card_from_hand(hand, ctx, opts)) as Dictionary).get("card_id"), "hq_card")
	_expect_eq("HumanDecisionMaker", ((await HumanDecisionMaker.new().choose_card_from_hand(hand, ctx, opts)) as Dictionary).get("card_id"), "hq_card")
	_expect_eq("SimRunnerAI", ((await SimRunnerAI.new().choose_card_from_hand(hand, ctx, opts)) as Dictionary).get("card_id"), "hq_card")

	# Engine path: Anemone asks the Corp AI to pick an HQ card with opts.
	ctx.corp_decision_maker = _CorpAIAcceptsOptional.new(_ability_registry)
	ctx.corp_hand.append(hand[0])
	_fill_grip(ctx, 3)
	await tm.interpreter.execute_trigger({"effects": [{"type": "optional_trash_hq_card_for_damage",
		"params": {"amount": 2, "damage_type": "net"}}]}, ctx)
	_expect_eq("Anemone trashed the HQ card", ctx.corp_hand.size(), 0)
	_expect_eq("Anemone dealt 2 net damage", ctx.runner_hand.size(), 1)
	_log("")


func _test_seed_replays_randomness() -> void:
	_log("[b]Test 22[/b] — Seed 4242 twice: same shuffle and picks; seed 777 differs")
	var runs: Array = []
	for seed_value in [4242, 4242, 777]:
		var ctx := _make_ctx()
		ctx.seed_rng(seed_value)
		var deck: Array = []
		for i in 20:
			deck.append(i)
		ctx.shuffle(deck)
		runs.append([deck, ctx.rng.randi() % 100, ctx.rng.randf()])
	_expect_eq("seed 4242 replays", runs[0] == runs[1], true)
	_expect_eq("seed 777 differs", runs[0] == runs[2], false)
	var sorted_deck: Array = (runs[0][0] as Array).duplicate()
	sorted_deck.sort()
	_expect_eq("shuffle keeps every card", sorted_deck, range(20))
	_log("")


func _test_sim_clone_leaves_game_rng_alone() -> void:
	_log("[b]Test 23[/b] — clone_for_sim between two draws from the game rng")
	var a := _make_ctx()
	var b := _make_ctx()
	a.seed_rng(99)
	b.seed_rng(99)
	var a_first: int = a.rng.randi()
	var b_first: int = b.rng.randi()
	var clone_1 := a.clone_for_sim()   # only a is cloned
	var clone_2 := a.clone_for_sim()
	clone_1.rng.randi()                # searching in a clone
	_expect_eq("game rng unaffected by cloning", [a_first, a.rng.randi()], [b_first, b.rng.randi()])
	_expect_eq("clones get distinct seeds", clone_1.rng_seed != clone_2.rng_seed, true)
	_expect_eq("clones differ from the game seed", clone_1.rng_seed != a.rng_seed, true)
	_log("")


func _test_instance_ids_unique() -> void:
	_log("[b]Test 24[/b] — 2,000 instances made at once; two copies of one card register")
	var rec := _agenda("same_card", 1)
	var seen: Dictionary = {}
	for i in 2000:
		seen[InstalledCard.make_runtime_instance(rec, "remote_0", "root").runtime_instance_id] = true
	_expect_eq("unique ids", seen.size(), 2000)

	var ctx := _make_ctx()
	var copy_a := InstalledCard.make_runtime_instance(rec, "remote_0", "root")
	var copy_b := InstalledCard.make_runtime_instance(rec, "remote_1", "root")
	ctx.register_listener("corp_turn_start", copy_a.runtime_instance_id, {"effects": []})
	ctx.register_listener("corp_turn_start", copy_b.runtime_instance_id, {"effects": []})
	_expect_eq("both copies registered", (ctx._event_listeners["corp_turn_start"] as Array).size(), 2)
	_log("")


func _test_instance_ids_replay() -> void:
	_log("[b]Test 25[/b] — reset_instance_ids(), make 3 cards, twice")
	var rec := _agenda("replay_card", 1)
	var runs: Array = []
	for _r in 2:
		InstalledCard.reset_instance_ids()
		var ids: Array = []
		for _i in 3:
			ids.append(InstalledCard.make_runtime_instance(rec, "remote_0", "root").runtime_instance_id)
		runs.append(ids)
	_expect_eq("same ids after reset", runs[0], runs[1])
	_expect_eq("format", runs[0][0], "replay_card_1")
	_log("")


func _test_clone_copies_every_field() -> void:
	_log("[b]Test 26[/b] — Mark every GameContext variable, clone, compare")
	var ctx := _make_ctx()
	var names: Array = []
	for prop in ctx.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(prop["name"])
	var stale_skips: Array = []
	for skip_name in GameContext.CLONE_SKIP:
		if not names.has(skip_name):
			stale_skips.append(skip_name)
	_expect_eq("CLONE_SKIP names that no longer exist", stale_skips, [])

	var marker_record := _agenda("marker", 1)
	var marked: Array = []
	for name in names:
		if GameContext.CLONE_SKIP.has(name):
			continue
		var v: Variant = ctx.get(name)
		match typeof(v):
			TYPE_BOOL:   ctx.set(name, not v)
			TYPE_INT:    ctx.set(name, (v as int) + 7)
			TYPE_FLOAT:  ctx.set(name, (v as float) + 7.5)
			TYPE_STRING: ctx.set(name, (v as String) + "_marker")
			TYPE_DICTIONARY:
				(v as Dictionary)["marker"] = 7
			TYPE_ARRAY:
				var arr := v as Array
				match arr.get_typed_builtin():
					TYPE_DICTIONARY: arr.append({"marker": 7})
					TYPE_STRING:     arr.append("marker")
					TYPE_INT:        arr.append(7)
					TYPE_NIL:        arr.append(7)
					_:               continue
			TYPE_OBJECT, TYPE_NIL:
				if v == null or v is CardRecord:
					ctx.set(name, marker_record)
				else:
					continue
			_:
				continue
		marked.append(name)

	var clone := ctx.clone_for_sim()
	var not_copied: Array = []
	for name in marked:
		if clone.get(name) != ctx.get(name):
			not_copied.append(name)
	_expect_eq("variables marked", marked.size() > 100, true)
	_expect_eq("marked variables the clone lost", not_copied, [])
	_log("")


func _test_clone_remaps_card_references() -> void:
	_log("[b]Test 27[/b] — A server card also held in install_credit_sources, then cloned")
	var ctx := _make_ctx()
	var card := InstalledCard.make_runtime_instance(_agenda("credit_card", 1), "remote_0", "root", true)
	var remote := Server.make("remote_0")
	remote.root.append(card)
	ctx.servers["remote_0"] = remote
	ctx.install_credit_sources = [card]
	ctx.set_meta("ability_registry", _ability_registry)
	ctx.set_meta("register_installed_card", Callable(self, "_log"))
	ctx.set_meta("chosen_run_server", "rd")

	var clone := ctx.clone_for_sim()
	var clone_ref: InstalledCard = clone.install_credit_sources[0] as InstalledCard
	_expect_eq("reference is the clone's server card",
		clone_ref == (clone.servers["remote_0"] as Server).root[0], true)
	clone_ref.add_counter("credits", 3)
	_expect_eq("real card untouched", card.get_counter("credits"), 0)
	_expect_eq("ability_registry shared", clone.get_meta("ability_registry", null) == _ability_registry, true)
	_expect_eq("callable bound to the real game left behind", clone.has_meta("register_installed_card"), false)
	_expect_eq("plain meta copied", clone.get_meta("chosen_run_server", ""), "rd")
	_log("")


func _test_installed_card_clone_complete() -> void:
	_log("[b]Test 28[/b] — InstalledCard.clone keeps every variable")
	var ic := InstalledCard.make_runtime_instance(_agenda("ic_card", 1), "remote_0", "root")
	ic.installed_turn = 5
	ic.is_facedown = true
	ic.set_meta("is_assassination_agenda", true)
	var c := ic.clone()
	var differ: Array = []
	for prop in ic.get_property_list():
		if not (prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v: Variant = ic.get(prop["name"])
		if typeof(v) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_DICTIONARY] and c.get(prop["name"]) != v:
			differ.append(prop["name"])
	_expect_eq("variables that differ", differ, [])
	_expect_eq("meta copied", c.get_meta("is_assassination_agenda", false), true)
	_log("")


func _test_win_categories() -> void:
	_log("[b]Test 29[/b] — win_category for each kind of ending")
	var ctx := _make_ctx()
	ctx.runner_score_area.append(_agenda("runner_7", 7))
	ctx.check_win()
	_expect_eq("Runner scores out", ctx.win_category, "agenda_points")

	ctx = _make_ctx()
	ctx.corp_score_area.append(_agenda("corp_7", 7))
	ctx.runner_score_area.append(_agenda("runner_7", 7))
	ctx.check_win()
	_expect_eq("both reach 7", ctx.win_category, "simultaneous_win")

	ctx = _make_ctx()
	ctx.corp_deck.clear()
	ctx.draw_cards("corp", 1)
	_expect_eq("Corp draws from empty R&D", ctx.win_category, "decked")

	ctx = _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	ctx.runner_hand.clear()
	await tm.interpreter.execute_trigger({"effects": [{"type": "deal_damage",
		"params": {"amount": 1, "damage_type": "net"}}]}, ctx)
	_expect_eq("damage flatline", ctx.win_category, "flatline_damage")

	ctx = _make_ctx()
	tm = TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "win_game",
		"params": {"winner": "corp"}}]}, ctx)
	_expect_eq("card win condition", ctx.win_category, "card_win_condition")

	ctx = _make_ctx()
	ctx.end_game("corp", "test")
	_expect_eq("default", ctx.win_category, "other")
	_log("")


# A context with one remote holding a 2-point, 4-advancement agenda, and a
# corp_scores_agenda listener that gives the Corp 1 credit, so the event shows.
func _ctx_with_remote_agenda(points: int) -> Dictionary:
	var ctx := _make_ctx()
	var rec := _agenda("deal_target", points)
	rec.advancement_requirement = 4
	var card := InstalledCard.make_runtime_instance(rec, "remote_0", "root", true)
	var remote := Server.make("remote_0")
	remote.root.append(card)
	ctx.servers["remote_0"] = remote
	ctx.register_listener("corp_scores_agenda", "test_score_watcher",
		{"effects": [{"type": "gain_credits", "params": {"subject": "corp", "amount": 1}}]})
	return {"ctx": ctx, "card": card}


func _test_big_deal_scores() -> void:
	_log("[b]Test 30[/b] — Big Deal places 4 counters and scores through the shared path")
	var setup := _ctx_with_remote_agenda(2)
	var ctx: GameContext = setup["ctx"]
	var tm := TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "big_deal_play"}]}, ctx)
	_expect_eq("no script error, agenda in score area", ctx.corp_score_area.size(), 1)
	_expect_eq("Corp points", ctx.corp_agenda_points(), 2)
	_expect_eq("empty remote removed", ctx.servers.has("remote_0"), false)
	_expect_eq("corp_scores_agenda fired (listener +1 credit)", ctx.corp_credits, 6)
	_expect_eq("scored this turn", ctx.corp_agendas_scored_this_turn, 1)
	_expect_eq("action phase ends", ctx.corp_action_phase_force_end, true)
	_log("")


func _test_big_deal_score_wins() -> void:
	_log("[b]Test 31[/b] — Corp at 5 points, Big Deal scores a 2-pointer: Corp wins")
	var setup := _ctx_with_remote_agenda(2)
	var ctx: GameContext = setup["ctx"]
	ctx.corp_score_area.append(_agenda("earlier_5", 5))
	var tm := TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "big_deal_play"}]}, ctx)
	_expect_eq("game_over", ctx.game_over, true)
	_expect_eq("winner", ctx.winner, "corp")
	_expect_eq("win_category", ctx.win_category, "agenda_points")
	_log("")


func _test_regenesis_scores_from_archives() -> void:
	_log("[b]Test 32[/b] — Regenesis adds a facedown agenda from Archives (not scored)")
	var ctx := _make_ctx()
	var buried := _agenda("buried_agenda", 3)
	ctx.corp_discard.append(buried)
	ctx.corp_discard_facedown[buried.title] = true
	ctx.register_listener("corp_scores_agenda", "test_score_watcher",
		{"effects": [{"type": "gain_credits", "params": {"subject": "corp", "amount": 1}}]})
	var tm := TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "regenesis_score_from_archives"}]}, ctx)
	_expect_eq("no script error, agenda in score area", ctx.corp_score_area.has(buried), true)
	_expect_eq("score-area cards stay in step", ctx.corp_score_area_cards.size(), ctx.corp_score_area.size())
	_expect_eq("Corp points", ctx.corp_agenda_points(), 3)
	_expect_eq("left Archives", ctx.corp_discard.has(buried), false)
	_expect_eq("corp_scores_agenda not fired (no listener credit)", ctx.corp_credits, 5)
	_expect_eq("not counted as scored this turn", ctx.corp_agendas_scored_this_turn, 0)
	_log("")


# Watches corp_scores_agenda: each event gives the Corp 1 credit.
func _watch_scores(ctx: GameContext) -> void:
	ctx.register_listener("corp_scores_agenda", "test_score_watcher",
		{"effects": [{"type": "gain_credits", "params": {"subject": "corp", "amount": 1}}]})


func _test_kingmaking_adds_from_hq() -> void:
	_log("[b]Test 33[/b] — Kingmaking's second effect adds a 1-point agenda from HQ (not scored)")
	var ctx := _make_ctx()
	var small := _agenda("small_agenda", 1)
	ctx.corp_hand.append({"card_id": small.id, "card_record": small})
	_watch_scores(ctx)
	var tm := TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "score_agenda_from_hq_direct",
		"params": {"optional": false, "max_points": 1}}]}, ctx)
	_expect_eq("in score area", ctx.corp_score_area.has(small), true)
	_expect_eq("left HQ", ctx.corp_hand.size(), 0)
	_expect_eq("Corp points", ctx.corp_agenda_points(), 1)
	_expect_eq("corp_scores_agenda not fired", ctx.corp_credits, 5)
	_expect_eq("Myōshu condition not met", ctx.corp_scored_agenda_not_installed_this_turn, false)
	_log("")


func _test_backroom_machinations_adds_itself() -> void:
	_log("[b]Test 34[/b] — Backroom Machinations adds itself as a 1-point agenda (not scored)")
	var ctx := _make_ctx()
	var op := CardRecord.new()
	op.id = "backroom_machinations_test"
	op.title = "Backroom Machinations"
	op.card_type = "operation"
	op.side = "corp"
	ctx.set_meta("current_op_card_record", op)
	_watch_scores(ctx)
	var tm := TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "add_self_to_score_area",
		"params": {"points": 1}}]}, ctx)
	_expect_eq("in score area", ctx.corp_score_area.has(op), true)
	_expect_eq("Corp points", ctx.corp_agenda_points(), 1)
	_expect_eq("operation not discarded", ctx.get_meta("operation_scored_as_agenda", false), true)
	_expect_eq("corp_scores_agenda not fired", ctx.corp_credits, 5)
	_expect_eq("not counted as scored this turn", ctx.corp_agendas_scored_this_turn, 0)
	_log("")


func _test_tree_line_scores_via_score_if_able() -> void:
	_log("[b]Test 35[/b] — Placing counters scores through score_if_able; counters return to the bank")
	var setup := _ctx_with_remote_agenda(2)   # 4-advancement agenda in remote_0
	var ctx: GameContext = setup["ctx"]
	var card: InstalledCard = setup["card"]
	card.add_counter("advancement", 1)
	var tm := TurnManager.new(ctx, _ability_registry)
	await tm.interpreter.execute_trigger({"effects": [{"type": "add_advancement_counters_on_installed",
		"params": {"amount": 3, "target_zone": "root"}}]}, ctx)
	_expect_eq("scored", ctx.corp_score_area.size(), 1)
	_expect_eq("corp_scores_agenda fired", ctx.corp_credits, 6)
	_expect_eq("counted as scored this turn", ctx.corp_agendas_scored_this_turn, 1)
	_expect_eq("advancement counters returned to the bank", card.get_counter("advancement"), 0)
	_log("")


func _test_flood_the_market_respects_drm() -> void:
	_log("[b]Test 36[/b] — Flood the Market scores via score_if_able, but not under Digital Rights Management")
	for drm in [false, true]:
		var setup := _ctx_with_remote_agenda(2)
		var ctx: GameContext = setup["ctx"]
		var card: InstalledCard = setup["card"]
		# Four iced remotes with a non-advanceable root card: 4 counters, enough to score.
		for k in range(1, 5):
			var srv := Server.make("remote_%d" % k)
			srv.root.append(InstalledCard.make_runtime_instance(_plain_card("asset_%d" % k, "asset"), srv.server_id, "root", false))
			srv.ice.append(InstalledCard.make_runtime_instance(_plain_card("ice_%d" % k, "ice"), srv.server_id, "ice", false))
			ctx.servers[srv.server_id] = srv
		ctx.corp_cannot_score_agendas_this_turn = drm
		var tm := TurnManager.new(ctx, _ability_registry)
		# The only card that can be advanced is the agenda, so it is the target.
		await tm.interpreter.execute_trigger({"effects": [{"type": "count_remotes_place_advancements"}]}, ctx)
		var label := "with DRM" if drm else "without DRM"
		_expect_eq("%s: agenda scored" % label, ctx.corp_score_area_cards.has(card), not drm)
		_expect_eq("%s: counters left on agenda" % label, card.get_counter("advancement"), 4 if drm else 0)
	_log("")


func _test_ability_keys_match_cards() -> void:
	_log("[b]Test 37[/b] — abilities.json keys all match a card id (or a flip face)")
	if not CardRegistry.is_loaded:
		_log("  (skipped: card registry not loaded)")
		return
	_expect_eq("keys with no card", _ability_registry.ids_without_cards(), [])
	_log("")


# A context whose Runner identity is card_id, with its listeners registered.
func _ctx_with_runner_identity(card_id: String) -> Dictionary:
	var ctx := _make_ctx()
	ctx.runner_identity = CardRegistry.get_card(card_id)
	var tm := TurnManager.new(ctx, _ability_registry)
	tm._register_identity_listeners("identity_runner", card_id)
	return {"ctx": ctx, "tm": tm}


class _StubRunnerSwapsFirstTwo extends RefCounted:
	func choose_ice_swap(eligible_servers: Array, _ctx: GameContext) -> Variant:
		return {"server": eligible_servers[0], "pos_a": 0, "pos_b": 1}


func _test_tao_swaps_on_score_or_steal() -> void:
	_log("[b]Test 38[/b] — Tāo Salonga: swap on score or steal, not on a successful run")
	for event in ["successful_run", "corp_scores_agenda", "runner_steals_agenda"]:
		var setup := _ctx_with_runner_identity("tao_salonga_telepresence_magician")
		var ctx: GameContext = setup["ctx"]
		var tm: TurnManager = setup["tm"]
		ctx.runner_decision_maker = _StubRunnerSwapsFirstTwo.new()
		var hq: Server = ctx.servers["hq"]
		var ice_a := InstalledCard.make_runtime_instance(_plain_card("ice_a", "ice"), "hq", "ice", false)
		var ice_b := InstalledCard.make_runtime_instance(_plain_card("ice_b", "ice"), "hq", "ice", false)
		hq.ice.append(ice_a)
		hq.ice.append(ice_b)
		await ctx.notify_event(event, {"server_id": "rd", "agenda_id": "x", "agenda_points": 1}, tm.interpreter)
		_expect_eq("%s: ice swapped" % event, hq.ice[0] == ice_b, event != "successful_run")
	_log("")


func _test_loup_first_trash() -> void:
	_log("[b]Test 39[/b] — Loup: first breach trash each turn → +1 credit, +1 card")
	var setup := _ctx_with_runner_identity("rene_loup_arcemont_party_animal")
	var ctx: GameContext = setup["ctx"]
	var tm: TurnManager = setup["tm"]
	_fill_grip(ctx, 0)
	ctx.runner_deck = [_plain_card("stack_1", "event"), _plain_card("stack_2", "event")]
	for _i in range(2):
		await ctx.notify_event("runner_trashes_during_breach", {"card_id": "x"}, tm.interpreter)
	_expect_eq("credits (once)", ctx.runner_credits, 6)
	_expect_eq("cards drawn (once)", ctx.runner_hand.size(), 1)

	var plain := _make_ctx()
	await plain.notify_event("runner_trashes_during_breach", {"card_id": "x"}, tm.interpreter)
	_expect_eq("flag set without Loup", plain.runner_trashed_during_breach_this_turn, true)
	_log("")


func _test_zahya_per_access() -> void:
	_log("[b]Test 40[/b] — Zahya: once per turn, 1 credit per access on HQ or R&D")
	var setup := _ctx_with_runner_identity("zahya_sadeghi_versatile_smuggler")
	var ctx: GameContext = setup["ctx"]
	var tm: TurnManager = setup["tm"]
	await ctx.notify_event("breach_complete", {"server_id": "archives", "access_count": 4}, tm.interpreter)
	_expect_eq("Archives: nothing", ctx.runner_credits, 5)
	await ctx.notify_event("breach_complete", {"server_id": "hq", "access_count": 0}, tm.interpreter)
	_expect_eq("no accesses: nothing", ctx.runner_credits, 5)
	await ctx.notify_event("breach_complete", {"server_id": "rd", "access_count": 3}, tm.interpreter)
	_expect_eq("R&D, 3 accesses: +3", ctx.runner_credits, 8)
	await ctx.notify_event("breach_complete", {"server_id": "hq", "access_count": 2}, tm.interpreter)
	_expect_eq("second time this turn: nothing", ctx.runner_credits, 8)
	_log("")


func _test_mic_has_etr() -> void:
	_log("[b]Test 41[/b] — M.I.C. subroutines")
	var subs: Array = _ability_registry.get_subroutines("m_i_c")
	_expect_eq("3 subroutines", subs.size(), 3)
	var last_types: Array = ((subs[2] as Dictionary).get("effects", []) as Array).map(
		func(e: Dictionary) -> String: return e.get("type", ""))
	_expect_eq("third ends the run", last_types, ["end_run"])
	_log("")


# Effect/condition/modifier types and ability keys with no handler yet (plan step 3.3).
# Test 42 fails on a gap missing from this list and on an entry that is now handled.
# Every gap found by the checker was closed in plan step 3.3 (a-d). Add an entry here only
# for a gap that is deliberately left for later, with the step that will close it.
const KNOWN_UNHANDLED := []


func _test_no_unhandled_types() -> void:
	_log("[b]Test 42[/b] — every type and ability key has a handler (apart from known gaps)")
	if not FileAccess.file_exists("res://Scripts/Engine/AbilityInterpreter.gd"):
		_log("  (skipped: script sources not readable)")
		return
	var gaps: Dictionary = _ability_registry.unhandled_types()
	var new_gaps: Array = []
	for what in gaps.keys():
		if not KNOWN_UNHANDLED.has(what):
			new_gaps.append("%s (%s)" % [what, ", ".join(gaps[what])])
	new_gaps.sort()
	var stale: Array = []
	for what in KNOWN_UNHANDLED:
		if not gaps.has(what):
			stale.append(what)
	_expect_eq("gaps not in the known list", new_gaps, [])
	_expect_eq("known-list entries now handled (remove them)", stale, [])
	_log("  %d known gaps remain" % gaps.size())
	_log("")


func _test_unknown_types_recorded() -> void:
	_log("[b]Test 43[/b] — unknown effect and condition types are recorded")
	var ctx := _make_ctx()
	var interp := tm_interpreter(ctx)
	var before: Dictionary = AbilityInterpreter.unknown_types.duplicate()
	await interp.execute_trigger({"effects": [{"type": "test_no_such_effect"}]}, ctx)
	await interp.execute_trigger({"effects": [{"type": "gain_credits",
		"params": {"subject": "corp", "amount": 1},
		"condition": {"type": "test_no_such_condition"}}]}, ctx)
	_expect_eq("effect recorded", AbilityInterpreter.unknown_types.has("effect:test_no_such_effect"), true)
	_expect_eq("condition recorded", AbilityInterpreter.unknown_types.has("condition:test_no_such_condition"), true)
	_expect_eq("unknown condition counts as false", ctx.corp_credits, 5)
	# Leave the record as it was, so the runner only fails on real unknown types.
	AbilityInterpreter.unknown_types.clear()
	AbilityInterpreter.unknown_types.merge(before)
	_log("")


class _StubCorpPicksLast extends RefCounted:
	func choose_target(pool: Array, _opts: Dictionary = {}) -> Variant:
		return pool[pool.size() - 1]


class _StubRunnerPicksLastProgram extends RefCounted:
	func choose_trash_from_rig(candidates: Array, _ctx: GameContext) -> InstalledCard:
		return candidates[candidates.size() - 1]


func _rig_with_programs(ctx: GameContext) -> Array:
	var cards: Array = []
	for spec in [["res_a", "resource"], ["prog_a", "program"], ["prog_b", "program"]]:
		var rec := _plain_card(spec[0], spec[1])
		rec.side = "runner"
		var c := InstalledCard.make_runtime_instance(rec, "", "rig", true)
		ctx.runner_rig.append(c)
		cards.append(c)
	return cards


func _test_corp_chooses_program_to_trash() -> void:
	_log("[b]Test 44[/b] — the Corp chooses which program Stavka, SDS and Lycian trash")
	var defs: Dictionary = _ability_registry._abilities
	var cases := {
		"stavka sub 1": (defs["stavka"]["subroutines"][0] as Dictionary)["effects"],
		"sds on score": (defs["sds_drone_deployment"]["on_score"] as Dictionary)["effects"],
		"lycian sentry sub": (defs["lycian_multi_munition"]["subroutines"][1] as Dictionary)["effects"],
	}
	for label in cases.keys():
		var ctx := _make_ctx()
		ctx.corp_decision_maker = _StubCorpPicksLast.new()
		var rig: Array = _rig_with_programs(ctx)
		await tm_interpreter(ctx).execute_trigger({"effects": cases[label]}, ctx)
		_expect_eq("%s: Corp's pick (prog_b) trashed" % label, ctx.runner_rig.has(rig[2]), false)
		_expect_eq("%s: other program and resource stay" % label,
			ctx.runner_rig.has(rig[0]) and ctx.runner_rig.has(rig[1]), true)
	var ctx2 := _make_ctx()
	ctx2.run_active = true
	await tm_interpreter(ctx2).execute_trigger(
		{"effects": (defs["lycian_multi_munition"]["subroutines"][2] as Dictionary)["effects"]}, ctx2)
	_expect_eq("lycian barrier sub: run ended", ctx2.run_ended, true)
	_expect_eq("lycian barrier sub: Corp +1 credit", ctx2.corp_credits, 6)
	_log("")


func _test_sds_steal_costs_program() -> void:
	_log("[b]Test 45[/b] — SDS Drone Deployment: steal costs 1 installed program")
	var empty := _make_ctx()
	var m1 := RunStateMachine.new(empty, _ability_registry)
	await m1._steal_agenda(_agenda("sds_drone_deployment", 2))
	_expect_eq("no program: not stolen", empty.runner_score_area.size(), 0)

	var ctx := _make_ctx()
	ctx.runner_decision_maker = _StubRunnerPicksLastProgram.new()
	var rig: Array = _rig_with_programs(ctx)
	var m2 := RunStateMachine.new(ctx, _ability_registry)
	await m2._steal_agenda(_agenda("sds_drone_deployment", 2))
	_expect_eq("with programs: stolen", ctx.runner_score_area.size(), 1)
	_expect_eq("Runner's pick (prog_b) trashed and in the heap",
		not ctx.runner_rig.has(rig[2]) and ctx.runner_discard.has((rig[2] as InstalledCard).card_record), true)
	_expect_eq("other cards stay", ctx.runner_rig.has(rig[0]) and ctx.runner_rig.has(rig[1]), true)
	_log("")


class _StubRSMFiresSuccess extends RefCounted:
	var ctx: GameContext
	var interp: AbilityInterpreter
	var ran: String = ""
	func execute(server_id: String) -> void:
		ran = server_id
		ctx.run_target_server = server_id
		await ctx.notify_event("successful_run", {"server_id": server_id}, interp)


class _StubRunnerAccessesAndTrashes extends RefCounted:
	var pick: InstalledCard
	func choose_server(allowed: Array, _ctx: GameContext) -> String:
		return allowed[0]
	func choose_access_target(_candidates: Array, _ctx: GameContext) -> Variant:
		return pick
	func choose_trash(_card: CardRecord, _ctx: GameContext) -> bool:
		return true


func _test_pinhole_threading() -> void:
	_log("[b]Test 46[/b] — Pinhole Threading")
	# 1. The event runs the chosen server and, on success, replaces the breach.
	var ctx := _make_ctx()
	var interp := tm_interpreter(ctx)
	var rsm := _StubRSMFiresSuccess.new()
	rsm.ctx = ctx
	rsm.interp = interp
	ctx.set_meta("run_state_machine", rsm)
	ctx.runner_decision_maker = _StubRunnerAccessesAndTrashes.new()
	await interp.execute_trigger(_ability_registry._abilities["pinhole_threading"]["on_play"], ctx)
	var sub: Array = ctx.run_modifiers.get("substitute_breach_effect", []) as Array
	_expect_eq("ran the chosen server", rsm.ran, "hq")
	_expect_eq("breach replaced by the other-root access",
		sub.size() == 1 and (sub[0] as Dictionary).get("type") == "access_card_in_other_root", true)
	_expect_eq("agendas protected", sub.size() == 1 and (sub[0] as Dictionary)["params"]["protect_agendas"], true)

	# 2. The substitute access: an agenda cannot be stolen; another card can be trashed.
	for kind in ["agenda", "asset"]:
		var c2 := _make_ctx()
		var machine := RunStateMachine.new(c2, _ability_registry)
		c2.set_meta("run_state_machine", machine)
		c2.run_target_server = "hq"
		var rec: CardRecord = _agenda("pin_agenda", 2) if kind == "agenda" else _plain_card("pin_asset", "asset")
		rec.trash_cost = 1 if kind == "asset" else -1
		var target := InstalledCard.make_runtime_instance(rec, "remote_0", "root", false)
		var remote := Server.make("remote_0")
		remote.root.append(target)
		c2.servers["remote_0"] = remote
		var hq_upgrade := InstalledCard.make_runtime_instance(_plain_card("hq_up", "upgrade"), "hq", "root", false)
		(c2.servers["hq"] as Server).root.append(hq_upgrade)
		var runner := _StubRunnerAccessesAndTrashes.new()
		runner.pick = target
		c2.runner_decision_maker = runner
		await tm_interpreter(c2).execute_trigger({"effects": [{"type": "access_card_in_other_root",
			"params": {"protect_agendas": true}}]}, c2)
		if kind == "agenda":
			_expect_eq("agenda not stolen", c2.runner_score_area.size(), 0)
			_expect_eq("agenda still installed", remote.root.has(target), true)
		else:
			_expect_eq("asset trashed", remote.root.has(target), false)
			_expect_eq("asset in Archives", c2.corp_discard.has(rec), true)
	_log("")


func _test_console_mu_bonus() -> void:
	_log("[b]Test 47[/b] — Keiko, Marrow and Rotary give their MU bonus")
	for spec in [["keiko", 2], ["marrow", 1], ["rotary", 1]]:
		var ctx := _make_ctx()
		var tm := TurnManager.new(ctx, _ability_registry)
		var rec := _plain_card(spec[0], "hardware")
		rec.side = "runner"
		var card := InstalledCard.make_runtime_instance(rec, "", "rig", true)
		ctx.runner_rig.append(card)
		tm._register_card_listeners(card)
		_expect_eq("%s MU bonus" % spec[0], ctx.runner_mu_bonus(), spec[1])
	_log("")


func _runner_program(ctx: GameContext, id: String, counters: int = 0) -> InstalledCard:
	var rec := _plain_card(id, "program")
	rec.side = "runner"
	var c := InstalledCard.make_runtime_instance(rec, "", "rig", true)
	if counters > 0:
		c.add_counter("power", counters)
	ctx.runner_rig.append(c)
	return c


func _ice_card(id: String, subtypes: Array, strength: int, server_id: String) -> InstalledCard:
	var rec := _plain_card(id, "ice")
	rec.subtypes = subtypes
	rec.strength = strength
	return InstalledCard.make_runtime_instance(rec, server_id, "ice", true)


func _encounter_with(ice: InstalledCard, subs: int, ctx: GameContext) -> EncounterState:
	var sub_list: Array = []
	for i in subs:
		sub_list.append({"label": "End the run.", "effects": [{"type": "end_run"}]})
	return EncounterState.make(ice, sub_list, [], ctx)


func _test_encounter_ability_availability() -> void:
	_log("[b]Test 48[/b] — encounter abilities: availability and use go through the engine")
	var defs: Dictionary = _ability_registry._abilities
	# Malandragem: 1 power counter, once per turn; bypass only at strength <= 3.
	var ctx := _make_ctx()
	var interp := tm_interpreter(ctx)
	var mal := _runner_program(ctx, "malandragem", 2)
	var mode0: Dictionary = (defs["malandragem"]["encounter_ability"]["modes"] as Array)[0]
	var weak := _encounter_with(_ice_card("ice_w", ["code_gate"], 3, "hq"), 1, ctx)
	_expect_eq("malandragem: available", interp.encounter_mode_available(mal, mode0, weak, ctx), true)
	await interp.execute_encounter_card_ability("malandragem", 0, weak, ctx)
	_expect_eq("malandragem: ice bypassed", ctx.run_modifiers.get("bypass_current_ice", false), true)
	_expect_eq("malandragem: counter spent", mal.get_counter("power"), 1)
	_expect_eq("malandragem: not again this turn", interp.encounter_mode_available(mal, mode0, weak, ctx), false)

	# Physarum Entangler: only on its host, only if the host is not a barrier; cost =
	# 1 credit per subroutine the ice has.
	var c2 := _make_ctx()
	var i2 := tm_interpreter(c2)
	var host := _ice_card("host_gate", ["code_gate"], 4, "hq")
	var other := _ice_card("other_gate", ["code_gate"], 4, "hq")
	var phys := _runner_program(c2, "physarum_entangler")
	phys.hosted_on_id = host.runtime_instance_id
	var pmode: Dictionary = (defs["physarum_entangler"]["encounter_ability"]["modes"] as Array)[0]
	c2.runner_credits = 1
	_expect_eq("physarum: host with 2 subs, 1 credit: can't pay",
		i2.encounter_mode_available(phys, pmode, _encounter_with(host, 2, c2), c2), false)
	c2.runner_credits = 2
	_expect_eq("physarum: host, 2 credits: available",
		i2.encounter_mode_available(phys, pmode, _encounter_with(host, 2, c2), c2), true)
	_expect_eq("physarum: other ice: not available",
		i2.encounter_mode_available(phys, pmode, _encounter_with(other, 2, c2), c2), false)
	var barrier_host := _ice_card("host_wall", ["barrier"], 4, "hq")
	phys.hosted_on_id = barrier_host.runtime_instance_id
	_expect_eq("physarum: barrier host: not available",
		i2.encounter_mode_available(phys, pmode, _encounter_with(barrier_host, 2, c2), c2), false)

	# Arruaceiras Crew: take a tag for -2 strength; the trash mode needs strength <= 0.
	var c3 := _make_ctx()
	var i3 := tm_interpreter(c3)
	var crew_rec := _plain_card("arruaceiras_crew", "resource")
	crew_rec.side = "runner"
	var crew := InstalledCard.make_runtime_instance(crew_rec, "", "rig", true)
	c3.runner_rig.append(crew)
	c3.runner_clicks = 1
	var amodes: Array = defs["arruaceiras_crew"]["encounter_ability"]["modes"] as Array
	var enc3 := _encounter_with(_ice_card("ice_2", ["sentry"], 2, "hq"), 1, c3)
	_expect_eq("crew: trash mode needs strength <= 0", i3.encounter_mode_available(crew, amodes[1], enc3, c3), false)
	await i3.execute_encounter_card_ability("arruaceiras_crew", 0, enc3, c3)
	_expect_eq("crew: took 1 tag", c3.runner_tags, 1)
	_expect_eq("crew: ice at strength 0", enc3.effective_ice_strength(), 0)
	_expect_eq("crew: trash mode now available", i3.encounter_mode_available(crew, amodes[1], enc3, c3), true)
	_log("")


class _StubCorpNoRez extends RefCounted:
	func choose_rez(_card: InstalledCard, _ctx: GameContext) -> bool:
		return false


class _StubRunnerMalandragemOnce extends RefCounted:
	var used := false
	func choose_encounter_action(_encounter: EncounterState, _ctx: GameContext) -> Dictionary:
		if not used:
			used = true
			return {"type": "use_encounter_ability", "card_id": "malandragem", "mode_index": 0}
		return {"type": "done"}
	func choose_jack_out(_ctx: GameContext) -> bool:
		return false
	func choose_trash(_card: CardRecord, _ctx: GameContext) -> bool:
		return false


func _test_mid_encounter_bypass_stops_subs() -> void:
	_log("[b]Test 49[/b] — a bypass used during the encounter stops that ice's subroutines")
	var ctx := _make_ctx()
	ctx.corp_decision_maker = _StubCorpNoRez.new()
	ctx.runner_decision_maker = _StubRunnerMalandragemOnce.new()
	_runner_program(ctx, "malandragem", 2)
	# On HQ: in a remote, Palisade gets +2 strength, beyond Malandragem's reach.
	var remote := ctx.get_server("hq")
	var ice := _ice_card("palisade", ["barrier"], 2, remote.server_id)
	remote.install_ice(ice)
	var machine := RunStateMachine.new(ctx, _ability_registry)
	ctx.set_meta("run_state_machine", machine)
	await machine.execute(remote.server_id)
	_expect_eq("run successful (End the run did not fire)", ctx.run_successful, true)
	_expect_eq("bypass logged", _log_index(ctx, "is bypassed — subroutines do not fire") >= 0, true)
	_log("")


class _StubRunnerTrashOrNot extends RefCounted:
	var trash := true
	func choose_optional_ability(_prompt: String, _ctx: GameContext) -> bool:
		return trash
	func choose_trash_from_rig(candidates: Array, _ctx: GameContext) -> InstalledCard:
		return candidates[0]


func _test_thunderbolt_armaments() -> void:
	_log("[b]Test 50[/b] — Thunderbolt Armaments")
	var tdef: Dictionary = _ability_registry._abilities["thunderbolt_armaments_peace_through_power"]["corp_rezzes_ice"]
	for case in [["ap", true, true], ["barrier", true, false], ["ap", false, false]]:
		var ctx := _make_ctx()
		ctx.run_active = case[1]
		ctx.register_listener("corp_rezzes_ice", "identity_corp", tdef)
		var ice := _ice_card("tb_ice", [case[0]], 3, "hq")
		await ctx.notify_event("corp_rezzes_ice", {"ice": ice}, tm_interpreter(ctx))
		var bonus: int = int((ctx.run_modifiers.get("ice_strength_bonus_this_run", {}) as Dictionary).get(ice.runtime_instance_id, 0))
		var added: Dictionary = (ctx.run_modifiers.get("ice_subs_added_this_run", {}) as Dictionary).get(ice.runtime_instance_id, {}) as Dictionary
		var label := "%s ice, run %s" % [case[0], "active" if case[1] else "inactive"]
		_expect_eq("%s: +1 strength" % label, bonus == 1, case[2])
		_expect_eq("%s: subroutine added after the others" % label, (added.get("after", []) as Array).size() == 1, case[2])
	# The added subroutine: the Runner trashes a card to keep the run going, or it ends.
	var sub_effects: Array = tdef["effects"][1]["params"]["effects"]
	for trash in [true, false]:
		var c2 := _make_ctx()
		c2.run_active = true
		var stub := _StubRunnerTrashOrNot.new()
		stub.trash = trash
		c2.runner_decision_maker = stub
		var prog := _runner_program(c2, "victim")
		await tm_interpreter(c2).execute_trigger({"effects": sub_effects}, c2)
		_expect_eq("Runner %s: run ended" % ("trashes" if trash else "declines"), c2.run_ended, not trash)
		_expect_eq("Runner %s: card trashed" % ("trashes" if trash else "declines"), not c2.runner_rig.has(prog), trash)
	_log("")


func _test_breaker_counters_and_blocks() -> void:
	_log("[b]Test 51[/b] — breaker power counters, and Begemot/Revolver/Cat's Cradle blocks")
	var ctx := _make_ctx()
	var ice := _ice_card("any_sentry", ["sentry"], 5, "hq")
	var revolver := _runner_program(ctx, "revolver", 6)
	revolver.card_record.strength = 1
	var hyper := _runner_program(ctx, "hyperbaric", 2)
	hyper.card_record.strength = 0
	var enc := EncounterState.make(ice, [], [revolver, hyper], ctx)
	_expect_eq("revolver: 6 counters give no strength", enc.get_breaker_strength(revolver), 1)
	_expect_eq("hyperbaric: +1 per counter", enc.get_breaker_strength(hyper), 2)
	for id in ["begemot", "revolver", "cats_cradle"]:
		_expect_eq("%s is an icebreaker with a boost or flat break" % id,
			_ability_registry.is_icebreaker(id) and (_ability_registry.get_boost(id) != null or id == "begemot"), true)
	_expect_eq("hyperbaric's boost places a power counter",
		(_ability_registry.get_boost("hyperbaric") as Dictionary).get("places_counter", ""), "power")
	_log("")


func _test_ansel_two_click_break() -> void:
	_log("[b]Test 52[/b] — Ansel 2.0: lose [click][click] to break up to 2 subroutines")
	var ctx := _make_ctx()
	ctx.runner_clicks = 4
	var ansel := _ice_card("ansel_2_0", ["sentry", "bioroid"], 5, "hq")
	var enc := _encounter_with(ansel, 4, ctx)
	var interp := tm_interpreter(ctx)
	await interp.process_encounter_action({"type": "break_with_click", "sub_index": 0}, enc, ctx, _ability_registry)
	_expect_eq("first break: 2 clicks", ctx.runner_clicks, 2)
	await interp.process_encounter_action({"type": "break_with_click", "sub_index": 1}, enc, ctx, _ability_registry)
	_expect_eq("second break: prepaid", ctx.runner_clicks, 2)
	await interp.process_encounter_action({"type": "break_with_click", "sub_index": 2}, enc, ctx, _ability_registry)
	_expect_eq("third break: 2 more clicks", ctx.runner_clicks, 0)
	_expect_eq("three subroutines broken", enc.broken_indices.size(), 3)
	_log("")


class _StubRunnerSpendsAll extends RefCounted:
	func choose_spend_counter_amount(_card: InstalledCard, _counter: String, max_amount: int, _ctx: GameContext) -> int:
		return max_amount


func _test_encounter_keys_and_wake_implant() -> void:
	_log("[b]Test 53[/b] — encounter ability keys; Wake Implant")
	for id in ["vasilisa", "mestnichestvo"]:
		_expect_eq("%s has a when-encountered ability" % id, _ability_registry.get_on_encounter_self(id).size(), 1)
	var ctx := _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	var bs_rec := _plain_card("backstitching", "resource")
	bs_rec.side = "runner"
	var bs := InstalledCard.make_runtime_instance(bs_rec, "", "rig", true)
	ctx.runner_rig.append(bs)
	tm._register_card_listeners(bs)
	var listens := false
	for l in (ctx._event_listeners.get("encounter_ice", []) as Array):
		if (l as Dictionary).get("card_instance_id", "") == bs.runtime_instance_id:
			listens = true
	_expect_eq("backstitching listens for encounter_ice", listens, true)

	for server in ["rd", "hq"]:
		var c2 := _make_ctx()
		c2.runner_decision_maker = _StubRunnerSpendsAll.new()
		var t2 := TurnManager.new(c2, _ability_registry)
		var wi_rec := _plain_card("wake_implant_v2a_jrj", "hardware")
		wi_rec.side = "runner"
		var wi := InstalledCard.make_runtime_instance(wi_rec, "", "rig", true)
		wi.add_counter("power", 2)
		c2.runner_rig.append(wi)
		t2._register_card_listeners(wi)
		await c2.notify_event("before_breach", {"server_id": server}, t2.interpreter)
		_expect_eq("wake implant, %s breach: extra accesses" % server,
			int(c2.run_modifiers.get("bonus_access", 0)), 2 if server == "rd" else 0)
		_expect_eq("wake implant, %s breach: counters left" % server, wi.get_counter("power"), 0 if server == "rd" else 2)
	_log("")


func _corp_card_in(ctx: GameContext, id: String, card_type: String, server_id: String,
		zone: String = "root") -> InstalledCard:
	var rec := _plain_card(id, card_type)
	if not ctx.servers.has(server_id):
		ctx.servers[server_id] = Server.make(server_id)
	var c := InstalledCard.make_runtime_instance(rec, server_id, zone, true)
	if zone == "ice":
		(ctx.servers[server_id] as Server).ice.append(c)
	else:
		(ctx.servers[server_id] as Server).root.append(c)
	return c


func _test_corp_turn_start_cards() -> void:
	_log("[b]Test 54[/b] — \"when your turn begins\" Corp cards fire")
	var ctx := _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	ctx.corp_credits = 3
	var refuge := _corp_card_in(ctx, "refuge_campaign", "asset", "remote_0")
	var bladder := _corp_card_in(ctx, "bladderwort", "asset", "remote_1")
	var vig := _corp_card_in(ctx, "ubiquitous_vig", "asset", "remote_2")
	vig.add_counter("advancement", 2)
	var env := _corp_card_in(ctx, "envelopment", "ice", "hq", "ice")
	env.add_counter("power", 4)
	_fill_grip(ctx, 3)
	for c in [refuge, bladder, vig, env]:
		tm._register_card_listeners(c)
	await ctx.notify_event("corp_turn_start", {}, tm.interpreter)
	# 3 + 2 (Refuge) + 1 (Bladderwort) + 2 (Vig) = 8, so Bladderwort's damage doesn't
	# fire if it resolves last; check the parts that don't depend on order.
	_expect_eq("credits gained: Refuge 2 + Bladderwort 1 + Vig 2", ctx.corp_credits, 8)
	_expect_eq("Envelopment loses a power counter", env.get_counter("power"), 3)
	var c2 := _make_ctx()
	var t2 := TurnManager.new(c2, _ability_registry)
	c2.corp_credits = 2
	_fill_grip(c2, 3)
	t2._register_card_listeners(_corp_card_in(c2, "bladderwort", "asset", "remote_0"))
	await c2.notify_event("corp_turn_start", {}, t2.interpreter)
	_expect_eq("Bladderwort at 3 credits: 1 net damage", c2.runner_hand.size(), 2)
	_log("")


class _StubRunnerLethe extends RefCounted:
	var mode := "bypass"
	func choose_encounter_action(encounter: EncounterState, ctx: GameContext) -> Dictionary:
		if mode == "bypass":
			ctx.run_modifiers["bypass_current_ice"] = true
		else:
			encounter.broken_indices = [0, 1]
		return {"type": "done"}
	func choose_jack_out(_ctx: GameContext) -> bool:
		return false
	func choose_trash(_card: CardRecord, _ctx: GameContext) -> bool:
		return false


class _StubCorpLethe extends RefCounted:
	func choose_rez(_card: InstalledCard, _ctx: GameContext) -> bool:
		return false
	func choose_card_from_hand(cards: Array, _ctx: GameContext, _opts: Dictionary = {}) -> Variant:
		return cards[cards.size() - 1] if not cards.is_empty() else null
	func choose_modes(_modes: Array, _n: int, _ctx: GameContext) -> Array:
		return [1]   # bottom of R&D / add to the bottom of R&D
	func choose_trash_from_rig(cards: Array, _ctx: GameContext) -> Variant:
		return cards[0]


func _test_lethe() -> void:
	_log("[b]Test 55[/b] — Lethe")
	for mode in ["bypass", "fully_break"]:
		var ctx := _make_ctx()
		var stub := _StubRunnerLethe.new()
		stub.mode = mode
		ctx.runner_decision_maker = stub
		ctx.corp_decision_maker = _StubCorpLethe.new()
		var remote := ctx.create_remote_server()
		var rec := _plain_card("lethe", "ice")
		rec.subtypes = ["sentry"]
		rec.strength = 6
		remote.install_ice(InstalledCard.make_runtime_instance(rec, remote.server_id, "ice", true))
		var machine := RunStateMachine.new(ctx, _ability_registry)
		ctx.set_meta("run_state_machine", machine)
		await machine.execute(remote.server_id)
		_expect_eq("%s: Runner takes 1 tag" % mode, ctx.runner_tags, 1)
		_expect_eq("%s: run successful" % mode, ctx.run_successful, true)
	var c2 := _make_ctx()
	c2.corp_decision_maker = _StubCorpLethe.new()
	var buried := _plain_card("old_ice", "ice")
	c2.corp_discard.append(buried)
	c2.corp_deck.append(_plain_card("rd_card", "asset"))
	var subs: Array = _ability_registry._abilities["lethe"]["subroutines"]
	var interp := tm_interpreter(c2)
	await interp.execute_subroutine(subs[0] as Dictionary, c2)
	_expect_eq("sub 1: card moved to the bottom of R&D", c2.corp_deck.back(), buried)
	var prog := _runner_program(c2, "some_program")
	await interp.execute_subroutine(subs[1] as Dictionary, c2)
	_expect_eq("sub 2: program back in the grip", c2.runner_rig.has(prog) == false and c2.runner_hand.size() == 1, true)
	_log("")


func _test_let_them_dream() -> void:
	_log("[b]Test 56[/b] — Let Them Dream")
	var ctx := _make_ctx()
	ctx.runner_score_area.append(_agenda("let_them_dream", 2))
	_expect_eq("worth 1 point in the Runner's score area", ctx.runner_agenda_points(), 1)
	var c2 := _make_ctx()
	c2.corp_decision_maker = _StubCorpLethe.new()
	var buried := _agenda("buried_agenda", 3)
	c2.corp_discard.append(buried)
	c2.corp_discard_facedown[buried.title] = true
	var on_score: Dictionary = _ability_registry._abilities["let_them_dream"]["on_score"]
	await tm_interpreter(c2).execute_trigger(on_score, c2)
	_expect_eq("agenda found in Archives goes to the bottom of R&D", c2.corp_deck.back(), buried)
	_expect_eq("no longer in Archives", c2.corp_discard.has(buried), false)
	_log("")


func _test_expendable_tocsin_and_eminent_domain() -> void:
	_log("[b]Test 57[/b] — expendable actions: Tocsin and Eminent Domain")
	var ctx := _make_ctx()
	ctx.active_player = "corp"
	ctx.corp_clicks = 3
	ctx.corp_credits = 5
	var tocsin := _plain_card("tocsin", "ice")
	ctx.corp_hand.append({"card_id": "tocsin", "card_record": tocsin})
	for spec in [["wall", "barrier"], ["guard", "sentry"], ["gate", "code_gate"]]:
		var r := _plain_card(spec[0], "ice")
		r.subtypes = [spec[1]]
		ctx.corp_deck.append(r)
	var tm := TurnManager.new(ctx, _ability_registry)
	var res: Dictionary = await tm._execute_action("corp", GameAction._make("use_hq_card", {"card_id": "tocsin"}))
	var names: Array = ctx.corp_hand.map(func(e): return (e as Dictionary).get("card_id", ""))
	_expect_eq("action accepted", res.get("ok", true), true)
	_expect_eq("barrier and sentry added to HQ", names.has("wall") and names.has("guard"), true)
	_expect_eq("code gate stays in R&D", ctx.corp_deck.size(), 1)
	_expect_eq("Tocsin trashed, 1 credit and 1 click paid",
		[ctx.corp_discard.has(tocsin), ctx.corp_credits, ctx.corp_clicks], [true, 4, 2])

	var c2 := _make_ctx()
	c2.active_player = "corp"
	c2.corp_clicks = 3
	c2.corp_credits = 2
	c2.corp_hand.append({"card_id": "eminent_domain", "card_record": _agenda("eminent_domain", 1)})
	var big := _plain_card("big_asset", "asset")
	big.cost = 6
	c2.corp_hand.append({"card_id": "big_asset", "card_record": big})
	var t2 := TurnManager.new(c2, _ability_registry)
	await t2._execute_action("corp", GameAction._make("use_hq_card", {"card_id": "eminent_domain"}))
	var placed: InstalledCard = null
	for s in c2.servers.values():
		for c in (s as Server).root:
			if (c as InstalledCard).card_id == "big_asset":
				placed = c
	_expect_eq("6-cost asset installed and rezzed", placed != null and placed.is_rezzed, true)
	_expect_eq("paid 1 for the action + 1 for the rez", c2.corp_credits, 0)
	_expect_eq("counts as an install from HQ", c2.corp_installed_from_hq_this_turn, 1)
	_log("")


class _StubCorpAlwaysYes extends RefCounted:
	func choose_optional_ability(_prompt: String, _ctx: GameContext) -> bool:
		return true


func _test_nuvem_sa() -> void:
	_log("[b]Test 58[/b] — Nuvem SA")
	var ctx := _make_ctx()
	ctx.corp_decision_maker = _StubCorpAlwaysYes.new()
	ctx.active_player = "corp"
	ctx.corp_credits = 0
	for i in 3:
		ctx.corp_deck.append(_plain_card("rd_%d" % i, "asset"))
	var tm := TurnManager.new(ctx, _ability_registry)
	tm._register_identity_listeners("identity_corp", "nuvem_sa_law_of_the_land")
	await ctx.notify_event("corp_plays_operation", {}, tm.interpreter)
	_expect_eq("operation: top card trashed, 2 credits", [ctx.corp_discard.size(), ctx.corp_credits], [1, 2])
	await ctx.notify_event("corp_expendable_action_resolved", {}, tm.interpreter)
	_expect_eq("expendable action: second trash, no more credits", [ctx.corp_discard.size(), ctx.corp_credits], [2, 2])
	ctx.once_per_turn_triggered.clear()
	ctx.active_player = "runner"
	await ctx.notify_event("corp_plays_operation", {}, tm.interpreter)
	_expect_eq("on the Runner's turn: trash, but no credits", [ctx.corp_discard.size(), ctx.corp_credits], [3, 2])
	_log("")


class _StubCorpCohort extends RefCounted:
	func choose_modes(_modes: Array, _n: int, _ctx: GameContext) -> Array:
		return [1]
	func choose_card_from_hand(cards: Array, _ctx: GameContext, _opts: Dictionary = {}) -> Variant:
		return cards[0] if not cards.is_empty() else null
	func choose_target(cands: Array, _c: Dictionary) -> Variant:
		return cands[0]


func _test_cohort_and_holo_man() -> void:
	_log("[b]Test 59[/b] — Cohort Guidance Program and The Holo Man")
	for has_facedown in [true, false]:
		var ctx := _make_ctx()
		ctx.corp_decision_maker = _StubCorpCohort.new()
		var tm := TurnManager.new(ctx, _ability_registry)
		var cohort := _corp_card_in(ctx, "cohort_guidance_program", "asset", "remote_0")
		var target := _corp_card_in(ctx, "some_asset", "asset", "remote_1")
		var buried := _plain_card("buried", "asset")
		ctx.corp_discard.append(buried)
		if has_facedown:
			ctx.corp_discard_facedown[buried.title] = true
		tm._register_card_listeners(cohort)
		await ctx.notify_event("corp_turn_start", {}, tm.interpreter)
		var label := "facedown card" if has_facedown else "no facedown card"
		_expect_eq("%s: turned faceup" % label, ctx.corp_discard_facedown.has(buried.title), false)
		var placed: int = cohort.get_counter("advancement") + target.get_counter("advancement")
		_expect_eq("%s: advancement counter placed" % label, placed, 1 if has_facedown else 0)

	for hq_installs in [0, 1]:
		var c2 := _make_ctx()
		c2.corp_decision_maker = _StubCorpCohort.new()
		var agenda := InstalledCard.make_runtime_instance(_agenda("target_agenda", 3), "remote_0", "root", true)
		c2.servers["remote_0"] = Server.make("remote_0")
		(c2.servers["remote_0"] as Server).root.append(agenda)
		var holo := _corp_card_in(c2, "the_holo_man", "upgrade", "remote_0")
		c2.corp_installed_from_hq_this_turn = hq_installs
		c2.current_event_data = {"card_instance_id": holo.runtime_instance_id}
		var eff: Array = _ability_registry._abilities["the_holo_man"]["click_action"]["effects"]
		await tm_interpreter(c2).execute_trigger({"effects": eff}, c2)
		_expect_eq("Holo Man, %d HQ installs this turn: counters" % hq_installs,
			agenda.get_counter("advancement"), 3 if hq_installs == 0 else 2)
	_log("")


func _test_misc_3_3c() -> void:
	_log("[b]Test 60[/b] — misc 3.3c")
	var ctx := _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	var et_rec := _plain_card("environmental_testing", "resource")
	et_rec.side = "runner"
	var et := InstalledCard.make_runtime_instance(et_rec, "", "rig", true)
	ctx.runner_rig.append(et)
	tm._register_card_listeners(et)
	var hw := _plain_card("some_hardware", "hardware")
	hw.side = "runner"
	var res_rec := _plain_card("some_resource", "resource")
	res_rec.side = "runner"
	for rec in [hw, res_rec]:
		var ic := InstalledCard.make_runtime_instance(rec, "", "rig", true)
		await ctx.notify_event("runner_installs_card", {"card": ic, "card_instance_id": ic.runtime_instance_id}, tm.interpreter)
	_expect_eq("Environmental Testing: counter for hardware, none for a resource", et.get_counter("power"), 1)
	_expect_eq("Distributed Tracing costs an extra click",
		int(_ability_registry._abilities["distributed_tracing"].get("additional_cost_clicks", 0)), 1)
	var checks := {"cohort_guidance_program": "modes", "valentina_ferreira_carvalho": "modes",
		"friend_of_a_friend": "choices", "no_free_lunch": "choices", "stoneship_chart_room": "choices",
		"coalescence": "choices", "solidarity_badge": "choices"}
	for card in checks:
		var found := [false]
		_find_param(_ability_registry._abilities[card], checks[card], found)
		_expect_eq("%s: %s under params" % [card, checks[card]], found[0], true)
	_log("")


func _find_param(node: Variant, key: String, found: Array) -> void:
	if node is Dictionary:
		var d := node as Dictionary
		if d.has("params") and (d["params"] is Dictionary) and (d["params"] as Dictionary).has(key):
			found[0] = true
		for v in d.values():
			_find_param(v, key, found)
	elif node is Array:
		for v in node:
			_find_param(v, key, found)


func _runner_card(ctx: GameContext, tm: TurnManager, id: String, card_type: String) -> InstalledCard:
	var rec := _plain_card(id, card_type)
	rec.side = "runner"
	var c := InstalledCard.make_runtime_instance(rec, "", "rig", true)
	ctx.runner_rig.append(c)
	tm._register_card_listeners(c)
	return c


class _StubRunnerPicks extends RefCounted:
	var mode := 0
	func choose_modes(_modes: Array, _n: int, _ctx: GameContext) -> Array:
		return [mode]
	func choose_card_from_hand(cards: Array, _ctx: GameContext, _opts: Dictionary = {}) -> Variant:
		return cards[0] if not cards.is_empty() else null
	func choose_optional_ability(_p: String, _ctx: GameContext) -> bool:
		return true
	func choose_trash_from_rig(cards: Array, _ctx: GameContext) -> Variant:
		return cards[0] if not cards.is_empty() else null


func _test_trickster_taka() -> void:
	_log("[b]Test 61[/b] — Trickster Taka")
	for mode in [0, 1]:
		var ctx := _make_ctx()
		var stub := _StubRunnerPicks.new()
		stub.mode = mode
		ctx.runner_decision_maker = stub
		var tm := TurnManager.new(ctx, _ability_registry)
		var taka := _runner_card(ctx, tm, "trickster_taka", "resource")
		await ctx.notify_event("runner_turn_start", {}, tm.interpreter)
		await ctx.notify_event("runner_steals_agenda", {}, tm.interpreter)
		_expect_eq("credits from turn start and a steal", taka.get_counter("recurring_credits"), 2)
		await ctx.notify_event("runner_turn_end", {}, tm.interpreter)
		_expect_eq("2 credits at turn end: nothing happens", [ctx.runner_tags, ctx.runner_rig.has(taka)], [0, true])
		await ctx.notify_event("runner_turn_start", {}, tm.interpreter)
		await ctx.notify_event("runner_turn_end", {}, tm.interpreter)
		var label := "take a tag" if mode == 0 else "trash Taka"
		_expect_eq("3 credits, %s" % label, [ctx.runner_tags, ctx.runner_rig.has(taka)],
			[1, true] if mode == 0 else [0, false])
	_log("")


func _test_self_is_installed_cards() -> void:
	_log("[b]Test 62[/b] — Marrow, Avgustina Ivanovskaya and Svyatogor Excavator fire")
	var ctx := _make_ctx()
	ctx.runner_decision_maker = _StubRunnerPicks.new()
	var tm := TurnManager.new(ctx, _ability_registry)
	for i in 4:
		ctx.corp_deck.append(_plain_card("rd_%d" % i, "asset"))
	_runner_card(ctx, tm, "marrow", "hardware")
	await ctx.notify_event("corp_scores_agenda", {}, tm.interpreter)
	_expect_eq("Marrow: sabotage 1 when the Corp scores", ctx.corp_discard.size(), 1)
	_runner_card(ctx, tm, "avgustina_ivanovskaya", "resource")
	await ctx.notify_event("runner_installs_virus", {}, tm.interpreter)
	await ctx.notify_event("runner_installs_virus", {}, tm.interpreter)
	_expect_eq("Avgustina: sabotage only for the first virus this turn", ctx.corp_discard.size(), 2)
	ctx.runner_credits = 0
	var victim := _runner_card(ctx, tm, "spare_resource", "resource")
	var svy := _runner_card(ctx, tm, "svyatogor_excavator", "program")
	await ctx.notify_event("runner_turn_start", {}, tm.interpreter)
	_expect_eq("Svyatogor: trashes another card for 3 credits",
		[ctx.runner_credits, ctx.runner_rig.has(svy), ctx.runner_rig.size() < 4], [3, true, true])
	_log("")


func _test_click_action_conditions_and_wizards_chest() -> void:
	_log("[b]Test 63[/b] — click-action conditions; The Wizard's Chest")
	var ctx := _make_ctx()
	ctx.active_player = "corp"
	ctx.corp_clicks = 3
	var tm := TurnManager.new(ctx, _ability_registry)
	var rem := InstalledCard.make_runtime_instance(_agenda("remastered_edition", 2), "", "score", true)
	ctx.corp_score_area.append(rem.card_record)
	ctx.corp_score_area_cards.append(rem)
	var no_counter: Dictionary = tm._validate_action("corp",
		GameAction.use_installed_card(rem.runtime_instance_id, "remastered_edition"))
	_expect_eq("Remastered Edition with no agenda counter: refused", no_counter.get("ok", true), false)
	rem.add_counter("agenda", 1)
	var with_counter: Dictionary = tm._validate_action("corp",
		GameAction.use_installed_card(rem.runtime_instance_id, "remastered_edition"))
	_expect_eq("with an agenda counter: allowed", with_counter.get("ok", false), true)

	var c2 := _make_ctx()
	c2.active_player = "runner"
	c2.runner_clicks = 2
	var stub := _StubRunnerPicks.new()
	stub.mode = 1   # program
	c2.runner_decision_maker = stub
	var t2 := TurnManager.new(c2, _ability_registry)
	var chest := _runner_card(c2, t2, "the_wizards_chest", "hardware")
	for spec in [["res_a", "resource"], ["prog_a", "program"], ["hw_a", "hardware"], ["prog_b", "program"], ["ev_a", "event"]]:
		var r := _plain_card(spec[0], spec[1])
		r.side = "runner"
		c2.runner_deck.append(r)
	var act := GameAction.use_installed_card(chest.runtime_instance_id, "the_wizards_chest")
	_expect_eq("Wizard's Chest without runs on all three centrals: refused",
		t2._validate_action("runner", act).get("ok", true), false)
	c2.runner_hq_successful_run_this_turn = true
	c2.runner_successful_run_on_rd_this_turn = true
	c2.runner_successful_run_on_archives_this_turn = true
	await t2._execute_action("runner", act)
	var rig_ids: Array = c2.runner_rig.map(func(c): return (c as InstalledCard).card_id)
	_expect_eq("chest trashed, first program installed", [rig_ids.has("the_wizards_chest"), rig_ids.has("prog_a")], [false, true])
	_expect_eq("other set-aside cards back in the stack", c2.runner_deck.size(), 4)
	_expect_eq("no click spent", c2.runner_clicks, 2)
	_log("")


func _test_voicepad_keiko_debbie() -> void:
	_log("[b]Test 64[/b] — Prepaid VoicePAD, Keiko, Debbie \"Downtown\" Moreira")
	var ctx := _make_ctx()
	ctx.active_player = "runner"
	ctx.runner_clicks = 2
	ctx.runner_credits = 0
	var tm := TurnManager.new(ctx, _ability_registry)
	var pad := _runner_card(ctx, tm, "prepaid_voicepad", "hardware")
	pad.add_counter("recurring_credits", 1)
	tm._register_card_listeners(pad)
	var ev := _plain_card("cheap_event", "event")
	ev.side = "runner"
	ev.cost = 1
	ctx.runner_hand.append({"card_id": ev.id, "card_record": ev})
	var res: Dictionary = await tm._execute_action("runner", GameAction.play_operation(ev))
	_expect_eq("1-credit event played with 0 credits", res.get("ok", true), true)
	_expect_eq("VoicePAD credit spent, own credits untouched", [pad.get_counter("recurring_credits"), ctx.runner_credits], [0, 0])

	var c2 := _make_ctx()
	var t2 := TurnManager.new(c2, _ability_registry)
	c2.runner_credits = 0
	_runner_card(c2, t2, "keiko", "resource")
	for i in 2:
		var comp := _plain_card("companion_%d" % i, "resource")
		comp.subtypes = ["companion"]
		var ic := InstalledCard.make_runtime_instance(comp, "", "rig", true)
		await c2.notify_event("runner_installs_card", {"card": ic, "card_instance_id": ic.runtime_instance_id}, t2.interpreter)
	_expect_eq("Keiko: 1 credit for the first companion install only", c2.runner_credits, 1)

	var debbie := _runner_card(c2, t2, "debbie_downtown_moreira", "resource")
	var run_ev := _plain_card("run_event", "event")
	run_ev.subtypes = ["run"]
	await c2.notify_event("runner_plays_event", {"card_record": run_ev}, t2.interpreter)
	_expect_eq("Debbie: 1 credit placed for a run event", debbie.get_counter("credits"), 1)
	_log("")


class _StubCorpSlowDiscard:
	func get_pre_click_rez_actions(_ctx: GameContext) -> Array:
		return []
	func choose_action(_ctx: GameContext) -> GameAction:
		return null
	func choose_discard_to_hand_limit(hand: Array, excess: int, _ctx: GameContext) -> Array:
		# Like a human Corp: the choice arrives a frame later.
		await Engine.get_main_loop().process_frame
		return hand.slice(0, excess)


func _test_corp_discard_is_awaited() -> void:
	_log("[b]Test 65[/b] — the Corp's discard finishes before the discard step ends")
	var ctx := _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	ctx.corp_decision_maker = _StubCorpSlowDiscard.new()
	ctx.corp_deck.append(_plain_card("deck_card", "asset"))
	ctx.runner_deck.append(_plain_card("runner_card", "event"))
	for i in 7:
		var r := _plain_card("hq_%d" % i, "asset")
		ctx.corp_hand.append({"card_id": r.id, "card_record": r})
	# Stand-in for a "when the discard step ends" card: it makes the Runner draw, which logs.
	ctx.register_listener("corp_discard_phase_ends", "test_discard_end_card",
		{"effects": [{"type": "draw_cards", "params": {"subject": "runner", "amount": 1}}]})
	await tm._corp_turn()
	var discard_at: int = _log_index(ctx, "to hand limit")
	var end_at: int = _log_index(ctx, "draws 1 card(s)")
	_expect_eq("both logged", discard_at >= 0 and end_at >= 0, true)
	_expect_eq("discard happens before the discard step ends", discard_at < end_at, true)
	_expect_eq("hand at the limit", ctx.corp_hand.size(), ctx.corp_max_hand_size())

	# Event data survives a nested event: an effect announces an event partway through,
	# then reads its own event data.
	var c2 := _make_ctx()
	var t2 := TurnManager.new(c2, _ability_registry)
	c2.register_listener("test_inner_event", "test_inner_card",
		{"effects": [{"type": "gain_credits", "params": {"subject": "corp", "amount": 1}}]})
	c2.current_event_data = {"agenda_id": "outer_agenda"}
	await c2.notify_event("test_inner_event", {"card_id": "inner"}, t2.interpreter)
	_expect_eq("outer event data restored after a nested event",
		c2.current_event_data.get("agenda_id", ""), "outer_agenda")
	_log("")


func _test_emitted_signals_are_declared() -> void:
	_log("[b]Test 66[/b] — every signal a script emits on itself is declared")
	if not FileAccess.file_exists("res://Scripts/Engine/AbilityInterpreter.gd"):
		_log("  (skipped: script sources not readable)")
		return
	var files: Array = []
	_collect_gd_files("res://Scripts", files)
	_collect_gd_files("res://Data", files)
	var emit_re := RegEx.create_from_string("(?<![\\w.])emit_signal\\(\\s*\"(\\w+)\"")
	var user_re := RegEx.create_from_string("add_user_signal\\(\\s*\"(\\w+)\"")
	var missing: Array = []
	for path in files:
		var src: String = FileAccess.get_file_as_string(path)
		if not src.contains("emit_signal("):
			continue
		var script: Script = load(path)
		if script == null:
			continue
		var declared: Dictionary = {}
		var s: Script = script
		while s != null:
			for sig in s.get_script_signal_list():
				declared[sig["name"]] = true
			s = s.get_base_script()
		for m in user_re.search_all(src):
			declared[m.get_string(1)] = true
		var native: StringName = script.get_instance_base_type()
		for m in emit_re.search_all(src):
			var sig_name: String = m.get_string(1)
			if not declared.has(sig_name) and not ClassDB.class_has_signal(native, sig_name):
				var entry := "%s: %s" % [path.get_file(), sig_name]
				if not missing.has(entry):
					missing.append(entry)
	_expect_eq("undeclared signals", missing, [])
	_log("  %d scripts scanned" % files.size())

	# TurnManager passes the interpreter's state-change signals on as its own.
	var ctx := _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	var heard: Array = []
	tm.credits_changed.connect(func(p, a): heard.append("credits:%s:%d" % [p, a]))
	tm.tags_changed.connect(func(t): heard.append("tags:%d" % t))
	tm.interpreter.emit_signal("credits_changed", "corp", 9)
	tm.interpreter.emit_signal("tags_changed", 2)
	_expect_eq("TurnManager forwards interpreter signals", heard, ["credits:corp:9", "tags:2"])
	_log("")


func _test_coverage_csvs_current() -> void:
	_log("[b]Test 67[/b] — the coverage CSVs match what the coverage auditor writes")
	if not FileAccess.file_exists("res://Scripts/Engine/AbilityInterpreter.gd"):
		_log("  (skipped: script sources not readable)")
		return
	var auditor_script: Script = load("res://Scripts/Tools/AICoverageAuditor.gd")
	var auditor: Node = auditor_script.new()
	var stale: Array = []
	var seen_ids: Dictionary = {}
	var set_paths: Array = auditor_script.set_csv_paths()
	for set_path in set_paths:
		var expected: Array = auditor.audit_set(set_path, _ability_registry)
		var committed: Array = _read_csv_rows(auditor_script.coverage_path_for(set_path))
		var name: String = set_path.get_file().get_basename()
		for row in expected.slice(1):
			seen_ids[row[1]] = true
		if committed.is_empty() or committed[0] != PackedStringArray(expected[0]):
			stale.append("%s: missing or old header" % name)
			continue
		var by_id: Dictionary = {}
		for row in committed.slice(1):
			by_id[row[1]] = row
		for row in expected.slice(1):
			if not by_id.has(row[1]):
				stale.append("%s: no row for %s" % [name, row[1]])
			elif by_id[row[1]] != PackedStringArray(row):
				stale.append("%s: %s differs" % [name, row[1]])
		if committed.size() != expected.size():
			stale.append("%s: %d rows, expected %d" % [name, committed.size() - 1, expected.size() - 1])
	auditor.free()
	_expect_eq("coverage CSVs out of date (rerun the auditor with --all)", stale, [])
	var unknown_limits: Array = []
	for id in auditor_script.RULES_LIMITS:
		if not seen_ids.has(id):
			unknown_limits.append(id)
	_expect_eq("RULES_LIMITS entries that match no card", unknown_limits, [])
	_log("  %d sets, %d cards checked" % [set_paths.size(), seen_ids.size()])
	_log("")


func _read_csv_rows(path: String) -> Array:
	var rows: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return rows
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() == 1 and row[0] == "":
			continue
		rows.append(row)
	return rows


class _StubCorpCardText extends RefCounted:
	var mode := 0
	func choose_modes(_modes: Array, _n: int, _ctx: GameContext) -> Array:
		return [mode]
	func choose_target(pool: Array, _opts: Dictionary = {}) -> Variant:
		return pool[0] if not pool.is_empty() else null
	func choose_card_from_hand(cards: Array, _ctx: GameContext, _opts: Dictionary = {}) -> Variant:
		return cards[0] if not cards.is_empty() else null


func _run_own(interp: AbilityInterpreter, ctx: GameContext, card: InstalledCard, trigger: Dictionary) -> void:
	ctx.current_event_data = {"card_instance_id": card.runtime_instance_id, "card": card}
	await interp.execute_trigger(trigger, ctx)
	ctx.current_event_data = {}


func _test_system_gateway_card_text() -> void:
	_log("[b]Test 68[/b] — System Gateway cards do what their text says (plan step 3.7a)")
	var ctx := _make_ctx()
	var tm := TurnManager.new(ctx, _ability_registry)
	var interp := tm.interpreter
	var corp := _StubCorpCardText.new()
	ctx.corp_decision_maker = corp

	# Cleaver: 1 credit breaks up to 2 barrier subroutines.
	ctx.runner_credits = 10
	var cleaver := _runner_program(ctx, "cleaver")
	var wall := _ice_card("test_barrier", ["barrier"], 0, "hq")
	var subs: Array = []
	for i in 3:
		subs.append({"label": "End the run.", "effects": [{"type": "end_run"}]})
	var enc := EncounterState.make(wall, subs, [cleaver], ctx)
	for i in 3:
		await interp.process_encounter_action(
			{"type": "break_subroutine", "card_id": "cleaver", "sub_index": i}, enc, ctx, _ability_registry)
	_expect_eq("cleaver: 3 subs for 2 credits", ctx.runner_credits, 8)
	_expect_eq("cleaver: all broken", enc.all_broken(), true)
	_expect_eq("buzzsaw breaks code gates", (_ability_registry.get_break_for_ice("buzzsaw", ["code_gate"]) != null), true)
	_expect_eq("echelon breaks sentries", (_ability_registry.get_break_for_ice("echelon", ["sentry"]) != null), true)

	# Pharos +5 at 3 advancement counters; Palisade +2 only in a remote.
	var pharos := _ice_card("pharos", ["barrier"], 3, "hq")
	pharos.add_counter("advancement", 3)
	_expect_eq("pharos: +5 strength at 3 counters", EncounterState.make(pharos, [], [], ctx).effective_ice_strength(), 8)
	var remote := ctx.create_remote_server()
	var pal_r := _ice_card("palisade", ["barrier"], 2, remote.server_id)
	var pal_h := _ice_card("palisade", ["barrier"], 2, "hq")
	_expect_eq("palisade: +2 in a remote", EncounterState.make(pal_r, [], [], ctx).effective_ice_strength(), 4)
	_expect_eq("palisade: no bonus on HQ", EncounterState.make(pal_h, [], [], ctx).effective_ice_strength(), 2)

	# Ballista: one subroutine, "trash 1 installed program or end the run".
	var ballista_subs: Array = _ability_registry.get_subroutines("ballista")
	_expect_eq("ballista: one subroutine", ballista_subs.size(), 1)
	ctx.run_ended = false
	corp.mode = 0
	await interp.execute_subroutine(ballista_subs[0] as Dictionary, ctx)
	_expect_eq("ballista: a program installed -> the Corp trashes it", ctx.runner_rig.has(cleaver), false)
	_expect_eq("ballista: ...and the run goes on", ctx.run_ended, false)
	await interp.execute_subroutine(ballista_subs[0] as Dictionary, ctx)
	_expect_eq("ballista: no program -> end the run", ctx.run_ended, true)

	# Ansel 1.0: trash any installed Runner card; install from HQ or Archives, paying.
	var ansel_subs: Array = _ability_registry.get_subroutines("ansel_1_0")
	var deck := _runner_card(ctx, tm, "test_hardware", "hardware")
	await interp.execute_subroutine(ansel_subs[0] as Dictionary, ctx)
	_expect_eq("ansel 1.0: trashes hardware too", ctx.runner_rig.has(deck), false)
	var hq_srv := ctx.get_server("hq")
	hq_srv.install_ice(_ice_card("test_outer", ["barrier"], 1, "hq"))
	ctx.run_active = true
	ctx.run_target_server = "hq"
	ctx.corp_credits = 3
	ctx.corp_discard.append(_plain_card("test_new_ice", "ice"))
	await interp.execute_subroutine(ansel_subs[1] as Dictionary, ctx)
	_expect_eq("ansel 1.0: installs ice from Archives on the run's server", hq_srv.ice.size(), 2)
	_expect_eq("ansel 1.0: pays the install cost", ctx.corp_credits, 2)
	ctx.runner_cannot_steal_or_trash_this_run = false
	await interp.execute_subroutine(ansel_subs[2] as Dictionary, ctx)
	_expect_eq("ansel 1.0: no steals or trashes this run", ctx.runner_cannot_steal_or_trash_this_run, true)
	ctx.run_active = false

	# Tithe: 1 net damage, then the Corp gains 1.
	var tithe_subs: Array = _ability_registry.get_subroutines("tithe")
	_fill_grip(ctx, 3)
	ctx.corp_credits = 0
	await interp.execute_subroutine(tithe_subs[0] as Dictionary, ctx)
	await interp.execute_subroutine(tithe_subs[1] as Dictionary, ctx)
	_expect_eq("tithe: 1 net damage", ctx.runner_hand.size(), 2)
	_expect_eq("tithe: Corp gains 1", ctx.corp_credits, 1)

	# Orbital Superiority: 1 tag if untagged, 4 meat if tagged.
	var orbital: Dictionary = _ability_registry.get_on_score("orbital_superiority")
	ctx.runner_tags = 0
	_fill_grip(ctx, 5)
	await interp.execute_trigger(orbital, ctx)
	_expect_eq("orbital: untagged -> 1 tag", ctx.runner_tags, 1)
	_expect_eq("orbital: ...and no damage", ctx.runner_hand.size(), 5)
	await interp.execute_trigger(orbital, ctx)
	_expect_eq("orbital: tagged -> 4 meat damage", ctx.runner_hand.size(), 1)

	# Hand size and MU: T400 (+1 MU, +1 hand size), HB: Precision Design (+1 Corp hand size).
	var mu_before: int = ctx.runner_total_mu()
	var hs_before: int = ctx.runner_max_hand_size()
	_runner_card(ctx, tm, "t400_memory_diamond", "hardware")
	_expect_eq("t400: +1 MU", ctx.runner_total_mu(), mu_before + 1)
	_expect_eq("t400: +1 hand size", ctx.runner_max_hand_size(), hs_before + 1)
	tm._register_identity_listeners("identity_corp", "haas_bioroid_precision_design")
	_expect_eq("hb precision design: Corp hand size 6", ctx.corp_max_hand_size(), 6)

	# Smartware Distributor: click places 3; the Runner's turn start takes 1.
	var smart := _runner_card(ctx, tm, "smartware_distributor", "resource")
	await _run_own(interp, ctx, smart, _ability_registry._abilities["smartware_distributor"]["click_action"])
	_expect_eq("smartware: click places 3", smart.get_counter("credits"), 3)
	ctx.runner_credits = 0
	await ctx.notify_event("runner_turn_start", {}, interp)
	_expect_eq("smartware: turn start takes 1", ctx.runner_credits, 1)
	_expect_eq("smartware: 2 left", smart.get_counter("credits"), 2)

	# Tranquilizer: a counter per Runner turn; derezzes its host at 3.
	var host := _ice_card("test_host", ["barrier"], 1, "hq")
	hq_srv.install_ice(host)
	var tranq := _runner_card(ctx, tm, "tranquilizer", "program")
	tranq.hosted_on_id = host.runtime_instance_id
	for i in 2:
		await ctx.notify_event("runner_turn_start", {}, interp)
	_expect_eq("tranquilizer: 2 counters, host still rezzed", host.is_rezzed, true)
	await ctx.notify_event("runner_turn_start", {}, interp)
	_expect_eq("tranquilizer: derezzes host at 3", host.is_rezzed, false)
	_expect_eq("tranquilizer: not trashed", ctx.runner_rig.has(tranq), true)

	# Events: Government Subsidy gains 15; Creative Commission loses a click now.
	ctx.corp_credits = 0
	await interp.execute_trigger(_ability_registry.get_on_play("government_subsidy"), ctx)
	_expect_eq("government subsidy: 15", ctx.corp_credits, 15)
	ctx.runner_clicks = 3
	ctx.runner_credits = 0
	await interp.execute_trigger(_ability_registry.get_on_play("creative_commission"), ctx)
	_expect_eq("creative commission: gain 5", ctx.runner_credits, 5)
	_expect_eq("creative commission: lose a click now", ctx.runner_clicks, 2)

	# Weyland: Built to Last — 2 credits each time a card with no counters is advanced.
	var w := _make_ctx()
	var wtm := TurnManager.new(w, _ability_registry)
	wtm._register_identity_listeners("identity_corp", "weyland_consortium_built_to_last")
	w.corp_credits = 0
	await w.notify_event("on_advance", {"card_id": "a", "counters": 1}, wtm.interpreter)
	await w.notify_event("on_advance", {"card_id": "a", "counters": 2}, wtm.interpreter)
	await w.notify_event("on_advance", {"card_id": "b", "counters": 1}, wtm.interpreter)
	_expect_eq("built to last: 2 per card advanced from 0, twice in a turn", w.corp_credits, 4)

	# Malapert Data Vault: a non-agenda card from R&D, only for scores from its server.
	var m := _make_ctx()
	m.corp_decision_maker = _StubCorpCardText.new()
	var mtm := TurnManager.new(m, _ability_registry)
	var msrv := m.create_remote_server()
	var vault := InstalledCard.make_runtime_instance(_plain_card("malapert_data_vault", "upgrade"),
		msrv.server_id, "root", true)
	msrv.install_in_root(vault)
	mtm._register_card_listeners(vault)
	m.corp_deck.append(_agenda("test_agenda", 2))
	m.corp_deck.append(_plain_card("test_operation", "operation"))
	await m.notify_event("corp_scores_agenda", {"agenda_id": "x", "server_id": "hq"}, mtm.interpreter)
	_expect_eq("malapert: nothing for a score elsewhere", m.corp_hand.size(), 0)
	await m.notify_event("corp_scores_agenda", {"agenda_id": "x", "server_id": msrv.server_id}, mtm.interpreter)
	_expect_eq("malapert: one card to HQ", m.corp_hand.size(), 1)
	_expect_eq("malapert: never an agenda", (m.corp_hand[0] as Dictionary).get("card_id", ""), "test_operation")
	_log("")


func _collect_gd_files(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for d in dir.get_directories():
		_collect_gd_files(dir_path.path_join(d), out)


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


func _log_index(ctx: GameContext, needle: String) -> int:
	for i in ctx.event_log.size():
		if needle in (ctx.event_log[i] as String):
			return i
	return -1


func _plain_card(id: String, card_type: String) -> CardRecord:
	var r := CardRecord.new()
	r.id        = id
	r.title     = id
	r.card_type = card_type
	r.side      = "corp"
	return r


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

class _CorpAIAcceptsOptional extends CorpTurnAI:
	func choose_optional_ability(_prompt: String, _ctx: GameContext) -> bool:
		return true


class _StubCorpLogsRezWindow:
	var actions_asked: int = 0
	func get_pre_click_rez_actions(ctx: GameContext) -> Array:
		ctx.send_log("REZ WINDOW")
		return []
	func choose_action(_ctx: GameContext) -> GameAction:
		actions_asked += 1
		return null   # end the action phase


class _StubRunnerGainCredits:
	func choose_action(_ctx: GameContext) -> GameAction:
		return GameAction.gain_credits()

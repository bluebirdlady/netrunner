# Plan: Fixing the 2026-12-28 Audit Findings

## Goal

Work through every finding in the repo audit
(https://claude.ai/artifact/2sLoPzuLCjMn44S2cHYnwE, written against commit 738b978) in an
order where each fix can be measured cleanly. IDs below (A1–A12, G1–G12) are the audit's.

## Ordering principle

The AI is judged by self-play, and self-play runs on the engine. So:

1. Make the game end correctly (win/loss rules), starting with the empty-grip bug.
2. Make self-play reproducible and measurable, so every later change has a before/after.
3. Fix engine bugs that distort self-play games (crashes, missing identity abilities, silent no-ops).
4. Fix the Corp AI's model: evaluator, Runner model, rollouts, ICE.
5. Fix the Runner AI: hidden information, value scale, jack-out.
6. Finish the special-purpose planners (kill window, fast advance, strategic rez).
7. Rebuild the tuner. Only now are its measurements worth optimising.
8. Clean up: dead code, structural debt, remaining hygiene.

Tuning before step 7 is wasted effort: every number would be measured on a broken model.

## Working conventions

- **One commit per step**, each with its regression test. Run the headless test suite (built in
  step 1.1) before every commit.
- **Self-play checkpoint at the end of each phase** from Phase 2 on: the same seeded batch over
  the five tuner matchups (`tuner/weights_config.json`), recorded in
  `Planning/audit_fix_log.md` (win rate per side, mean game length, end-reason breakdown).
  A phase is done when its gate below is met.
- Line numbers below are as of 738b978 and will drift; search for the code they name.
- Commit to `main` as usual, or a branch per phase if you'd rather review each phase as a PR.

---

## Phase 1 — Win and loss rules

### 1.1 Remove the empty-grip loss (A5) — first step

- **Test harness first.** Add a headless test entry point (`Scripts/Tests/run_all.gd` plus a
  scene, run as `godot --headless --path . res://Scenes/Test/RunAll.tscn`). It runs the existing
  test scripts' bodies without the button, prints pass/fail counts, and exits non-zero on any
  failure. Make the tests build their card cache themselves when `user://` has none, so they
  pass on a fresh clone. Every later step adds its tests here.
- **Fix.** Delete the empty-grip check in `TurnManager._check_win_conditions`
  (`Scripts/Engine/TurnManager.gd:2468-2470`). Real flatlines already end the game in
  `AbilityInterpreter.gd:17244-17249` when damage exceeds the grip.
- **Tests.** A Runner who starts a turn with 0 cards keeps playing; 2 damage on a 1-card grip
  flatlines; 1 damage on a 1-card grip doesn't.
- **Done when** the tests pass and a 20-game batch has no "flatlined (empty grip)" endings.
- **Result (2026-12-28):** done. Runner: `godot --headless --path . res://Scenes/Test/RunAllTests.tscn`
  (`-- --only RulesTest,RunTest` to pick suites). New `Scripts/Tests/RulesTest.gd` (8 checks)
  passes. A 20-game batch (4 per tuner matchup) had no empty-grip endings; 3 of 20 ended with the
  Corp decking (A3). The first headless run exposed 27 failing tests that predate this step,
  now step 1.1b.

### 1.1b Repair the stale tests

The suite isn't a usable gate until it's green. Failures found on the first headless run, all
present before 1.1:

- `RunTest` (2), `CorpAITest` (6): their stub Runner decision makers lack
  `choose_encounter_action`, which `RunStateMachine` now calls. Update the stubs to the current
  decision-maker interface.
- `AbilityTest` (1): "runner_hand size after 5 damage: expected 1, got 6". Check whether the test
  or the damage effect is wrong.
- `GameContextTest` (18): one timing check ("avg per-sim time under 5 ms") and 17 Corp AI choice
  expectations that now get `gain_credits`. Decide case by case whether the expectation is stale
  or the AI regressed; the timing check should become a report, not a pass/fail.
- `TurnManagerTest.tscn` and `GameContextTest.tscn` point at each other's scripts. Swap them
  back (the headless runner builds suites from the scripts, so it isn't affected).
- **Result (2026-12-28):** done. Suite: 227 passed, 0 failed, 4 known failures, no script errors.
  - `RunTest`, `CorpAITest`: stubs moved to `choose_encounter_action`; RunTest's break test
    now uses a real breaker (Cleaver). CorpAITest's run tests use `CorpTurnAI`, which answers
    the run's rez windows; a bare `CorpRunAI` no longer does. The old "hold Palisade and let a
    2-point agenda be stolen to protect the credit floor" expectation was stale: the AI now
    rezzes below the floor to save an agenda, and there are separate tests for both cases.
  - `AbilityTest`: Urtica Cipher reads the accessed card from `ctx.current_event_data`, and
    the Corp's 2cr payment is a choice; the test now supplies both.
  - `GameContextTest`: the Corp AI tests gave the Corp 0 clicks, so the whole-turn planner had
    nothing to plan. Neurospike tests now score an agenda first (Spike damage = points scored
    this turn). The trap-advance test was dropped (its expectation isn't a rule of good play).
    The agenda-placement test no longer has spare ice in hand. Tests 18 and 19 (install an
    upgrade into the iced agenda remote) are correct but fail because of A9; they are marked
    as known failures and will fail as "unexpected pass" once step 4.6 fixes it. The per-sim
    timing check is now reported, not checked.
  - Known failures: `_expect_eq_known_failure` in `GameContextTest.gd`; `RunAllTests` reports
    them separately and doesn't fail on them.
  - Added `Scripts/Tests/RulesTest.tscn`; swapped the two mislabelled scene files.
- Note for anyone running headless: after pulling a new `class_name` script, run
  `godot --headless --path . --import` once to refresh `.godot/`'s class cache, or scripts that
  use the new class fail to parse.

### 1.2 One win-check helper (G7)

- Add `GameContext.check_win()` (or a TurnManager method the engine can reach) that applies
  `corp_points_to_win()` (Issuaq's lower threshold), the Runner's 7 points and the
  assassination-agenda win, and declares a draw when both sides cross a threshold together.
- Replace the ~13 copy-pasted checks (e.g. `AbilityInterpreter.gd:4222`, `:11091`,
  `RunStateMachine.gd:1735`). `grep agenda_points_to_win` finds them.
- **Tests:** Issuaq wins at its lowered threshold through a non-standard scoring path;
  simultaneous threshold crossing is a draw.
- **Result (2026-12-29):** done. Suite: 241 passed, 0 failed, 4 known failures.
  - `GameContext.check_win()` decides every score-based win: the Corp at `corp_points_to_win()`,
    the Runner at `agenda_points_to_win` or 3 assassination agendas, and a draw when both meet a
    condition together. This is confirmed by Comprehensive Rules 1.7.1a: "If both players would
    simultaneously satisfy their win conditions, the game ends in a draw."
  - `GameContext.end_game(winner, reason)` records `win_reason`; the first ending stands.
    Flatlines, decking and Superdeep Borehole's `win_game` go through it, and TurnManager's
    `game_over` signal now carries the real reason.
  - All 13 inline checks are replaced. Khusyuk used a hard-coded 7, which was wrong in
    6-point starter games.
  - A steal now checks for a win before its "when stolen" triggers resolve. Before this, a
    Thule flatline after a winning steal only went to the Runner because the later points
    check overwrote the winner.
  - The UIs show "DRAW" and the Corp's real threshold. CorpTurnAI (Backroom Machinations,
    Regenesis) and RunnerThreatModel read `corp_points_to_win()`. CorpTurnAI previously read
    the non-existent `ctx.corp_score`, which errors at runtime.
  - Campaign mode counts a draw as a Runner loss (`Main.gd` passes `winner == "runner"`).
  - RulesTest tests 5-9: Issuaq via score-from-HQ, the draw (signalled once), the 6-point
    Runner threshold, the first ending stands, and a steal win beating Thule.
  - Self-play, 20 games (4 per tuner matchup): Runner 18, Corp 2, no draws. Endings: 15 by
    Runner agenda points, 4 by Corp decking, 1 by flatline. Script errors: 14 from 3.5b (Lat
    matchup) and 2 from the new 3.5c; none from this change.

### 1.3 One draw function with the decking loss (G5)

- Add a single `draw_cards(side, n)` path. When the Corp must draw from an empty R&D, the Corp
  loses. Route click draws, the mandatory draw and the ~29 direct `deck.pop_*` sites through it.
- **Tests:** a card-effect draw from empty R&D ends the game; Runner draws from an empty stack
  do nothing (no loss).
- **Result (2026-12-29):** done. Suite: 252 passed, 0 failed, 4 known failures.
  - `GameContext.draw_cards(side, n)` draws one card at a time. When the Corp must draw from an
    empty R&D, `end_game("runner", ...)` is called (rule 1.7.2c), so drawing 2 from a 1-card
    R&D draws 1 and then loses. The Runner just stops at an empty stack.
  - Routed through it: the click draw, the mandatory draw, Verbal Plasticity, the generic
    `draw_cards` effect (`_draw_cards`), Nico Campaign, Simulation Reset, Charlotte Cacador,
    Umbrella (both sides), Abaasy, Esâ Afontov, Amanuensis and Gourmand.
  - Two Runner bugs fixed along the way: Esâ Afontov drew from the bottom of the stack, and
    Amanuensis cast stack cards to `Dictionary`, adding nulls to the grip.
  - The audit's "29 pop sites" count includes mills, reveals, set-asides (Deep Dive,
    Cataloguer, AU Co., Sabotage, Basalt Spire), Malapert (moves a card to HQ, not a draw),
    and opening hands and mulligans (Main.gd, SelfPlayRunner.gd). None of these are draws.
  - Optional draws stay safe: `draw_cards_optional` and Umbrella check the deck first.
    Fully Operational still lets the Corp choose "draw 2" from a short R&D, which loses under
    the rules. Making the AI avoid that is Phase 4 work (see 4.4).
  - RulesTest tests 10-13: an effect draw from an empty R&D, draw 2 from a 1-card R&D, the
    mandatory draw (signalled once), and Runner draws from an empty stack.
  - Self-play turned up a gap: when an effect ended the game outside a win check (here, a
    turn-start draw from an empty R&D), `run_game` left its loop without emitting `game_over`,
    so self-play recorded the game as "?" with no winner. `run_game` now runs
    `_check_win_conditions()` once after the loop (RulesTest test 14).
  - Self-play after the fix, 20 games: every game recorded a result. Runner 19, Corp 1. Endings:
    15 Runner agenda points, 4 Corp decking (all HB vs Lat), 1 Corp agenda points. Script errors
    are only from 3.5b (13) and 3.5c (1).
  - Still open: after a mid-turn ending, the rest of that turn's steps still run (the log
    shows the Corp rezzing a card after decking). It doesn't change the result. Fold it into
    1.5, which reorders the turn steps anyway.

### 1.4 Flatline timing (G8)

- Damage still flatlines the moment it exceeds the grip. Core damage lowers max hand size, which
  is checked only at the Runner's discard step: a max hand size below 0 there is a flatline.
  Move the immediate check at `AbilityInterpreter.gd:17271` / `TurnManager.gd:356` there, and
  cover the other ways max hand size can drop.
- **Tests:** core damage to max hand size −1 mid-turn doesn't end the game until the discard step.
- **Result (2026-12-29):** done. Suite: 260 passed, 0 failed, 4 known failures.
  - Rule 1.7.2b, verbatim: "The Runner is also flatlined if, at the beginning of their discard
    step, their maximum hand size is less than 0."
  - `_deal_damage` no longer flatlines on a max hand size below 0. It logs a warning instead.
    Damage greater than the grip still flatlines at once.
  - `TurnManager._runner_discard_to_hand_limit` checks max hand size first and ends the game
    there. This one check covers every way max hand size can drop (core damage, Keeling, a
    lost bonus), and a Runner who raises it again during the turn survives.
  - No AI code assumed the old immediate flatline.
  - RulesTest tests 15-17: core damage to −1 mid-turn, a full Runner turn at −1 (the actions
    run, then the flatline is signalled once), and a max hand size raised back to 0.
  - Self-play, 20 games: Runner 15, Corp 5. Endings: 11 Runner agenda points, 6 Corp decking,
    2 Corp agenda points, 1 damage flatline. No game hit the hand-size flatline. Script errors
    are only from known later steps: 3.5b (13), 3.5c (4) and 3.1 (1, Big Deal's
    `ctx.corp_score`, now at line 9369).

### 1.5 Corp turn-start order (G6)

- Reorder `TurnManager.gd:167-177` to rule 5.6.1: gain allotted clicks, rez window /
  turn-start triggers, then the mandatory draw.
- **Test:** a turn-start trigger fires before the mandatory draw.
- Also stop a turn's remaining steps once the game has ended mid-turn (found in step 1.3:
  the Corp rezzed a card after decking). **Test:** nothing runs after a turn-start ending.
- **Result (2026-12-29):** done. Suite: 266 passed, 0 failed, 4 known failures.
  - Rule 5.6.1, verbatim: (a) "The Corp gains their allotted clicks", (b) "A paid ability
    window occurs, in which players may use paid abilities, the Corp may rez non-ice cards, and
    the Corp may score agendas", (c) "The Corp's recurring credits (recurring) refill", (d) "The
    Corp's turn formally begins", (e) "The Corp performs their mandatory draw."
  - `_corp_turn` now runs these steps in order: the pre-click rez window, then
    `corp_turn_start` (where recurring credits and turn-begins abilities fire), then the
    mandatory draw. It used to draw first and rez last. Each step checks `game_over` first,
    and the turn returns before the action and discard phases once the game has ended.
  - The Runner's turn already stopped at a game over: the action loop and both end-of-turn
    steps check for it.
  - Not covered: rule 5.7.1 also gives the Corp rez windows at the start of the Runner's
    turn (b and e). The engine has none, so the Corp can rez non-ice cards then only through
    run windows. This is an AI-capability gap rather than a wrong result. Revisit with 6.3.
  - RulesTest tests 18-19: the draw phase order (logged rez window, then trigger, then draw),
    and a turn-start ending that skips the mandatory draw and the action phase.

**Phase 1 gate:** headless suite green; a 20-game batch completes with no empty-grip endings and
no script errors in the log.

**Phase 1 gate check (2026-12-29):** the suite is green (266 passed, 4 known failures), and the
20-game batch had no empty-grip endings and recorded a result for every game. Runner 17, Corp 3.
Endings: 12 Runner agenda points, 5 Corp decking, 3 damage flatlines. The "no script errors"
condition is **not met**: there were 10 errors, all from step 3.5b (`SimRunnerAI.choose_modes`,
`AbilityInterpreter.gd:1063`, Lat matchup). Earlier batches also showed 3.5c and 3.1 errors,
which didn't come up in this run.
After 3.5b was fixed, a rerun had no 3.5b errors but 2 from 3.5c, so the condition is still
not met.
After 3.5c was also fixed: **gate met.** The suite is green (274 passed, 4 known failures),
and the 20-game batch had no empty-grip endings, a result for every game and **no script
errors**. Runner 15, Corp 5. Endings: 11 Runner agenda points, 4 Corp decking (all HB vs Lat),
4 Corp agenda points, 1 damage flatline. No three-argument path (Moon Pool, Ob, ...) came up in
this batch, so 3.5c is covered by RulesTest test 21. The step 3.1 crash (Big Deal) also didn't
come up, and it can still appear until 3.1 is done.

---

## Phase 2 — Reproducible measurement

### 2.1 Seeded randomness (G11)

- One `RandomNumberGenerator` per game, owned by `GameContext`, seeded from a `--seed` argument
  (random and printed when absent). Replace the ~100 bare `randi()` / `shuffle()` calls with it.
  Simulations get their own RNG derived from it, so AI search never shifts the real game's draws.
- `SelfPlay.tscn` takes `--seed-base N`; game *i* uses seed `N + i`.
- **Test:** the same seed and weights give an identical game log twice.
- **Result (2026-12-29):** done. Suite: 280 passed, 0 failed, 4 known failures.
  - `GameContext` has `rng`, `rng_seed`, `seed_rng(n)` and `shuffle(arr)`, a Fisher-Yates
    shuffle on `rng`. Godot's `Array.shuffle()` can't take a generator.
  - Engine randomness uses it: 27 `randi()`, 1 `randf()` and 55 shuffles in
    AbilityInterpreter, plus RunStateMachine, TurnManager, and the deck and mulligan shuffles in
    Main.gd and SelfPlayRunner.
  - `clone_for_sim()` seeds each clone from `hash([rng_seed, clone count])`, so AI search never
    touches the game's rng.
  - AI randomness (MCTS, DeterminizationSampler, CorpTurnAI, SimRunnerAI) stays on Godot's
    global generator. SelfPlayRunner reseeds it per game with `hash(["ai", seed])`, so the AI's
    choices replay too. MCTS uses a fixed iteration count; its timer only decides whether to
    log "slow search".
  - SelfPlay: `--seed N` (alias `--seed-base`). Game *i* uses `N + i`. Without it a random base
    is chosen and printed, and each game's result line shows its seed. Main.gd seeds UI games
    randomly and prints the seed.
  - Replay check: two runs of `--seed 4242` (NBN vs Zahya, with the tuner weights) gave
    byte-identical game logs once timing lines were removed. Seed 777 gave a different game.
  - Not covered: TournamentState's campaign-bracket shuffles stay on the global generator,
    since they aren't part of a game. Instance ids still include the clock time (step 2.2).
    They didn't break the replay because they don't reach the log or decide anything there.
  - RulesTest tests 22-23: seeded shuffles and picks replay, and cloning leaves the game rng
    alone.

### 2.2 Unique instance ids (G12)

- Replace the milliseconds + `randi() % 1000` id in `InstalledCard.gd:54` with a per-game counter,
  so `register_listener` (`GameContext.gd:824`) never drops a card on a collision. This is also
  needed for 2.1's identical-replay test.
- **Result (2026-12-29):** done. Suite: 284 passed, 0 failed, 4 known failures.
  - `InstalledCard.next_instance_id(prefix)` uses a static counter, giving `<prefix>_<n>`.
    `make_runtime_instance` uses it instead of milliseconds + `randi() % 1000`, which collided
    when cards were made in the same millisecond. `reset_instance_ids()` runs at game setup in
    SelfPlayRunner and Main.gd.
  - The 12 listener and instance ids that card effects built from `ctx.rng.randi()` (Stargate,
    Khusyuk, Trick Shot, Joy Ride, ...) use the counter too. Making an id no longer consumes
    the game's random numbers.
  - Nothing parses the id format. The fixed identity ids (`identity_runner`, ...) are unchanged.
  - Replay checks: seed 4242 run twice gave identical logs (242 lines). Game 2 of a
    `--seed 500 --batch 2` run matched a lone `--seed 501` game line for line (225 lines), so
    any game in a batch can be replayed alone.
  - RulesTest tests 24-25: 2,000 instances made at once are all unique, two copies of a card
    both register listeners, and ids repeat after a reset.

### 2.3 Complete simulation clones (G10)

- Make `GameContext.clone_for_sim` (`:1672`) copy fields generically (iterate the property list,
  deep-copying arrays and dictionaries), with an explicit skip list for references that shouldn't
  be copied. Restore `installed_turn` in `InstalledCard.clone`.
- **Test:** fails if any `GameContext` property isn't copied or listed as skipped, so new fields
  can't silently fall out of simulations.

**Result (2026-12-29):** done.
- The old hand-written clone copied 126 of the 151 `GameContext` variables. Among the 25 it
  missed: run-state flags (`run_success_suppressed`, `run_breach_redirect`,
  `run_breach_extra_accesses`, `run_ice_derezzed_this_run`), per-turn counters
  (`runner_action_type_counts_this_turn`, `corp_action_type_counts`,
  `corp_first_three_action_types`), `install_credit_sources`, and the Mélies identity's flip
  state. A simulation could therefore start from a different game than the real one.
- `clone_for_sim` now walks the script's variable list and copies every variable that isn't in
  `GameContext.CLONE_SKIP`. The skip list holds the decision makers, the RNG, the event log, the
  transient "current ability" fields, and the containers that get their own handling (servers,
  rig, score areas, lockdown cards, listeners, modifiers). Arrays and dictionaries are copied
  recursively. Any `InstalledCard` or `Server` reference anywhere in them is remapped to the
  clone's own copy, so a simulation can't change a real card through a stored reference.
- Metas: the ability registry is shared, Callables and other objects bound to the real game are
  left behind, and plain values are copied.
- `InstalledCard.clone` now also copies `installed_turn`, `is_facedown` and the card's metas.
- **Tests:** RulesTest 26–28.
  - Every variable not in `CLONE_SKIP` is marked, then checked in the clone. Every skip name
    must still exist, so a renamed variable can't hide in the list.
  - A card stored in both a server and `install_credit_sources` maps to the clone's copy, and
    changing it leaves the real card alone.
  - `InstalledCard.clone` keeps every variable.
- **Speed:** unchanged, 8.2 ms per simulation against 8.6 before.
- **Suite:** 294 passed, 0 failed, 4 known failures.
- **Self-play, 20 seeded games (seeds 2300–2343):** no script errors. Runner 13, Corp 7.
  - Endings: 8 Runner agenda wins, 5 Corp decked (4 HB against Lat, 1 Ob), 4 Corp agenda
    wins, 3 damage flatlines.
  - HB decked out in all 4 of its games, which is the Phase 4 problem (step 4.3).

### 2.4 Self-play report and baseline

- Make `SelfPlayRunner` print one structured line per game (seed, winner, turns, end reason), and
  add `tuner/selfplay_report.py` to turn a batch into per-matchup win rate, mean length and an
  end-reason chart.
- Run the **baseline**: 50 seeded games per tuner matchup, with today's `best_weights.json` and
  `best_corp_weights.json`. Record it in `Planning/audit_fix_log.md`. Every later checkpoint
  reuses these seeds.

**Result (2026-12-29):** done.
- **Engine:** `GameContext.end_game()` takes a category, stored in `win_category`:
  agenda_points, decked, flatline_damage, flatline_hand_size, assassination,
  card_win_condition, simultaneous_win, or other. Every ending passes one.
- **Self-play:** every game prints a `RESULT {json}` line with seed, matchup, winner, end
  category, turns, actions and both scores. It leaves out the free-text reason, because the
  current tuner counts the word "flatlined" in the output. The existing batch summary the tuner
  parses is unchanged.
- **`tuner/selfplay_report.py`** (standard library only):
  - `run` plays seeded games over every tuner matchup in parallel chunks.
  - `report` writes `results.csv`, `summary.txt` and `summary.svg`. The chart has the Corp win
    rate per matchup with 95% Wilson intervals, and the end reasons as stacked bars.
  - `--compare` pairs a checkpoint with an earlier one by seed.
- **Baseline:** 250 games (seeds 100000 + 1000k + i), recorded in
  [audit_fix_log.md](audit_fix_log.md) with files under `Planning/checkpoints/baseline/`.
  - Corp win rate 26% (21–32%).
  - The Corp decked itself in 51 games, 41 of the 50 HB games.
  - 1 script error, the Big Deal crash from step 3.1.
- **Weights:** both "best" files hold Corp weights, and no Runner weights file exists. The
  baseline uses `best_weights.json`; see the log.
- **Tests:** RulesTest 29 covers each end category, and test 16 also checks the hand-size one.
  Suite: 301 passed, 0 failed, 4 known failures.
- **Git:** checkpoint logs (`Planning/checkpoints/*/logs/`) are ignored. The rest of the
  hygiene list is step 2.5.

### 2.5 Hygiene that affects daily work

- `.gitignore`: `selfplay*.log`, `test_out.txt`, `test_err.txt`, `tuner/_current_weights*.json`,
  `*.tmp`, `DeckAnalysis/cache/`, new run logs under `logs/`. `git rm --cached` the tracked
  copies (the files stay on disk).
- Make the tuner write timestamped logs instead of overwriting `tuner_log.csv`
  (`evolutionary_tuner.py:234`).
- Doing this now keeps the self-play runs from here on out of `git status`.

**Result (2026-12-30):** done.
- **Translation files:** Godot was importing every CSV as a translation table and writing
  `.translation` files next to it. Those were 86 of the tracked generated files, and the reason
  `--import` kept dirtying the tree.
  - The 23 data CSVs (`Sets/`, the root `coverage_*.csv`, `Data/Game_Rules/card_rulings.csv`)
    now use Godot's `keep` importer, so they stay plain files.
  - `tuner/`, `Planning/` and `DeckAnalysis/` have a `.gdignore`, so Godot skips them. Nothing
    in the game loads from Planning or DeckAnalysis. Self-play still reads
    `res://tuner/best_weights.json`, because a `.gdignore` only affects the editor's import scan.
  - The 86 `.translation` files and two now-unused `.csv.import` files are deleted, and
    `*.translation` is ignored. A fresh `godot --import` recreates none of them.
  - The two tools that read these CSVs (`AICoverageAuditor`, `BanListManager`) use
    `FileAccess`, so the change doesn't affect them.
- **Untracked, still on disk, now ignored:** 14 `selfplay*.log` files, `test_out.txt`,
  `test_err.txt`, 10 `tuner/_current_weights*.json`, 12 `DeckAnalysis/cache/*.rds` and 9 editor
  `*.tmp` files. Also ignored: `logs/` and `__pycache__/`.
- **Tuner logs:** `evolutionary_tuner.py` writes each run to a new
  `tuner/logs/<side>_<date>_<time>.csv` unless `--log` is given. The old `tuner_log.csv` and
  `corp_tuner_log.csv` are kept as history. Checked with a stand-in `cma` module, since `cma`
  isn't installed on this machine.
- **Noticed, left for Phase 7:** `--best` defaults to `best_weights.json` for both sides. That's
  why `best_weights.json` holds Corp weights. See step 7.8.
- **Checks:** suite 301 passed, 0 failed, 4 known failures. Self-play seed 2310 replays exactly
  and loads its 7 weights.

**Phase 2 gate:** identical replays from a seed; baseline recorded.

**Phase 2 gate check (2026-12-30): met.** Replays from a seed are identical (2.1–2.3), the
baseline is recorded in [audit_fix_log.md](audit_fix_log.md) (2.4), and the suite is green.

---

## Phase 3 — Engine bugs that distort games

### 3.1 Big Deal and Regenesis crash (G1)

- `AbilityInterpreter.gd:9369` and `:9749` write `ctx.corp_score`, which doesn't exist (the
  read at the old `:9414` became `check_win()` in step 1.2).
  Score through the normal agenda-scoring path (score area, points, "scored" events) and then
  `check_win()` from 1.2.
- **Tests:** each card scores correctly and fires `corp_scores_agenda`.

**Result (2026-12-30):** done.
- **One scoring path.** `AbilityInterpreter.score_agenda(card, ctx, registry)` now holds what
  `TurnManager._score_agenda` did:
  - A Teia's block on scoring
  - score area and scored-this-turn counts
  - Myōshu and Issuaq tracking
  - removing the agenda from its server
  - the when-scored ability, with excess advancement against the *effective* requirement
  - registering the agenda's ongoing abilities
  - `corp_scores_agenda`, then `check_win()`

  The score action, Big Deal and Regenesis all use it. `register_scored_agenda_listeners` and
  `effective_advancement_requirement` moved to the interpreter too; TurnManager delegates.
- **Big Deal** crashed after adding the agenda to the score area. So the points counted, but its
  when-scored ability, the scoring event and the win check never ran, and the Corp's action
  phase didn't end.
- **Regenesis** crashed before adding the agenda to the score area, so a Regenesis score never
  counted at all. Its event also used `card_id` where listeners read `agenda_id`.
- **Tests:** RulesTest 30–32. Big Deal scores, fires the event and ends the action phase; a Big
  Deal score to 7 wins; Regenesis scores a facedown agenda from Archives. All 9 checks fail on
  the old code.
- **Replay:** baseline seed 104032 (Ob vs Loup), the game that crashed, now plays with no script
  error. Big Deal scores Send a Message and the game ends the same way, Corp 7–3.
- **Suite:** 315 passed, 0 failed, 4 known failures.
- **Corrected in 3.1b:** Regenesis *adds* the agenda to the score area; it doesn't score it
  (rule 1.17.3e). 3.1b gives it its own path.

### 3.1b Remaining effects that score on their own

Found in 3.1: four more effects copy parts of the scoring code instead of calling
`score_agenda()`, so they skip some of Myōshu/Issuaq tracking, ongoing-ability registration or
the effective-requirement excess.
- `add_advancement_counters_on_installed` (Tree Line, Slash and Burn Agriculture),
  `score_agenda_from_hq_direct` (Kingmaking) and `count_remotes_place_advancements` (Flood the
  Market): route through `score_agenda()`.
- `add_self_to_score_area` (Backroom Machinations, Myōshu) scores an operation as an agenda.
  Check which parts of the shared path apply before routing it.
- `add_advancement_counters_on_installed_multi` and `steal_agenda_from_runner_score` aren't used
  by any card. Remove them with the Phase 8 dead code.
- **Tests:** one per card, checking score area, event and win check.

**Result (2026-12-30):** done. Reading the card text against the Comprehensive Rules (v26.03,
checked by a web-fetch agent) changed the shape of this step: only some of these cards score.
- **Rules used.**
  - 1.17.3e/f: a card an effect *adds* to the score area, including one added "as an
    agenda", "is not considered scored or stolen".
  - 1.17.5: a scored agenda's advancement counters return to the bank.
  - 1.17.8: when-scored abilities use the last known count.
  - 1.17.3/3b: the Corp may score in a scoring window on its turn and needn't score at once.
- **Three entry points**, all in `AbilityInterpreter`:
  - `score_if_able()` holds the checks that were only in the advance action: requirement,
    Mitosis, Digital Rights Management, Vulnerability Audit, and Azef Protocol's
    additional cost. Then it calls `score_agenda()`.
  - `score_agenda()` now also returns the agenda's advancement counters to the bank after its
    when-scored ability resolves.
  - `add_to_corp_score_area()` moves the card and checks for a win, with no when-scored
    ability, no `corp_scores_agenda` and no scored-this-turn bookkeeping. Ongoing abilities are
    registered for real agendas but not for operations added "as an agenda" (rule 10.1.3).
- **Who uses which.**
  - `score_if_able()`: the advance action (TurnManager now just calls it), Big Deal ("score
    that card, if able"), Tree Line and Slash and Burn, and Flood the Market. The counter
    effects score at once, standing in for the next scoring window, as the advance action does.
  - `add_to_corp_score_area()`: Regenesis, Kingmaking, Backroom Machinations and Myōshu.
- **Behaviour that changed.**
  - Big Deal, Tree Line, Slash and Burn and Flood the Market now respect Vulnerability Audit
    and Azef Protocol's cost. Big Deal and the two counter cards also respect Mitosis and
    Digital Rights Management.
  - Adding to the score area no longer fires `corp_scores_agenda` (Pantograph, Malapert and
    the like) or counts for Neurospike or "first agenda this turn".
  - Kingmaking no longer meets Myōshu's condition.
  - Flood the Market now offers only cards that can be advanced, as its text says.
  - `TurnManager._score_agenda` is gone. The moved code also drops an
    `emit_signal("card_trashed")` for a signal nothing declares (see 3.5).
- **Not done.** `add_advancement_counters_on_installed_multi` and
  `steal_agenda_from_runner_score` (no card uses them) still score on their own. They go with
  the Phase 8 dead code.
- **Tests:** RulesTest 32 (updated) to 36 cover Regenesis, Kingmaking and Backroom Machinations
  (added, not scored), Tree Line's counters (scored, counters returned) and Flood the Market
  (scored, but not under Digital Rights Management). 8 of their checks fail on the 3.1 code.
- **Checks:** suite 334 passed, 0 failed, 4 known failures. 20 baseline-seeded games (4 per
  matchup), paired with the baseline: all 20 had the same winner, with no script errors.

### 3.2 Identity abilities that never load (G2)

- Rename the keys in `Data/abilities.json` for `tao_salonga`, `rene_loup_arcemont` and
  `zahya_sadeghi_versatile_contractor` to the real card ids, and fix the two dead hard-coded
  checks (`RunStateMachine.gd:1130`, `:2410`).
- Make `AbilityRegistry` warn at load time about any key that matches no card id.
- **Tests:** each identity's ability fires in a scripted scenario.

**Result (2026-12-30):** done.
- **Check first.** I compared every key with the full NetrunnerDB card cache (2,054 cards)
  rather than the set CSVs, which only cover newer sets. Eleven keys matched no card. Four are
  flip faces (`flip_to` targets the engine assigns itself), and seven were wrong:

  | Old key | Card id | Card |
  |---|---|---|
  | `tao_salonga` | `tao_salonga_telepresence_magician` | Tāo Salonga (Runner identity) |
  | `rene_loup_arcemont` | `rene_loup_arcemont_party_animal` | René "Loup" Arcemont (Runner identity) |
  | `zahya_sadeghi_versatile_contractor` | `zahya_sadeghi_versatile_smuggler` | Zahya Sadeghi (Runner identity) |
  | `arissana_rocha_nahu` | `arissana_rocha_nahu_street_artist` | Arissana Rocha Nahu (Runner identity) |
  | `hiram_0mission_svensson` | `hiram_0mission_svensson_shadow_of_the_past` | Hiram "0mission" Svensson (Runner identity) |
  | `mercury` | `mercury_chrome_libertador` | Mercury (Runner identity) |
  | `mic` | `m_i_c` | M.I.C. (ice) |

  Arissana, Hiram, Mercury and M.I.C. weren't in the audit. Arissana is the Runner in the
  Jinteki tuner matchup.
- **Definitions corrected against the card text.**
  - Tāo triggered on every successful run. It now triggers when an agenda is scored or stolen.
  - Loup gained 2 credits. He now gains 1 credit and draws 1 card, once per turn through
    `once_per_turn_key`.
  - Zahya paid for accesses beyond the first on HQ and Archives. She now gets 1 credit per
    access on HQ or R&D, once per turn. The check comes after the server and access checks,
    so an Archives run doesn't use it up.
  - M.I.C. was missing its third subroutine, "End the run."
- **Hard-coded checks.** The Mercury and Arissana checks in `RunStateMachine` now use the real
  ids.
- **Related fixes.**
  - Loup's handler was the only thing setting `runner_trashed_during_breach_this_turn`, so
    Active Policing and Bring Them Home could only see a breach trash against Loup.
    `GameContext.notify_event` now sets it for every `runner_trashes_during_breach`.
  - Removed a block of Anoetic Void code pasted into Tāo's swap effect. Anoetic Void has its own
    working handler.
  - Removed Loup's old `gain_credits_first_trash_this_turn` effect, which nothing uses now.
- **Load-time check.** `AbilityRegistry.ids_without_cards()` lists keys with no card, skipping
  flip faces. `load_from_file` warns about any it finds when the card registry is loaded.
- **Limits.**
  - Tāo's swap stays within one server (the card allows any 2 pieces of ice).
  - The Runner AI declines every ice swap and every optional ability, so Tāo, Mercury and
    Arissana still don't act in self-play. See step 5.4. Zahya's credits are taken without
    asking.
  - Zahya fires when the breach ends, standing in for the end of the run.
- **Tests:** RulesTest 37–41: no unmatched keys, Tāo, Loup (and the flag without Loup), Zahya,
  M.I.C. 9 checks fail on the old data and engine.
- **Suite:** 347 passed, 0 failed, 4 known failures.
- **Self-play:** 50 games on baseline seeds (10 per matchup), 0 script errors.
  Same winner as the baseline in 46 of 50 (10/10 for HB vs Lat, Jinteki vs
  Arissana and Weyland vs Tao; 8/10 for NBN vs Zahya and Ob vs Loup), and the
  Corp win rate in every matchup is unchanged at this sample size (30% overall).
  Tāo, Mercury and Arissana have no effect in self-play yet, because the Runner
  AI declines every optional ability and ice swap (step 5.4).

### 3.3 Effect types with no handler (G3)

- Add a load-time (and test-suite) check that every effect and condition type in
  `abilities.json` has a match arm in `_execute_effect` or the condition evaluator. It lists the
  33 known gaps.
- Implement them, System Gateway cards first (they're in the tuner decks), then the other sets.
  Examples from the audit: Stavka, Pinhole Threading, the MU bonus on Keiko and Rotary,
  `end_the_run` on Lycian Multi-Munition. Where a type is just misnamed, rename it in the JSON.
- Make an unknown condition an error in the test suite instead of silently false.
- This is the largest step in Phase 3: split it into one commit per card family.

**Scope found.** The checker finds more than the audit's 33. Besides effect and condition
types with no match arm, it counts passive-modifier types and top-level ability keys
(trigger names such as `corp_turn_begin`) that no script ever reads, because those fail
the same way: the card silently does nothing. Five top-level keys are card data the engine
gets from the card's text or subtypes (`advanceable`, `region`, `is_console`,
`singleton_deck`, `cross_faction_agendas_allowed`); `AbilityRegistry.DATA_ONLY_KEYS` lists
them and the checker skips them. Before 3.3a there were 64 gaps across about 50 cards.

#### 3.3a Checker, and the cards in the tuner decks — done

- `AbilityRegistry.unhandled_types()` reads the interpreter's two dispatchers and every
  non-test script, and returns each unhandled effect, condition, modifier and key with the
  cards that use it. A debug build warns with the count at load. RulesTest 42 holds the
  remaining gaps in `KNOWN_UNHANDLED` and fails on a new gap or on an entry that has become
  handled, so the list can only shrink.
- `AbilityInterpreter.unknown_types` records every type that reaches a dispatcher's
  fallback; the headless runner prints them and fails (RulesTest 43). None were hit.
- **Stavka, SDS Drone Deployment:** their program trash used a type with no handler; now
  the existing `trash_runner_installed` with a program filter, so the Corp chooses.
- **SDS Drone Deployment:** the steal cost (trash 1 installed program) was never read. The
  steal path now applies it: the Runner chooses the program, and with none installed the
  agenda can't be stolen.
- **Lycian Multi-Munition:** the barrier subroutine's `end_the_run` had no handler, so it
  never ended the run; now `end_run`. The sentry subroutine let the *Runner* choose which
  program to trash; the Corp chooses now, as for any Corp subroutine. The Runner-choice
  `trash_runner_program` effect had no other user and is removed.
- **Pinhole Threading:** implemented. The Runner runs any server; on success the breach is
  replaced (through the Stargate mechanism) by access to 1 card in the root of another
  server, and an agenda accessed this way can't be stolen or trashed. The AI still picks
  the first server and the first card (Phase 5).
- **Keiko, Marrow, Rotary:** `runner_mu_bonus` renamed to `mu_bonus`, so the MU counts.
- **Carnivore:** already handled in `RunStateMachine._access_card` (by card id, through
  `choose_carnivore`); its unread `access_interrupt` entry is removed and the note says where
  the ability lives. The Runner AI never uses it (`choose_carnivore` returns false; step 5.4).
- **Tests:** RulesTest 42–47. Suite: 374 passed, 0 failed, 4 known failures, and no unknown
  types hit. Self-play: 50 baseline-seeded games, 0 script errors;
  same winner as the baseline in 45 of 50. Four matchups are unchanged; Ob vs Loup moved
  from 30% to 40% Corp wins (7/10 same winner), which is within chance at 10 games.

#### 3.3b Ice and breaker abilities — done

Afterimage, Arruaceiras Crew, Malandragem, Physarum Entangler, Stick and Poke, Wake Implant
v2A-JRJ, Thunderbolt Armaments, Backstitching, Mestnichestvo, Vasilisa, Lobisomem,
Hyperbaric, Ansel 2.0's click break (`bioroid_break_clicks`), and `interface_boost` on
Begemot, Revolver and Cat's Cradle. Several are already handled for a human Runner in
`RunScene.gd` but not on the engine path the AI uses; move that logic into the engine.

**Result (2026-12-30):** done. 24 gaps closed; 33 remain for 3.3c and 3.3d.

- **Encounter abilities live in the engine.** Whether a card's encounter ability can be used
  (its condition and its cost) is now decided by `AbilityInterpreter.encounter_mode_available()`.
  `RunScene.gd` calls it instead of keeping its own 100-line copy, and
  `execute_encounter_card_ability()` refuses a mode that isn't available before it marks
  once-per-turn or pays. Using a mode now runs its effects through the normal dispatcher
  instead of a separate 76-line mini-dispatcher.
- **New conditions:** `encountered_ice_is_sentry`, `encountered_ice_str_lte`,
  `host_is_non_barrier` (now also checks the trojan is hosted on *this* ice),
  `not_triggered_this_turn_for_card`, `ice_has_subtype_any`.
- **Bug: a bypass during the encounter didn't stop the ice.** Malandragem, Afterimage and
  Physarum set a bypass flag mid-encounter, but the run engine only read it before the next
  ice. So the current ice's subroutines still fired, and the *next* ice was bypassed instead.
  The encounter window now ends when the flag is set, and the ice is passed without its
  subroutines firing.
- **Card fixes:**
  - Physarum Entangler costs 1 credit per subroutine on the ice (card text), not per unbroken
    subroutine.
  - Arruaceiras Crew's trash mode lets the run continue instead of ending it.
  - Thunderbolt Armaments: was keyed to an event that never fires. Now on `corp_rezzes_ice`
    during a run, for AP or destroyer ice: +1 strength and an added "end the run unless the
    Runner trashes 1 installed card" subroutine, both for the rest of the run.
  - Wake Implant v2A-JRJ: spend up to 3 power counters before an R&D breach for that many
    extra accesses.
  - Backstitching, Mestnichestvo and Vasilisa were under keys nothing reads. Vasilisa is in the
    NBN tuner deck and never fired before.
  - Begemot, Revolver and Cat's Cradle had no `break` key, so they couldn't break anything.
    They now have real break and boost blocks.
  - Hyperbaric's boost places a power counter; power counters give strength only on breakers
    with `strength_per_counter`. Before, *every* breaker got +1 strength per power counter,
    so Revolver with 6 counters had +6 strength. Lobisomem's made-up `strength_per_counter`
    is removed.
  - Ansel 2.0: `bioroid_break_clicks` is read. One payment of 2 clicks breaks up to 2
    subroutines.
  - Stick and Poke's dead key is removed; it's hard-coded in `EncounterState.make`.
- **Tests:** RulesTest 48–53. Test 49 (bypass during the encounter) fails on the old run
  engine. Suite: 415 passed, 0 failed, 4 known failures.
- **Self-play (50 games on baseline seeds):** no script errors. Corp win rate 38% (95% CI 26–52%),
  against 30% for the same seeds in the baseline. 42 of 50 games had the same winner. The change
  is in two matchups: NBN vs Zahya went from 40% to 70% Corp wins (5 of 10 winners changed),
  where Vasilisa now places advancement counters when encountered; and Ob vs Loup from 30% to
  40%. At 10 games per matchup both are within chance. HB still decks itself in 9 of 10 games
  against Lat (step 4.3).
- **For 5.4:** the Runner AI never chooses `use_encounter_ability` or `break_with_click`, so
  none of these encounter abilities or bioroid click-breaks come up in self-play.

#### 3.3c Corp cards — done

Lethe, Let Them Dream, Tocsin, Cohort Guidance Program, Remastered Edition, The Holo Man,
Eminent Domain, Nuvem SA, Environmental Testing, Drafter, Adrian Seis, Distributed Tracing,
Behold, and `corp_turn_begin` (Bladderwort, Refuge Campaign, Ubiquitous Vig, Envelopment),
which should probably be the existing `corp_turn_start`.

**Result (2026-12-30):** done. 24 gaps closed; 9 remain, all for 3.3d. 20 cards changed.

- **Turn-start cards:** Bladderwort, Refuge Campaign, Ubiquitous Vig and Envelopment were under
  `corp_turn_begin`, which nothing fires. They now use `corp_turn_start`. Envelopment never lost
  its power counters before, so it kept all four End the Run subroutines forever.
- **Expendable cards:** Tocsin and Eminent Domain now use the existing `hq_click_ability` action
  (the one Tree Line, Slash and Burn and Angelique use). Tocsin searches R&D for a barrier and a
  sentry; Eminent Domain installs and rezzes a card from HQ in a new remote, 5 credits cheaper.
  The action now announces `corp_expendable_action_resolved` when it finishes.
- **Nuvem SA:** looks at the top of R&D after an operation or an expendable action, and may trash
  it; the first trash from R&D in each Corp turn pays 2 credits. New conditions
  `first_time_this_turn` and `active_player_is`; new event `corp_trashes_from_rd`. The Corp AI
  trashes unless the card is an agenda.
- **Lethe:** gives a tag when bypassed or fully broken (new ice self-trigger in the run engine);
  sub 1 moves an Archives card to the top or bottom of R&D; sub 2 reuses the F2P effect.
- **Let Them Dream:** a new `runner_score_area_points_modifier` makes it worth 1 less to the
  Runner; on score, it searches HQ, R&D or Archives for an agenda for HQ or the bottom of R&D.
- **Cohort Guidance Program, Remastered Edition, The Holo Man:** place advancement counters.
  Holo Man places 3 instead of 2 if the Corp hasn't installed from HQ this turn (new
  `corp_installed_from_hq_this_turn`). Remastered's hosted-counter ability is modelled as a click
  action, as Project Yagi-Uda's is; on the real card it costs no click.
- **Drafter, Adrian Seis, Distributed Tracing:** switched to existing effects and costs.
  Environmental Testing counts hardware installs; Behold logs its reveal when accessed in R&D.
- **Settings outside `params` (new finding):** seven cards had their choices at the top level of
  an effect that only reads `params`, so they offered nothing: Cohort Guidance Program,
  Valentina Ferreira Carvalho, Friend of a Friend, No Free Lunch, Stoneship Chart Room,
  Coalescence and Solidarity Badge. The unhandled-type checker can't see this; a script check
  found exactly these seven.
- **Known limits:** facedown Archives cards are tracked by title, so two facedown copies of one
  card turn faceup together. Cohort's "trash 1 card from HQ: gain 2 and draw 1" still pays with
  an empty HQ. Drafter and Ansel install into a new remote (or the attacked server).
- **Tests:** RulesTest 54–60. Suite: 452 passed, 0 failed, 4 known failures.
- **Self-play (50 games on baseline seeds):** no script errors. Corp win rate 38%, the same as after 3.3b,
  and every game has the same winner as after 3.3b; four games changed length. Of the changed
  cards only Envelopment and Bladderwort appear in the tuner decks, and Envelopment now loses its
  End the Run subroutines over time (logs show 4, 3 and 1; before, always 4). HB now decks in
  all 10 games against Lat (step 4.3).

#### 3.3d Remaining Runner cards — done

Keiko's companion credit, Marrow's install damage and sabotage (`self_is_installed`),
Avgustina Ivanovskaya, Daeg, Svyatogor Excavator, Trickster Taka, Curupira, Debbie
"Downtown" Moreira, Living Mural, The Wizard's Chest and Prepaid VoicePAD. Check each
trigger key against what the engine fires: Marrow's install damage sits under `on_rez`,
which may not fire for Runner hardware.

**Result (2026-12-30):** done. The last 9 gaps are closed; the checker now finds none, and
`KNOWN_UNHANDLED` in RulesTest is empty. Test 42 used to skip itself when there were no gaps
(it took an empty result to mean "sources unreadable"); it now checks readability directly.

- **`self_is_installed`** (Marrow, Avgustina Ivanovskaya, Daeg, Svyatogor Excavator): new
  condition. None of these four ever fired before. `on_rez` does fire for Runner installs, so
  Marrow's install damage already worked; its sabotage on a Corp score didn't.
- **Trickster Taka:** credits on turn start and on a steal (`on_steal_agenda` became
  `runner_steals_agenda`); at 3 or more, take a tag or trash it (new
  `choice_take_tag_or_trash_self`). Its credits now sit on `recurring_credits`, so the existing
  Mantle-style modifier can spend them. That modifier allows program and hardware costs at any
  time, which is broader than Taka's "programs during runs".
- **Curupira, Living Mural, Debbie:** `add_counters_to_self` became the existing
  `add_self_counters`. Curupira gains a counter when any ice is fully broken during the
  encounter, not only by Curupira.
- **Keiko:** gains 1 credit the first time each turn a companion is installed (new
  `installed_card_has_subtype`). The "spend credits from a companion" half isn't implemented: the
  engine has no event for spending hosted credits.
- **The Wizard's Chest:** a no-click paid ability (`click_action` with `no_click_cost`), using
  new effect `search_top_of_stack_install_by_type`.
- **Prepaid VoicePAD:** its recurring credit pays for events (new
  `runner_event_recurring_available()` / `runner_spend_event_recurring()`).
- **Click-action conditions weren't enforced (new finding).** `_validate_action` never read a
  `click_action`'s `condition`, so Project Yagi-Uda, Remastered Edition, Flip Switch, Synapse
  Global, Dr. Nuka Vrolyck and Transport Monopoly could be used when they shouldn't. In
  particular, Remastered Edition (3.3c) placed a counter even with no agenda counter left. The
  validator now evaluates the condition with the card as the self card. Yagi-Uda and Transport
  Monopoly require a run in progress, so they can't be used from the action phase at all now;
  whether the paid-ability window during runs offers click actions is for step 6.3.
- **Tests:** RulesTest 61–64. Suite: 471 passed, 0 failed, 4 known failures.
- **Self-play (50 games on baseline seeds):** no script errors, and every game is identical in winner and
  length to 3.3c. None of the 3.3d cards are in the tuner decks, so self-play doesn't exercise
  them; the tests do.

### 3.4 Missing await on the Corp discard (G4) — done

- Add `await` at `TurnManager.gd:267`, so with a human Corp the Runner's turn can't start before
  the discard finishes.

**Result (2026-12-30):** done.

- `_corp_discard_to_hand_limit()` is now awaited. Before, when the Corp's discard choice waited
  (a human Corp), the turn carried on: "discard step ends" was announced and the Runner's turn
  could start while the Corp still held too many cards.
- A scan of the engine, AI and UI scripts for coroutines called without `await` found one more
  in game logic: Divested Trust forfeited itself without waiting. The other hits are UI and
  start-up code that deliberately doesn't wait (animations, toasts, launching the game loop).
- **Related fix:** `notify_event` set the shared event data for each listener and never restored
  it, so an effect that announced an event partway through lost its own event data. Divested
  Trust read the stolen agenda's id after its forfeit's event. `notify_event` now restores the
  caller's event data when it finishes; nothing read the leftover data.
- **Test:** RulesTest 65. A stub Corp whose discard choice waits a frame; the discard must come
  before the end of the discard step, and event data must survive a nested event. On the old
  code three of its four checks fail. Suite: 475 passed, 0 failed, 4 known failures.
- **Self-play (50 games on baseline seeds):** no script errors, and every game is identical in winner and
  length to 3.3d. The AI's discard choice doesn't wait, so self-play never hit the missing await,
  and restoring event data changed no game.

### 3.5 Undeclared signals (G9)

- `credits_changed`, `hand_changed` and `card_advanced` are emitted 22 times from
  `AbilityInterpreter.gd` but never declared. Declare them (or move the emits to `GameContext`
  where the UI already listens), and connect the UI so it updates.
- Found in 3.1b: TurnManager also emitted an undeclared `card_trashed` when paying Azef
  Protocol's cost. That emit was dropped when the code moved to `score_if_able()`. Check for
  others like it.

**Done.** A scan of every script for `emit_signal("…")` calls on itself against the signals
its class (and its base classes, native or script) declares found five undeclared ones, all in
`AbilityInterpreter.gd`: `credits_changed` (17 emits), `card_installed` (5), `hand_changed` (3),
`card_advanced` (2) and `tags_changed` (1). Each failed at run time with "Can't emit
non-existing signal" and did nothing else. No other script has one; `card_trashed` is gone.
- `AbilityInterpreter` now declares all five. `TurnManager` already declared the first four
  for the same purpose and now declares `tags_changed` too; it forwards its interpreter's five
  signals as its own, so a listener needs only the TurnManager.
- No UI connection was needed: nothing connects to these signals today, and the UI refreshes
  after every action (`action_executed`) and turn (`turn_started`), which covers these state
  changes. They are there for finer-grained listeners later.
- RulesTest 66 repeats the scan over all 71 scripts under `Scripts/` and `Data/` (emits on
  another object, like GameUI's `add_user_signal` wrapper, are left out) and checks the
  forwarding. Against the old interpreter it lists exactly the five.
- Full suite: 477 passed, 0 failed, 4 known failures, and no "non-existing signal" errors.
- Self-play (50 baseline seeds): no script errors, and every game identical to step 3.4
  (Corp 38%, the same as since 3.3c). Nothing listened to these signals, so play is unchanged.

### 3.5b Runner AI mode choice returns the wrong type (found in step 1.1)

- `SimRunnerAI.choose_modes` (`Scripts/AI/SimRunnerAI.gd:450`) returns the chosen mode
  dictionary; every other implementation, and the callers, use indices. `draw_cards_optional`
  (`AbilityInterpreter.gd:1063`) then fails with "Invalid operands 'Dictionary' and 'int'", so
  the Runner AI never takes optional draws (Lat: Ethical Freelancer, Calvin B4L3Y, Flywheel,
  Lilypad and others). It showed up 12 times in 4 Lat games. Return indices and check the other
  `choose_modes` callers.
- **Result (2026-12-29, pulled forward to clear the Phase 1 gate):** done. Suite: 268 passed,
  0 failed, 4 known failures.
  - `SimRunnerAI.choose_modes` returns `[0]` (an index) instead of `[modes[0]]`.
  - Bahia Bands (`run_with_choose_n_effects`) was the only caller that treated the result as
    mode dictionaries. It only worked with the buggy Runner AI and would have broken with the
    human player's index answers. It now maps indices to options.
  - RulesTest test 20: the Runner AI returns indices and takes a `draw_cards_optional` draw.
  - Gate batch rerun, 20 games: no 3.5b errors (there were 10 before). Corp 9, Runner 11.
    Endings: 7 Runner agenda points, 4 Corp decking, 7 Corp agenda points, 2 damage flatlines.
    2 errors from 3.5c (Moon Pool) remain.

### 3.5c `choose_card_from_hand` called with three arguments

- 12 engine call sites pass `(cards, {"reason": ...}, ctx)`, e.g. Moon Pool
  (`AbilityInterpreter.gd:9665`) and Ob's search (`:8359`). Every implementation (CorpTurnAI,
  CorpHumanBrain, HumanDecisionMaker, SimRunnerAI) takes `(hand, ctx)`, so the call errors and
  the effect stops partway. Found in step 1.2's self-play. The other 52 call sites pass two.
- Give the implementations an optional `opts` argument (or make the 12 calls pass two), and add
  a test that runs one of the 12 effects with each decision maker.
- **Result (2026-12-29, pulled forward to clear the Phase 1 gate):** done. Suite: 274 passed,
  0 failed, 4 known failures.
  - The signature is now `choose_card_from_hand(cards, ctx, opts = {})` in CorpTurnAI (which
    CorpTurnAI_Strategic and CorpTurnAI_MCTS inherit), CorpHumanBrain, HumanDecisionMaker and
    SimRunnerAI. The 12 calls now pass `(cards, ctx, {"reason": ...})`, and the 52 two-argument
    calls are unchanged.
  - The implementations still ignore `opts`. Moon Pool and Anemone trash a card with the same
    pick an install would use. Using `reason` to choose well is AI work for Phase 4.
  - RulesTest test 21: each decision maker accepts `opts`, and Anemone runs with the Corp AI's
    real card choice.

### 3.6 Coverage CSVs tell the truth

- Re-mark System Gateway cards affected by 3.2 and 3.3 as partial until fixed, and add a
  "rules implemented" column separate from AI coverage (the CSVs currently mean the latter).

**Result (2026-12-30):** done. The CSVs are written by `Scripts/Tools/AICoverageAuditor.gd`, and
nothing else reads them. Regenerating showed they were already stale: 13 AI rows in four sets
predate later AI hints (Chain Reaction, Kompromat, Tailgate and Take a Dive are no longer
"Ignored", for example).
- **New columns.** `Name, ID, Type, Side, Rules, Rules notes, AI coverage, AI notes`; the old
  `Coverage`/`Notes` are now `AI coverage`/`AI notes`, unchanged in meaning.
- **Rules values.** *Handled*: an abilities.json entry (every type in it has a handler, per
  RulesTest 42) or engine code naming the card's id, and no recorded limit. *Partial*: an entry
  in the auditor's `RULES_LIMITS`, each with its note and plan step. *Missing*: card text but
  no entry and no engine code. "Handled" is not a card-by-card check against the text, which
  is why step 3.7 exists.
- **Totals (627 rows, 613 distinct cards):** Handled 611, Partial 11, Missing 5.
  - Missing, all outside System Gateway: Demolisher, In the Groove (only an AI hint), Loot
    Box and Whistleblower (Downfall), Devil Charm (Uprising).
  - Partial: Ansel 1.0, Tāo and Zahya (System Gateway); Remastered Edition, Project Yagi-Uda,
    Trickster Taka (Downfall); Cohort Guidance Program; Drafter, Keiko, Transport Monopoly
    (Uprising); Curupira. These are the limits recorded in steps 3.2 and 3.3, plus Ansel 1.0.
- **`--all`** rewrites every `coverage_<set>.csv` in one run; `audit_set()` returns the rows.
- **RulesTest 67** recomputes every set and fails on any row that differs from the committed
  CSV, and on a `RULES_LIMITS` id that matches no card. With the old System Gateway file it
  reports the old header, and with one hand-edited row it names that card.
- **New finding, step 3.7:** Ansel 1.0's subroutines don't match its card text. The data
  trashes only a resource, installs only ice from HQ, and ends the run; the card trashes any
  installed Runner card, installs any card from HQ or Archives, and stops the Runner stealing
  or trashing Corp cards for the rest of the run. Ansel 1.0 is in the HB tuner deck (2 copies
  in Midnight Glacier) and four other campaign decks, so it affects self-play. Since data written for one card ended up on another, other cards may differ from
  their text too.
- Suite: 479 passed, 0 failed, 4 known failures. No engine code changed, so no self-play
  batch; step 3.5's batch stands.

### 3.7 Ability data matches card text (found in 3.6)

- Fix Ansel 1.0's three subroutines to match its text (see 3.6), then remove its
  `RULES_LIMITS` entry and rerun the auditor.
- Compare every System Gateway card's abilities.json entry with its card text, the cards in
  the tuner decks first, and fix or add to `RULES_LIMITS` whatever differs. The other sets
  can follow the same way later.
- Implement or record the five Missing cards (Demolisher, In the Groove, Loot Box,
  Whistleblower, Devil Charm) when their sets come into use.
- **Test:** a RulesTest scenario for each corrected card.

**System Gateway comparison (2026-12-30).** Reading all 77 cards' text beside their data found far
more than Ansel 1.0: about 40 cards whose data doesn't match the printed text, most of them in
the tuner decks. The data looks written from memory of other printings or other cards (Hedge
Fund-style numbers, swapped breaker types). So 3.7 is split:

#### 3.7a Tuner-deck cards

Wrong (the engine does something the card doesn't say):
- **Above the Law:** gives a tag; should let the Corp trash 1 installed resource.
- **Ballista:** two subroutines; should be one, "trash 1 installed program or end the run".
- **Botulus:** counter on the *Corp's* turn start; should be the Runner's.
- **Buzzsaw:** barrier breaker, boost 2 for +3; should break up to 2 code gate subs for 1, boost 3 for +1.
- **Carmen:** boost 1 for +3; should be 2 for +3.
- **Cleaver:** 1 sub per use, boost 1 for +2; should be up to 2 subs, boost 2 for +1.
- **Conduit:** no click ability; every successful R&D run gets the bonus accesses.
- **Creative Commission, VRcation:** lose a click next turn; should lose one now if any remain.
- **Echelon:** code gate breaker, boost 1 for +2; should be sentry, boost 3 for +2.
- **Government Subsidy:** 14 credits; should be 15.
- **Karunā:** second sub ends the run; should do 2 net damage.
- **Longevity Serum:** an `on_play` (never fires for an agenda) that shuffles and gains
  credits; should, on score, trash any number from HQ and shuffle up to 3 from Archives into R&D.
- **Marjanah:** gains power counters on passing ice; its successful-run discount is missing.
- **Orbital Superiority:** always 4 meat; should be 4 meat only if tagged, otherwise 1 tag.
- **Pantograph:** Corp scores only, free install, no credit, no +1 MU; should trigger on scores
  and steals, gain 1, then install from grip paying costs.
- **Pennyshaver:** a credit on install and only central runs; should be every successful run.
- **Pharos:** third sub gives 2 tags and needs 3 counters; should be tag, ETR, ETR, with +5
  strength at 3 or more advancement counters.
- **Smartware Distributor:** turn start adds 1, click takes all; should be click places 3, turn
  start takes 1.
- **Superconducting Hub:** on steal the Runner draws 2; nothing should happen on a steal.
- **T400 Memory Diamond:** +2 MU and +1 link; should be +1 MU and +1 hand size.
- **Tithe:** Runner loses 1, end the run; should be 1 net damage, Corp gains 1.
- **Tranquilizer:** derezzing at the Corp's turn start with no counters, and trashing itself on
  derez; should add a counter on install and the Runner's turn start, derez host at 3 or more.
- **Unity:** also gets base strength per breaker; only its boost should scale.
- **Wildcat Strike:** draw 4 or gain 4; should be gain 6 or draw 4.
- **DZMZ Optimizer:** empty data, so no +1 MU (its discount is in engine code).
- **HB Precision Design:** the +1 maximum hand size is missing.

Approximations (closer, but not the text): Anoetic Void (at breach, once per turn, instead of on
approach), Docklands Pass and Telework Contract (no once-per-turn limit), Jailbreak (no draw),
Mutual Favor (lists breaker subtypes instead of "icebreaker"), Spin Doctor (a click ability that
trashes, instead of a free one that removes it from the game), Weyland: Built to Last (check
"had no advancement counters" against "first advance this turn"), Malapert Data Vault (check
the search and the "root of this server" condition), Tāo, Zahya (known).

**Result (2026-12-30):** done apart from the approximations, which are now `RULES_LIMITS`
entries so the coverage CSVs show them as Partial.
- **Fixed to the text:** Ansel 1.0, Above the Law, Ballista, Botulus, Buzzsaw, Carmen, Cleaver,
  Conduit, Creative Commission, VRcation, Echelon, Government Subsidy, Karunā, Longevity Serum
  (shuffle only), Marjanah, Orbital Superiority, Palisade (missed in the list above: no +2 in a
  remote), Pantograph, Pennyshaver, Pharos, Smartware Distributor, Superconducting Hub, T400,
  Tithe, Tranquilizer, Unity, Wildcat Strike, DZMZ Optimizer, HB: Precision Design, Weyland:
  Built to Last (it paid only on the first advance each turn) and Malapert Data Vault (it took
  the top card of R&D, agendas included, from any server's score; now a search for a
  non-agenda, only for scores from its own server).
- **Engine pieces added:**
  - **"Break up to N" breakers pay once per use.** The engine charged `cost_per_sub` for every
    subroutine and only capped how many one activation could break, so Cleaver paid 3 for a
    3-sub barrier instead of 2. One payment now covers `subs_per_use` breaks, tracked per
    breaker in the encounter like Ansel 2.0's prepaid clicks, and the Corp's and Runner's cost
    estimates use ceil(subs / per use). This also corrects Boi Tata, Makler, Tremolo, Nanuq,
    Tunnel Vision and Afterimage.
  - A subroutine can offer modes (Ballista: the Corp chooses trash or end the run), with a new
    `runner_has_installed` condition so the trash option needs a program.
  - `install_any_from_hq` takes `pay_costs` (Ansel 1.0 pays the ice install cost).
  - `discount_if_successful_run` on breaks (Marjanah), `strength_bonus_if_remote` (Palisade),
    `derez_host_ice` with `min_virus` (Tranquilizer), a passive `corp_hand_size_bonus`
    (Precision Design), and `on_advance` now carries the card's counter count (Built to Last).
  - Pantograph's install offers only installable cards (it offered events).
  - The no-steal log line no longer says "Vertigo" (Ansel 1.0 uses it too).
- **Still approximate** (`RULES_LIMITS`): Ansel 1.0 and Drafter install into the run's server
  or a new remote; Anoetic Void, Docklands Pass, Telework Contract, Jailbreak, Spin Doctor,
  Longevity Serum (never trashes from HQ) and Pantograph (its install skips memory limits and
  install triggers). System Gateway is now Handled 62, Partial 15; the 3.7b cards are listed
  as Partial until fixed.
- **Tests:** RulesTest 68, 36 checks (Cleaver's cost, Pharos and Palisade strength, Ballista
  both ways, Ansel 1.0's three subroutines, Tithe, Orbital both ways, T400, Precision Design,
  Smartware, Tranquilizer, Government Subsidy, Creative Commission, Built to Last, Malapert).
  23 of the first 32 fail on the old data. Test 49 moved its Palisade to HQ, where Malandragem
  can still bypass it. Suite: 515 passed, 0 failed, 4 known failures.
- **For Phase 8:** `lose_clicks_next_turn` has two match arms (the second is dead), and
  `corp_gained_advance_credits_this_turn` is no longer read.
- **Self-play (50 baseline seeds):** SELFPLAY_37A

#### 3.7b Other System Gateway cards

- **Hansei Review:** needs a successful run and gains 3; should gain 10 and trash 1 from HQ.
- **Jinteki: Restoring Humanity:** draws at turn start; should gain 1 when the discard phase ends
  if Archives has a facedown card.
- **Luminal Transubstantiation:** gains 2 and draws 2; should gain 3 clicks and stop scoring.
- **Manegarm Skunkworks:** pay 4; should be 5.
- **Ping:** tags on any rez; should be only when rezzed during a run on its server.
- Check Brân 1.0's install position, Neurospike's sum of points and Sprint's shuffle.

**Phase 3 gate:** checkpoint batch has no script errors, the handler check reports zero unknown
types for System Gateway cards, and the three identities' abilities show up in game logs.

**Gate check (2026-12-30, after 3.6):** two of three conditions met.
- Step 3.5's 50-game batch (the latest with engine changes) had no script errors.
- The handler check reports zero unhandled types for every set, not only System Gateway.
- In those games Loup's ability fires ("Party Animal gains 1 credits… draws 1 card(s)") and so
  does Zahya's ("gains 1 cr (1 card(s) accessed)"). Tāo's swap never appears, because the Runner
  AI declines every ice swap (step 5.4). RulesTest 38 covers Tāo's swap with a scripted choice.

---

## Phase 4 — Corp AI model

Start with a diagnostic, then fix in order of damage. Each step adds evaluator unit tests built on
hand-made positions, so the bugs can't come back unseen.

### 4.1 Evaluation probe

- Add a test tool that loads a fixed position, lists every candidate action, and prints
  `CorpStateEvaluator.evaluate()` for each. Use it to confirm A1–A3 on the audit's worked examples
  before changing anything, and keep those positions as regression tests.

### 4.2 Scored points dominate (A1)

- Value an installed agenda at most (probability of scoring × its points), always below the value
  of scoring it (`CorpStateEvaluator.gd:666`, `:771-777`).
- When the projection scores an agenda, remove only the agenda; keep the remote and its ICE
  (`:1316-1318`).
- **Test:** in the worked example (turn 8, 0–0, 8 credits, 1 click, 3/2 agenda at 2 advancements
  behind 1 ICE), "advance to score" beats "gain a credit".

### 4.3 Expected-value Runner model (A2)

- Replace the "+2 points if success > 50%" threshold (`:2003-2014`, `:2094-2105`) with
  success probability × agenda density × average points. The Corp knows how many agendas remain in
  its own R&D and HQ, so density is computed, not guessed.
- Put the access-value calculation in one shared helper used by both `CorpStateEvaluator` and
  `RunnerStateEvaluator`, so the two sides can't drift apart again.
- **Test:** the audit's R&D example (2 breakers, 6 credits, 1 ICE, about 62% success) books an
  expected steal near 0.12 points, not 2.

### 4.4 Rollouts with a real hand and a deck-out cost (A3)

- On a projected Corp draw, move a random card from the Corp's actual remaining deck contents into
  the simulated hand (`MCTSTurnTree.gd:405-414`, `CorpStateEvaluator.gd:1063-1066`), using the
  simulation RNG from 2.1.
- Add a steep penalty as R&D runs low, and drop the draw-urgency and hand-size bonuses
  (`:904-925`, `:988`) when R&D is below a few cards.
- **Test:** a projected draw adds a card that can then be installed; with 2 cards left in R&D,
  "draw" scores below "gain a credit".
- Also make the Corp's mode choices avoid decking: Fully Operational's "draw 2" and any
  optional draw when R&D is shorter than the draw (found in step 1.3).

### 4.5 ICE costs and strength (A6, A7)

- Charge rez costs in the Corp projection and track rezzed vs unrezzed ICE
  (`CorpStateEvaluator.gd:1130-1138`). Replace the Runner's flat 2.5 credits per ICE (`:2090`)
  and the rollout's "every ICE rezzed, costs 2 to break" (`MCTSTurnTree.gd:343-383`) with strength
  and break cost against the Runner's actual breakers.
- Give the missing-breaker penalty its own weight, separate from `w_proven_access_boost`
  (`:2067-2069` vs `:2078`), and add it to the tuner config.

### 4.6 Turn and phase handling (A9)

- Advance `turn_number` in `_start_of_corp_turn` inside rollouts (`MCTSTurnTree.gd:405`), so
  phase and late-game terms move.
- Replace the 6× early-credit step (`CorpStateEvaluator.gd:654-666`, `:674`) with a smooth curve,
  and check that 2 credits no longer beat a scored 2-point agenda.
- GameContextTest AI tests 18 and 19 are known failures from A9 (three clicks for credits
  outscore installing an upgrade). They should start passing here: switch them back from
  `_expect_eq_known_failure` to `_expect_eq`.

### 4.7 Candidate list (A10)

- Generate advance and score candidates before installs, or raise the 20-entry cap
  (`SnapshotCandidateGenerator.gd:23`, `:39-53`).
- **Test:** with several ICE, an agenda and an asset in hand, an advance action survives the cut.
- Found in 3.3c: no candidate generator offers `use_hq_card`, so the Corp AI never uses an
  expendable card's HQ ability (Tree Line, Slash and Burn, Angelique, Tocsin, Eminent Domain).

### 4.8 Search diversity (A11)

- Add some randomness to the Runner-reply model (sample among the top servers instead of always
  the single best) and keep the tree between clicks of the same turn instead of rebuilding it.
  Lowest priority in this phase; skip it if 4.2–4.7 already make the Corp competent.

**Phase 4 gate:** against the baseline seeds, Corp deck-out endings fall to near zero, the Corp
scores agendas in the logs when it can, and Corp win rate doesn't drop in any matchup.

---

## Phase 5 — Runner AI

### 5.1 No more peeking (A4)

- `RunnerStateEvaluator.gd:275-280`, `:446-451` and `RunnerCandidateGenerator.gd:192-204` read
  face-down cards. Give the Runner only what it could know: rezzed cards, cards it has accessed
  before, advancement counters and how heavily a remote is protected. Unknown remotes get an
  expected value from the Corp's likely agenda density. Stealing is no longer certain.
- Add a test that fails if Runner AI code reads a face-down card's identity (for example, a
  wrapper that hides card data for unrezzed, unaccessed Corp cards in the Runner's view).

### 5.2 Value scale (A8)

- Rebalance `RunnerStateEvaluator.gd:48-60`, `:438-444`: an R&D access at about 171 utility
  dwarfs a breaker (40) and credits (2 each). Put everything on one scale, expected agenda points,
  with economy and rig valued by what they enable.
- Use the shared access helper from 4.3.

### 5.3 Jack-out decision (A8)

- `SimRunnerAI.gd:236-239`: the live Runner never jacks out. Add a decision at each jack-out
  point comparing the expected value of continuing (ICE ahead, credits, damage risk) with stopping.

### 5.4 Optional Runner abilities (found in 3.2)

- `SimRunnerAI.choose_optional_ability` and `choose_yes_no` always return false, and
  `choose_ice_swap` always returns null. So the Runner AI never takes an optional ability:
  Mercury's extra access, Arissana's install, Tāo's ice swap and any other "you may".
- Decide each from the evaluator, or at least default to yes for free benefits (an extra access,
  a free install during a run). Give Tāo's swap a simple rule, such as moving the
  strongest unbroken ice to the most valuable server.
- Found in 3.3b: the Runner AI also never chooses `use_encounter_ability` (Malandragem,
  Afterimage, Physarum Entangler, Arruaceiras Crew) or `break_with_click` on bioroids, and
  `choose_spend_counter_amount` always returns 0 (Wake Implant). Offer these in the encounter
  options and value them like breaks.
- **Test:** each of the three identities acts in a scripted scenario with the AI deciding.

**Phase 5 gate:** against the baseline seeds, the Runner checks unrezzed remotes, sometimes hits
assets and traps, and its win rate is reported (a drop is expected now that it can't cheat).

---

## Phase 6 — Special-purpose planners

### 6.1 Kill window (A12 and missing lines)

- Use strict `>` in the lethality checks (`KillWindowPlanner.gd:87`, `:96`, `:106`, `:176`), to
  match the engine.
- Add the missing lines: Punitive Counterstrike, meat damage while the Runner is tagged, and
  extra-click combos.

### 6.2 Fast advance

- Fill `FastAdvancePlanner`'s empty tables of extra-click and counter-placing operations
  (`FastAdvancePlanner.gd:22-31`), and add Biotic Labor's ability entry. After 4.2 the MCTS will
  also value the Seamless Launch lines it can already model.

### 6.3 Strategic rez, remaining pieces

- In `CorpRunAI.gd`: bluff and ambush play (leave cheap ICE unrezzed to tax the Runner, rez traps
  on access), Inside Job handling, and rez logic for assets and upgrades beyond "rez if
  affordable".
- Found in 3.3d: Project Yagi-Uda and Transport Monopoly have click actions that require a run in
  progress. Now that click-action conditions are enforced, they can only work if the run's
  paid-ability window offers them. Check that it does, or model them as paid abilities.

**Phase 6 gate:** scripted scenarios for each new line pass; checkpoint batch recorded.

---

## Phase 7 — Rebuild the tuner

All in `tuner/evolutionary_tuner.py` unless noted.

1. Fitness is win rate only (`:160-162`). Report game length and end reasons separately.
2. Common random numbers: every candidate plays the same seeds (2.1).
3. Re-test the top candidates on fresh seeds before saving any "best" (`:337-341`), and compare
   with CMA-ES's own mean.
4. Count games from the structured per-game lines (2.4), not "flatlined" log lines (`:96`).
5. Raise on failed or timed-out batches instead of dropping them (`:185-188`), and count draws.
6. Expose the structural constants from Phase 4 (agenda valuation, access model, deck-out penalty,
   missing-breaker weight, early-credit curve) as tunable weights, and unpin the Corp weights in
   `weights_config.json` that the model changes make meaningful.
7. Update `Planning/plan_evolutionary_ai_tuner.md` to describe the new design.
8. Give each side its own best-weights file (`best_corp_weights.json`, `best_runner_weights.json`)
   and have `selfplay_report.py` take one of each. Today `--best` defaults to
   `best_weights.json` whichever side is tuned (found in 2.5).

**Phase 7 gate:** a full tuner run whose re-tested best beats the Phase 6 checkpoint by more than
the seed-to-seed noise band, measured on held-out seeds.

---

## Phase 8 — Cleanup and structural debt

- **Dead code:** delete the legacy click-level search (`MCTSTree.gd`, `DeterminizationSampler.gd`,
  `SimCorpAI.gd`, `GameSimulator.gd`, `_card_pool` in `CorpTurnAI_MCTS.gd:18`, `:50-67`) and the
  tests that only exist for it.
- **Stale data:** confirm `Data/Campaign/` and `Campaign/cards.json` (11 MB) are unused, then
  remove them.
- **Godot-imported CSVs:** set the CSV importer to keep the coverage CSVs as data, then delete the
  86 `*.translation` files. *(Done in 2.5.)*
- **Mulligan in the engine:** move the duplicated logic out of `Main.gd` and `SelfPlayRunner.gd`.
- **Card-id special cases:** replace the ~39 hard-coded card-id comparisons with ability data,
  as they come up.
- **`has_method()` defaults and `_abilities` reads:** replace the 452 silent `has_method()` checks
  and 74 private `_abilities` reads with a proper interface on `AbilityRegistry`, as files are
  touched.
- **`_execute_effect`:** the ~16,000-line, 571-branch match. Split it into per-family handler
  files behind a dispatch table, one family at a time, relying on the Phase 1–3 tests. This is
  ongoing work, not a gate.
- **CI:** a GitHub Actions workflow that runs the headless suite and the handler check from 3.3
  on every push (Godot has headless Linux builds).

---

## Progress tracker

| Step | Finding | Status |
|---|---|---|
| 1.1 | A5 empty-grip loss + headless test runner | done |
| 1.1b | Repair the 27 stale tests | done |
| 1.2 | G7 win-check helper | done |
| 1.3 | G5 draw function / decking | done |
| 1.4 | G8 flatline timing | done |
| 1.5 | G6 Corp turn order | done |
| 2.1 | G11 seeded RNG | done |
| 2.2 | G12 instance ids | done |
| 2.3 | G10 clone completeness | done |
| 2.4 | Self-play report + baseline | done |
| 2.5 | Hygiene | done |
| 3.1 | G1 Big Deal / Regenesis | done |
| 3.1b | Remaining effects that score on their own | done |
| 3.2 | G2 identity keys | done |
| 3.3 | G3 missing handlers | in progress |
| 3.3a | Checker + tuner-deck cards | done |
| 3.3b | Ice and breaker abilities | done |
| 3.3c | Corp cards | done |
| 3.3d | Remaining Runner cards | done |
| 3.4 | G4 discard await | done |
| 3.5 | G9 undeclared signals | done |
| 3.5b | Runner AI `choose_modes` type | done |
| 3.5c | `choose_card_from_hand` arity | done |
| 3.6 | Coverage CSVs | done |
| 3.7a | Ability data: tuner-deck cards | done |
| 3.7b | Ability data: other System Gateway cards | |
| 4.1 | Evaluation probe | |
| 4.2 | A1 scoring value | |
| 4.3 | A2 Runner model | |
| 4.4 | A3 rollout hand / deck-out | |
| 4.5 | A6, A7 ICE model | |
| 4.6 | A9 turn and phase | |
| 4.7 | A10 candidate cap | |
| 4.8 | A11 search diversity | |
| 5.1 | A4 hidden information | |
| 5.2 | A8 value scale | |
| 5.3 | A8 jack-out | |
| 5.4 | Optional Runner abilities | |
| 6.1 | A12 kill window | |
| 6.2 | Fast advance | |
| 6.3 | Strategic rez | |
| 7 | Tuner rebuild | |
| 8 | Cleanup | |

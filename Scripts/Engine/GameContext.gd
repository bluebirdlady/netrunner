class_name GameContext
extends RefCounted

# ── GameContext ───────────────────────────────────────────────────────────────
# Owns all mutable game state. The AbilityInterpreter and RunStateMachine
# read and write this object. The game engine syncs it to the UI after
# each state change.

# ── Credits ───────────────────────────────────────────────────────────────────
var corp_credits:   int = 5
var runner_credits: int = 5

# ── Tags and bad publicity ────────────────────────────────────────────────────
var runner_tags:    int = 0
var corp_bad_pub:   int = 0

# ── Click tracking ────────────────────────────────────────────────────────────
var corp_clicks:    int = 0
var runner_clicks:  int = 0

# ── Decision-makers────────────────────────────────────────────────────────────
var corp_decision_maker:  Object = null
var runner_decision_maker:  Object = null

# ── Hands ─────────────────────────────────────────────────────────────────────
# Each entry: {"card_id": String, "card_record": CardRecord}
var corp_hand:   Array = []
var runner_hand: Array = []   # runner's "grip"

# ── Decks ─────────────────────────────────────────────────────────────────────
var corp_deck: Array[CardRecord] = []
var runner_deck: Array[CardRecord] = []
var corp_discard: Array[CardRecord] = []
var runner_discard: Array[CardRecord] = []
# Remove-from-game zone: cards sent here by effects like Plutus can never be accessed.
var corp_rfg: Array[CardRecord] = []
# Runner remove-from-game zone. Events that say "remove this event from the game" land here.
var runner_rfg: Array = []   # Array[CardRecord]
# Cards in Archives that were installed unrezzed when trashed — facedown until accessed.
var corp_discard_facedown: Dictionary = {}
# Instance IDs of cards the Corp installed this turn (for Seamless Launch restriction)
var corp_installed_this_turn: Array = []
# Card IDs of cards the Runner installed this turn (for The Class Act trigger).
var runner_installed_this_turn: Array = []
# A Teia: IP Recovery — tracks whether the first remote install this turn has fired.
# Cleared at the start of each Corp turn.
var corp_first_remote_install_triggered_this_turn: bool = false
# A Teia: IP Recovery — runtime_instance_ids of cards freely installed this turn that
# cannot be scored by the Corp this turn.  Cleared at start of each Corp turn.
var a_teia_free_installed_instance_ids: Array = []

# ── Score areas ───────────────────────────────────────────────────────────────
var corp_score_area: Array[CardRecord] = []
# Parallel array to corp_score_area — stores the InstalledCard objects so Dividends
# abilities can read/write counters on scored agendas after they leave the server.
var corp_score_area_cards: Array = []   # Array[InstalledCard]
var runner_score_area: Array[CardRecord] = []
# Parallel array to runner_score_area — InstalledCard objects so agendas with Corp
# click actions (e.g. Next Big Thing) can store and spend counters after being stolen.
var runner_score_area_cards: Array = []   # Array[InstalledCard]

# ── Lockdown operations (Uprising) ──────────────────────────────────────────────
# "Play only if there is no active lockdown. This operation is not trashed
# until your next turn begins." — these operations remain in a play-area
# zone (not Archives) with their ongoing listeners/modifiers registered until
# TurnManager._corp_turn() trashes them at the start of the Corp's next turn.
var active_lockdown_cards: Array = []   # Array[InstalledCard]

func no_active_lockdown() -> bool:
	return active_lockdown_cards.is_empty()

# ── Servers ───────────────────────────────────────────────────────────────────
var servers: Dictionary = {}

# ── Runner rig ────────────────────────────────────────────────────────────────
var runner_rig: Array = []   # Array[InstalledCard]

# ── Deferred modifiers ───────────────────────────────────────────────────────
# Click penalties applied at the start of the next turn.
# Keys: "corp" | "runner", values: int (clicks to subtract)
var pending_click_penalties: Dictionary = {"corp": 0, "runner": 0}
# Click bonuses applied at the start of the next turn (e.g. Aggressive Trendsetting).
# Keys: "corp" | "runner", values: int (clicks to add)
var pending_click_bonuses: Dictionary = {"corp": 0, "runner": 0}

# ── Run state ─────────────────────────────────────────────────────────────────
var run_active:         bool   = false
var run_ended:          bool   = false
var run_successful:     bool   = false
var run_target_server:  String = ""
var accessed_card_id:   String = ""
# Credits placed on a run event (e.g. Bahia Bands) that can be spent on trash costs
# during the remainder of that run.  Cleared at the start of each run.
var run_event_trash_credits: int = 0
# Tracks whether the runner has made a successful run this turn.
# Used by conditional install costs (e.g. Carmen: costs 3 instead of 5).
# Cleared at the start of each runner turn.
var runner_made_successful_run_this_turn: bool = false
# Tracks whether the runner made a successful run during their previous turn.
# Saved at the start of each Corp turn, used by Public Trail's play condition.
var runner_made_successful_run_last_turn: bool = false
# True if the runner stole an agenda OR trashed a Corp card during their most recent turn.
# Captured at the start of the Corp's turn; used by Active Policing / Bring Them Home
# pre-play condition.
var runner_stole_or_trashed_last_runner_turn: bool = false
# Tracks whether the runner stole an agenda during the current run.
# Set in RunStateMachine._steal_agenda; cleared at the start of each run.
# Used by AMAZE Amusements run_end trigger.
var runner_stole_agenda_this_run: bool = false
# NBN: Reality Plus — once per turn the Corp gains 2 cr or draws 2 cards when the
# Runner takes a tag. Cleared at the start of each Corp turn.
var corp_used_reality_plus_this_turn: bool = false
# Tracks which central server IDs the runner has already attempted this turn.
# Used by Red Team to enforce "a central you have not already run this turn".
# Cleared at the start of each runner turn.
var runner_centrals_run_this_turn: Array = []
# Tracks how many times the runner has used click-draw this turn (for Verbal Plasticity)
var runner_click_draws_this_turn: int = 0
# Tracks which cards have already fired their "first HQ breach" bonus this turn (Docklands Pass)
var runner_hq_breached_this_turn: bool = false
# Tracks whether runner has already trashed during a breach this turn (Loup trigger guard)
var runner_trashed_during_breach_this_turn: bool = false
# Tracks whether the runner trashed any of their own installed cards this turn (Boi Tata discount)
var runner_trashed_own_installed_this_turn: bool = false
# Tracks whether the runner trashed one of their own installed programs this turn (Simulchip)
var runner_trashed_own_program_this_turn: bool = false
# Tracks whether DZMZ Optimizer discount has been used this turn
var runner_program_install_discounted_this_turn: bool = false
# Az McCaffrey: first job/connection resource or hardware install costs 1cr less.
var runner_az_install_discounted_this_turn: bool = false
# Tracks whether Paule's Café's "first install this way each turn" discount has been used
var runner_paules_cafe_discount_used_this_turn: bool = false
# Tracks whether the Runner has accessed any card this turn (Hoshiko Shiro flip condition)
var runner_accessed_card_this_turn: bool = false
# Tracks whether Carnivore has been used this turn (once per turn)
var runner_carnivore_used_this_turn: bool = false
# Tracks whether Corp has already gained Built-to-Last advance credits this turn
var corp_gained_advance_credits_this_turn: bool = false
# Petty Cash: tracks whether the Corp has completed at least one click action this turn.
# Reset at the start of each Corp turn.  Petty Cash can only be played when this is false.
var corp_finished_an_action_this_turn: bool = false
# Set by TurnManager around on_play/on_steal execution to indicate where the operation
# originated.  Values: "hq" | "archives" | "".  Used by Petty Cash to decide whether
# to grant a bonus click.
var current_operation_play_source: String = ""
# Remove-from-game zone.  Cards placed here are out of the game permanently.
var corp_removed_from_game: Array = []   # Array[CardRecord]
# Tracks whether Corp discarded to hand limit last turn (Restoring Humanity)
var corp_discarded_to_hand_limit_last_turn: bool = false
# Agenda points on the last agenda the Corp scored this turn (0 if none yet).
# Used by Neurospike to determine both play legality and damage amount.
# Cleared at the start of each Corp turn.
var corp_last_scored_agenda_points: int = 0
# Counts agendas scored this Corp turn. Used to gate "first agenda" triggers.
var corp_agendas_scored_this_turn: int = 0
# Attini (TAI): while set, the runner cannot spend credits during subroutine resolution.
# Set by RunStateMachine before the subroutine loop when the encountered ice has
# "runner_cannot_pay_subs_at_threat" and threat level is met; cleared after the loop.
var runner_cannot_spend_credits_during_sub_resolution: bool = false

# Ice trash abilities available to the Corp during the current encounter window.
# Populated by RunStateMachine when an ice with "ice_paid_ability" (trash_self) is encountered.
# Each element: { "card": InstalledCard, "ability": Dictionary }
# Cleared at encounter end.
var corp_ice_trash_abilities_available: Array = []

# Run modifiers: set by run-initiating events, cleared when the run ends.
# Supported keys:
#   "extra_rez_cost"    : int — Corp pays extra to rez ice (Tread Lightly)
#   "bonus_access"      : int — Runner accesses extra cards on breach (Jailbreak, Conduit)
#   "icebreaker_credits": int — Credits usable only on icebreakers this run (Overclock)
var run_modifiers: Dictionary = {}
# Identity flip state — overrides the CardRecord title when a flip-identity is on its
# secondary face.  Empty string = primary face (use CardRecord title normally).
var runner_identity_face_title: String = ""
var corp_identity_face_title:   String = ""
# Tracks whether the Corp played at least one operation this turn (for Nebula Making Stars).
# Cleared at the start of each Corp turn.
var corp_played_operation_this_turn: bool = false
# Counts how many Mandate-subtype operations the Corp has played this turn.
# Used by Sudden Commandment's Threat 3 clause ("if first mandate this turn").
# Cleared at the start of each Corp turn.
var corp_mandates_played_this_turn: int = 0
# Tracks card IDs accessed during an Archives breach this run (for Charm Offensive).
# Cleared at the start of each run by RunStateMachine.execute().
var run_accessed_archives_card_ids: Array = []
# Tracks whether the runner has made a successful run on HQ this turn (for Détente).
# Cleared at the start of each runner turn.
var runner_hq_successful_run_this_turn: bool = false
# Captured at the start of each Corp turn from runner_hq_successful_run_this_turn.
# Used by Digital Rights Management's pre-play condition.
var runner_hq_successful_run_last_turn: bool = false

# Generic per-server successful-run tracking (Downfall: Daily Quest).
# server_id values appended for each successful run this turn; captured into
# the "_last_turn" copy at the start of each Corp turn.
var runner_successful_run_servers_this_turn: Array = []
var runner_successful_run_servers_last_turn: Array = []
# Set by Digital Rights Management's on_play effect; cleared at the start of the
# Corp's next turn. While true, agendas cannot be scored.
var corp_cannot_score_agendas_this_turn: bool = false
# Tracks whether the runner made a successful run on R&D this turn (VP1 Chain Reaction).
# Cleared at the start of each runner turn.
var runner_successful_run_on_rd_this_turn: bool = false
# Tracks whether the runner made a successful run on Archives this turn (VP1 Chain Reaction).
# Cleared at the start of each runner turn.
var runner_successful_run_on_archives_this_turn: bool = false
# Accumulated icebreaker strength boosts that persist for the current run (GAMEDRAGON Pro).
# Keys: icebreaker runtime_instance_id → total accumulated boost.
# Cleared at the start of each run by RunStateMachine.execute().
var run_level_strength_boosts: Dictionary = {}
# Keys: icebreaker runtime_instance_id → total accumulated boost.
# Lasts for the remainder of the Runner's turn (Cybertrooper Talut).
# Cleared at the start of each Runner turn.
var turn_level_strength_boosts: Dictionary = {}
# Tracks whether at least one subroutine resolved during the current run (Ryo "Phoenix" Ōno).
# Cleared at the start of each run by RunStateMachine.execute().
var run_had_subroutine_resolve: bool = false
# Prevents the runner from stealing or trashing cards during this run (VP31 Vertigo).
# Set by Vertigo's pass_ice trigger; cleared at the start of each run.
var runner_cannot_steal_or_trash_this_run: bool = false
# Adrian Seis (TAI): when Corp wins the psi game, the runner may only access the card
# whose runtime_instance_id matches this string (Adrian Seis itself — ice, so never in
# the breach access list → effectively blocks the entire breach).
# Set by the runner_cannot_access_except_self effect; cleared at the start of each run.
var runner_cannot_access_except_self_card_id: String = ""
# Global ICE strength bonus applied to all ice encountered this run (VP39 ezaM sub 2).
# Cleared at the start of each run.
var global_ice_strength_bonus_this_run: int = 0
# Stegodon MK IV (TAI): true when the Corp derezzed a non-attacked-server ice at run start.
# While true, all encountered icebreakers suffer −2 effective strength this encounter.
# Cleared at the start of each run.
var run_ice_derezzed_this_run: bool = false

# Wage Workers (TAI): counts how many times the runner has taken each click-action type
# this turn. When any count first reaches 3, Wage Workers fires +1 click.
# Keys: "click_to_draw", "click_to_gain_credit", "click_to_install", "click_to_run",
#       "click_to_play_event"
# Cleared at the start of each runner turn.
var runner_action_type_counts_this_turn: Dictionary = {}

# Front Company (TAI): true after the runner has made their first run this turn.
# While false, the runner cannot initiate runs on remote servers if Front Company
# is rezzed in a non-Archives server.
# Cleared at the start of each runner turn.
var runner_first_run_this_turn_made: bool = false

# Mercury (TAI): true if the runner broke any subroutine during the current run.
# Mercury's identity ability grants +1 bonus access on HQ/R&D breach only when false.
# Cleared at the start of each run.
var run_runner_broke_any_subroutine: bool = false

# Hosted install credits (Cybersand Harvester, Urban Art Vernissage, TAI):
# InstalledCard references whose hosted credits may supplement runner_credits when
# paying install costs this action. Populated at the start of _do_install by scanning
# the rig for cards with "install_credits_any" ability key; cleared after payment.
var install_credit_sources: Array = []   # Array[InstalledCard]

# Daniela Jorge Inácio (TAI): additional costs the runner must pay to steal or trash
# a card in the server where Daniela is rezzed.
# Populated at run start by scanning the target server root; cleared at run start.
# Format: { "effect": String, "params": Dictionary } — e.g. discard_grip_to_stack_random
var active_server_additional_steal_cost: Dictionary = {}
var active_server_additional_trash_cost: Dictionary = {}

# Breach redirection (Beatriz Friere Gonzalez, Eru Ayase-Pessoa):
# When non-empty, the breach phase targets this server instead of the run's actual target.
# Cleared immediately after the breach resolves.
var run_breach_redirect: String = ""
# Additional accesses granted on top of the normal breach count (stacks with bonus_access).
# Set alongside run_breach_redirect; cleared after breach.
var run_breach_extra_accesses: int = 0
# Instance ID of the program installed by Beta Build (VP19) this run.
# RSM reads this at run end to return the card to the top of the runner's deck.
# Cleared at the start of each run.
var beta_build_installed_card_id: String = ""
# Card IDs the Runner cannot steal or trash during this run (VP35 Perfect Recall).
# Populated by Perfect Recall paw_action; cleared at the start of each run.
var runner_steal_trash_blocked_card_ids: Array = []
# Adrian Seis (TAI): runtime_instance_ids of specific cards the runner cannot access
# this run (psi-match / runner wins: runner cannot access Adrian Seis itself).
# Cleared at the start of each run.
var runner_access_blocked_card_iids: Array = []
# VP64 Flagship: when set, _phase_success() runs the breach but skips run_successful
# and the successful_run event.  Cleared at the start of each run.
var run_success_suppressed: bool = false
# VP65 Shackleton Grid: credits spent from outside the runner's own pool (stealth,
# Overclock, recurring) in the current action.  Set by spend helpers; checked and
# reset by async callers to fire runner_spends_outside_credits event.
var runner_outside_credits_spent_pending: int = 0
# Tracks how many clicks the runner has gained mid-run this run (Pichação).
# Incremented by the pichacao_pass_host effect; cleared at the start of each run.
# Used to determine whether Pichação returns itself to grip on the 2nd click gained.
var run_clicks_gained_this_run: int = 0
# S-Dobrado (TAI): counts how many rezzed ice the runner has encountered during this run.
# Used to gate the first-encounter auto-bypass and the Threat-4 second-encounter click-bypass.
# Cleared at the start of each run.
var run_s_dobrado_encounter_count: int = 0
# Arissana Rocha Nahu: Street Artist (TAI): runtime_instance_id of the program Arissana
# installed during the current run. Empty string if none. Cleared at run start.
# At run end, RSM checks if the program is a trojan; if not, it is trashed.
var arissana_installed_this_run_iid: String = ""
# VP36 Méliès U: which central server the Corp secretly predicted ("hq", "rd", "archives").
# Set by corp_secretly_select_melies_side at corp_discard_phase_ends; read by flip_melies_u.
# Empty string means no prediction has been made yet (before Corp's first discard phase).
var melies_u_secret_side: String = ""
# VP36 Méliès U: true when the identity is on its back side (any of the three flip faces).
# Set by flip_melies_u on successful_run; cleared by flip_melies_u_back at runner_discard_phase_ends.
var melies_u_flipped: bool = false
# Tracks whether the Corp rezzed at least one piece of ice this turn (VP16 Underdome Irregulars).
# Cleared at the start of each Corp turn.
var ice_rezzed_this_turn: bool = false
# Tracks how many double operations the Corp has played this turn (VP27 Synchrocyclotron).
# Cleared at the start of each Corp turn.
var doubles_played_this_turn: int = 0
# Tracks whether the Runner stole an agenda this turn (VP55 Hype Machine rez discount).
# Cleared at the start of each player's turn.
var runner_stole_agenda_this_turn: bool = false
# Count of "assassination" agendas in the runner's score area.
# Jeitinho adds itself here; reaching 3 triggers a runner win.
var runner_assassination_agendas: int = 0
# Amelia Earhart: counts accesses made on HQ and R&D (persistent across turns, never cleared).
# Checked by amelia_count_gte condition; reset to 0 when Amelia activates (self-trash).
var amelia_hq_rd_access_count: int = 0
# ── Step 5 per-turn tracking ──────────────────────────────────────────────────
# IIDs of every ice (or root card) that was rezzed during the current Corp turn.
# Populated by: TurnManager._do_rez_card (PAW root rez) and
#              RunStateMachine PAW rez path.
# Cleared at the start of each Corp turn.
var ice_rezzed_this_turn_instance_ids: Array = []
# IIDs of ice rezzed for free by a Lightning Laboratory counter during the
# current Corp turn.  Those specific ice are derezzed at Corp turn end.
# Cleared (after derezzing) at Corp turn end.
var lightning_lab_rezzed_ice_iids: Array = []
# Instance ID of a corp card currently being activated from HQ (Descent).
# Empty string when no such activation is in progress.
var corp_hq_used_card_iid: String = ""
# True when the Corp scored an agenda this turn that was NOT installed this turn.
# Checked by VP61 Myōshu play condition.  Cleared at the start of each Corp turn.
var corp_scored_agenda_not_installed_this_turn: bool = false

# Transient event payload accessible by the AbilityInterpreter during execution
var current_event_data: Dictionary = {}

# Set by TurnManager to the card_type of the card whose ability is currently executing.
# Used by AbilityInterpreter to tag Corp credit gains as "from an agenda/operation ability"
# so The Zwicky Group's trigger can fire correctly.  Values: "operation", "agenda", or "".
var current_ability_source_card_type: String = ""
# Card ID of the card currently executing an ability — used by ResourceFX to display
# the source card when a resource change occurs. Empty string when no ability is active.
var current_ability_source_card_id: String = ""

# Emitted (non-simulation mode only) when a card ability changes credits, hand,
# clicks, or hand size.  Consumed by ResourceFX for visual feedback.
signal ability_resolved(source_card_id: String, player: String, resource: String, delta: int)

# Once-per-turn trigger guard.
# Key: "<card_instance_id>:<once_per_turn_key>" → true when this trigger has already
# fired this turn.  Cleared at the start of each player's turn by TurnManager.
# Enables the JSON "once_per_turn_key" field on event blocks.
var once_per_turn_triggered: Dictionary = {}

# Counts how many times the Corp has taken each action type this turn.
# Keys are action type strings ("gain_credits", "draw_card", "install", etc.).
# Used by Wage Workers: Corp gains 1 click when any type hits exactly 3.
# Cleared at the start of each Corp turn by TurnManager.
var corp_action_type_counts: Dictionary = {}

# MirrorMorph: Endless Iteration — types of the first 3 actions taken this turn,
# in order. Reset each Corp turn; consumed once it reaches size 3.
var corp_first_three_action_types: Array = []
# Set true once MirrorMorph's bonus has already been offered this turn.
var corp_mirrormorph_bonus_resolved_this_turn: bool = false

# ── Game state ────────────────────────────────────────────────────────────────
var turn_number:   int    = 1


# Hand size modifiers — adjusted by scored agendas, installed cards, etc.
var corp_hand_size_bonus:   int = 0   # added to base of 5
var runner_hand_size_bonus: int = 0   # added to base of 5
# Core damage permanently reduces the runner's maximum hand size by 1 per point.
# Flatline occurs if runner_max_hand_size() drops below 0.
var runner_core_damage_taken: int = 0

# ── Parhelion fields ──────────────────────────────────────────────────────────
# Issuaq Adaptics: card IDs that received an advancement counter this Corp turn.
# Used to check whether a scored agenda was "advanced this turn."
# Reset at the start of each Corp turn.
var corp_advanced_this_turn: Array = []

# Mark mechanic: central server the Runner identified as their mark this turn.
# Empty string = no mark identified yet. Reset at the start of each Runner turn.
var runner_mark_server: String = ""
# True after the Runner successfully breaches their mark server this turn.
# Set by RunStateMachine; reset at Runner turn start.
var runner_breached_mark_this_turn: bool = false
# Nightmare Archive: counts how many copies the Runner has added to their score
# area as -1 point agendas. Subtracts from runner_agenda_points().
var runner_nightmare_archive_count: int = 0
# Distributed Tracing play condition: true if Runner stole an agenda last turn.
# Captured at the start of the Corp turn; reset at the start of the Corp turn.
var runner_stole_agenda_last_runner_turn: bool = false
# Klevetnik: runtime_instance_ids of Runner resources whose abilities are disabled
# until the end of the current Corp turn.  Populated by klevetnik_rez_trigger;
# cleared at the start of each Corp turn.
var klevetnik_disabled_iids: Array = []
# Tsakhia "Bankhar" Gantulga: server the Runner has set as Bankhar's target this turn.
# Empty string = Bankhar not active.  Cleared at the start of each Runner turn.
var bankhar_chosen_server: String = ""
# True after the first encounter on the Bankhar server has resolved this turn.
# Cleared at the start of each Runner turn.
var bankhar_first_encounter_done: bool = false

# ── Midnight Sun fields ───────────────────────────────────────────────────────
# Midnight-3 Arcology: when true the Corp skips their discard-to-hand-limit
# phase this turn.  Set by the skip_corp_discard_step effect; reset each Corp turn.
var corp_skip_discard_step_this_turn: bool = false
# Ob Superheavy Logistics: true while TurnManager._do_install is executing so
# the Ob identity trigger is not fired by trashes that happen during installation.
var corp_is_installing: bool = false
# Hákarl 1.0: while true, Runner cannot use paid abilities printed on bioroid ice
# ([lose click]: break sub).  Set by hakarl_rez_trigger; reset at Corp turn start.
var runner_bioroid_paid_abilities_suppressed: bool = false
# Midnight Sun Sprint 4
# Into the Depths: count of ice passed during the current run.
# Reset to 0 at each run start by RunStateMachine.execute().
var run_ice_passed_count: int = 0
# Mitosis: IIDs of cards installed by Mitosis that cannot be scored or rezzed this turn.
# Cleared at Corp turn start.
var mitosis_restricted_instance_ids: Array = []
# Trieste Model Bioroids: IID of the bioroid ice Runner cannot break with card abilities.
# Cleared when Trieste is trashed/derezzed; reset each Corp turn start as safety.
var trieste_locked_ice_instance_id: String = ""
# Big Deal: Corp action phase ends immediately after current action resolves.
# Reset at Corp turn start.
var corp_action_phase_force_end: bool = false
# Regenesis: Corp cards added to Archives this Corp turn (trashes, discards to Archives).
# Reset at Corp turn start.
var corp_cards_added_to_archives_this_turn: int = 0

var active_player:   String = "corp"
var game_over:       bool   = false
var winner:          String = ""   # "corp", "runner" or "draw"
var win_reason:      String = ""   # why the game ended; set by end_game()
# Set to true on contexts produced by clone_for_sim().
# Used by TurnManager and GameContext to suppress UI signals and frame waits.
var simulation_mode: bool   = false

# ── Randomness (plan step 2.1) ────────────────────────────────────────────────
# Every random game event (shuffles, random picks in card effects) draws from rng,
# never from Godot's global generator, so a seed replays the same game. AI search
# uses the global generator instead, so searching never shifts the game's draws.
# A simulation clone gets its own rng, seeded from rng_seed and a per-clone count,
# which leaves this context's rng untouched.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var rng_seed: int = 0
var _sim_clone_count: int = 0

# ── Identities ────────────────────────────────────────────────────────────────
var corp_identity:   CardRecord = null
var runner_identity: CardRecord = null
# Counter storage for identity cards (bare CardRecord, not InstalledCard).
# Keys: counter type ("power" etc.) → int count.
var corp_identity_counters:   Dictionary = {}
var runner_identity_counters: Dictionary = {}

# Convenience helpers — return the short name from the identity title,
# or a generic fallback if no identity is set.
# Identity titles are typically "Faction: Short Name", e.g.
# "Haas-Bioroid: Precision Design" → "Precision Design"
# "The Catalyst: Convention Breaker" → "The Catalyst"
func corp_name() -> String:
	var title: String
	if corp_identity_face_title != "":
		title = corp_identity_face_title
	elif corp_identity != null:
		title = corp_identity.title
	else:
		return "Corp"
	var colon: int = title.find(": ")
	return title.substr(colon + 2) if colon >= 0 else title

func runner_name() -> String:
	var title: String
	if runner_identity_face_title != "":
		title = runner_identity_face_title
	elif runner_identity != null:
		title = runner_identity.title
	else:
		return "Runner"
	var colon: int = title.find(": ")
	return title.substr(colon + 2) if colon >= 0 else title

func player_name(player: String) -> String:
	if player == "draw":
		return "Neither player"
	return corp_name() if player == "corp" else runner_name()

# ── Faceup hosting helpers ────────────────────────────────────────────────────

# Returns all faceup-hosted CardRecords across all runner rig cards,
# wrapped as hand-entry Dicts with an extra "hosted_on" key pointing to the
# hosting InstalledCard's runtime_instance_id.  Used by effects that treat
# hosted cards "as if they were in the grip."
func get_runner_effective_hand() -> Array:
	var result: Array = runner_hand.duplicate()
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic == null or ic.faceup_hosted_cards.is_empty():
			continue
		for hosted_cr in ic.faceup_hosted_cards:
			var cr: CardRecord = hosted_cr as CardRecord
			if cr == null:
				continue
			result.append({"card_id": cr.id, "card_record": cr, "hosted_on": ic.runtime_instance_id})
	return result


# Remove a CardRecord from either the runner_hand or faceup_hosted_cards of
# any rig card.  Prefers hand; falls back to hosted.
func remove_from_runner_effective_hand(record: CardRecord) -> void:
	for i in range(runner_hand.size()):
		var entry: Dictionary = runner_hand[i] as Dictionary
		if entry.get("card_id", "") == record.id:
			runner_hand.remove_at(i)
			return
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic == null:
			continue
		for i in range(ic.faceup_hosted_cards.size()):
			var cr: CardRecord = ic.faceup_hosted_cards[i] as CardRecord
			if cr != null and cr.id == record.id:
				ic.faceup_hosted_cards.remove_at(i)
				return


# ── GAMEDRAGON Pro helpers ────────────────────────────────────────────────────

# Returns true if at least one GAMEDRAGON Pro in the rig is attached to this breaker.
func has_gamedragon_attached(breaker: InstalledCard) -> bool:
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic != null and ic.card_id == "gamedragon_pro" \
				and ic.hosted_on_id == breaker.runtime_instance_id:
			return true
	return false


# Returns the total +strength bonus granted to a breaker by attached GAMEDRAGON Pros.
func gamedragon_breaker_bonus(breaker: InstalledCard) -> int:
	var bonus := 0
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic != null and ic.card_id == "gamedragon_pro" \
				and ic.hosted_on_id == breaker.runtime_instance_id:
			bonus += 1
	return bonus


# Returns the run-level accumulated strength boost for a specific icebreaker.
func get_run_level_boost(breaker_instance_id: String) -> int:
	return run_level_strength_boosts.get(breaker_instance_id, 0)


# ── Memory Unit tracking ───────────────────────────────────────────────────────

# Base MU from runner identity (default 4 per rules if identity has none set)
func runner_base_mu() -> int:
	if runner_identity != null and runner_identity.memory_limit > 0:
		return runner_identity.memory_limit
	return 4   # default per rules

# Additional MU granted by installed hardware/resources (e.g. Pennyshaver +1)
func runner_mu_bonus() -> int:
	var bonus := 0
	for mod in _state_modifiers.get("mu_bonus", []):
		bonus += (mod as Dictionary).get("value", 0) as int
	return bonus

# Total MU the runner has available
func runner_total_mu() -> int:
	return runner_base_mu() + runner_mu_bonus()

# MU currently consumed by installed programs (including those hosted on ice)
func runner_mu_used() -> int:
	var used := 0
	for card in runner_rig:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.card_record != null and c.card_record.memory_cost > 0:
			used += c.card_record.memory_cost
	# Also count programs hosted on ice
	for server in servers.values():
		for ice in (server as Server).ice:
			for hosted in (ice as InstalledCard).hosted_cards:
				var h: InstalledCard = hosted as InstalledCard
				if h != null and h.card_record != null and h.card_record.memory_cost > 0:
					used += h.card_record.memory_cost
	return used

# MU still available for programs
func runner_mu_available() -> int:
	return runner_total_mu() - runner_mu_used()

func runner_link_bonus() -> int:
	var bonus := 0
	for mod in _state_modifiers.get("link_bonus", []):
		bonus += (mod as Dictionary).get("value", 0) as int
	return bonus

func runner_total_link() -> int:
	var base: int = runner_identity.base_link if runner_identity != null and runner_identity.base_link >= 0 else 0
	return base + runner_link_bonus()

# Set by TurnManager at game start based on identities (6 for starters, 7 otherwise)
var agenda_points_to_win: int = 7

# ── Event log ─────────────────────────────────────────────────────────────────
var event_log: Array = []

# Holds active structural events. Format: {"event_name": Array[Dictionary]}
var _event_listeners: Dictionary = {}

# Holds constant environmental modifications. Format: {"modifier_type": Array[Dictionary]}
var _state_modifiers: Dictionary = {}


# ── Initialisation ────────────────────────────────────────────────────────────

func _init() -> void:
	for id in ["hq", "rd", "archives"]:
		servers[id] = Server.make(id)


# ── Server management ─────────────────────────────────────────────────────────

func get_server(server_id: String) -> Server:
	return servers.get(server_id, null)

func remove_meta_if_exists(key: String) -> void:
	if has_meta(key):
		remove_meta(key)

# Returns all programs available during an encounter with a specific ice:
# the normal rig PLUS any programs hosted on that ice (Botulus, Tranquilizer).
func all_programs_for_encounter(ice_card: InstalledCard) -> Array:
	var result: Array = runner_rig.duplicate()
	if ice_card != null:
		for hosted in ice_card.hosted_cards:
			if not result.has(hosted):
				result.append(hosted)
	return result

# Find a piece of ice anywhere in the Corp's servers by instance_id.
func get_ice_by_instance_id(instance_id: String) -> InstalledCard:
	for server in servers.values():
		var s: Server = server as Server
		for ice in s.ice:
			var c: InstalledCard = ice as InstalledCard
			if c.runtime_instance_id == instance_id:
				return c
	return null

func create_remote_server() -> Server:
	var idx := 0
	while servers.has("remote_%d" % idx):
		idx += 1
	var id     := "remote_%d" % idx
	var server := Server.make(id)
	servers[id] = server
	return server

# Returns false when the Corp identity limits remote servers and the cap is already reached.
func can_create_new_remote_server() -> bool:
	if corp_identity != null and corp_identity.id == "a_teia_ip_recovery":
		return get_remote_servers().size() < 2
	# Earth Station: SEA Headquarters / Ascending to Orbit — Limit 1 remote server (both faces).
	if corp_identity != null and corp_identity.id == "earth_station_sea_headquarters":
		return get_remote_servers().size() < 1
	return true

# Total additional credit cost the Runner must pay (on top of the click) to make a
# run on the given server, from passive identity modifiers (e.g. Earth Station).
func additional_run_cost_credits(server_id: String) -> int:
	var total := 0
	for mod in _state_modifiers.get("additional_run_cost_credits", []):
		var m: Dictionary = mod as Dictionary
		var cond: Dictionary = m.get("conditions", {}) as Dictionary
		var cond_server: String = cond.get("server", "")
		if cond_server == "hq" and server_id == "hq":
			total += m.get("value", 0) as int
		elif cond_server == "remote" and server_id.begins_with("remote_"):
			total += m.get("value", 0) as int
	total += additional_run_cost_from_hosted_counters(server_id).get("credits", 0)
	return total


# Downfall: Cold Site Server / Reduced Service — rezzed upgrades in a server's
# root that impose additional run costs scaled by their hosted counters.
func additional_run_cost_from_hosted_counters(server_id: String) -> Dictionary:
	var result := {"credits": 0, "clicks": 0}
	if not has_meta("ability_registry") or not has_method("get_server"):
		return result
	var arc_ab_reg: AbilityRegistry = get_meta("ability_registry") as AbilityRegistry
	var arc_srv: Object = get_server(server_id)
	if arc_srv == null:
		return result
	for arc_root in (arc_srv as Server).root:
		var arc_card: InstalledCard = arc_root as InstalledCard
		if arc_card == null or not arc_card.is_rezzed:
			continue
		var arc_ab: Dictionary = arc_ab_reg._abilities.get(arc_card.card_id, {}) as Dictionary
		var arc_def: Dictionary = arc_ab.get("additional_run_cost_from_hosted_counters", {}) as Dictionary
		if arc_def.is_empty():
			continue
		var arc_counter: String = arc_def.get("counter", "power")
		var arc_count: int = arc_card.get_counter(arc_counter)
		result["credits"] += int(arc_def.get("credits_per_counter", 0)) * arc_count
		result["clicks"]  += int(arc_def.get("clicks_per_counter", 0)) * arc_count
	return result


func additional_run_cost_clicks(server_id: String) -> int:
	return additional_run_cost_from_hosted_counters(server_id).get("clicks", 0)

func get_remote_servers() -> Array:
	var result: Array = []
	for key in servers:
		if (servers[key] as Server).is_remote():
			result.append(servers[key])
	return result

func remove_empty_remote_servers() -> void:
	var to_remove: Array = []
	for key in servers:
		var s: Server = servers[key] as Server
		if s.is_remote() and s.is_empty():
			to_remove.append(key)
	for key in to_remove:
		servers.erase(key)


# ── Installed card queries ────────────────────────────────────────────────────

func all_installed() -> Array:
	var result: Array = []
	for server in servers.values():
		var s: Server = server as Server
		result.append_array(s.ice)
		result.append_array(s.root)
	return result

func get_runner_installed_by_type(card_type: String) -> Array:
	return runner_rig.filter(func(c: InstalledCard): return c.card_record != null and c.card_record.card_type == card_type)

# Query by static database card slug (e.g. "sure-gamble", "tollbooth")
func get_installed_card_by_id(card_id: String) -> InstalledCard:
	for card in all_installed():
		var c: InstalledCard = card as InstalledCard
		if c.card_id == card_id:
			return c
	for card in runner_rig:
		var c: InstalledCard = card as InstalledCard
		if c.card_id == card_id:
			return c
	return null

# Query by unique engine board instance id (e.g. "ice_1749204")
func get_installed_card_by_instance_id(instance_id: String) -> InstalledCard:
	for card in all_installed():
		var c: InstalledCard = card as InstalledCard
		if c.runtime_instance_id == instance_id:
			return c
	for card in runner_rig:
		var c: InstalledCard = card as InstalledCard
		if c.runtime_instance_id == instance_id:
			return c
	# Also check programs hosted on ice (Botulus, Tranquilizer) — these are stored
	# in ice_card.hosted_cards, not in runner_rig.
	for server in servers.values():
		for ice_card in (server as Server).ice:
			for hosted in (ice_card as InstalledCard).hosted_cards:
				var hc: InstalledCard = hosted as InstalledCard
				if hc != null and hc.runtime_instance_id == instance_id:
					return hc
	# Also check programs hosted on daemon rig programs (Muse) — stored in the daemon's
	# hosted_cards array; not added to runner_rig so they consume zero extra MU.
	for rig_card in runner_rig:
		var rc: InstalledCard = rig_card as InstalledCard
		if rc == null:
			continue
		for hosted in rc.hosted_cards:
			var hc: InstalledCard = hosted as InstalledCard
			if hc != null and hc.runtime_instance_id == instance_id:
				return hc
	# Also check scored agendas — needed for Dividends counter effects that fire
	# during on_score (the card has already been removed from its server by then).
	for card in corp_score_area_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return c
	# Also check runner score area (stolen agendas with ongoing effects, e.g. The Basalt Spire).
	for card in runner_score_area_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return c
	# Also check active lockdown operations (Uprising) — remain in play until trashed
	# at the start of the Corp's next turn.
	for card in active_lockdown_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return c
	return null


# Find a scored Corp agenda by runtime_instance_id.
func get_scored_agenda_by_instance_id(instance_id: String) -> InstalledCard:
	for card in corp_score_area_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return c
	# Also search runner's score area (for Corp abilities usable after steal, e.g. Next Big Thing)
	for card in runner_score_area_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return c
	return null


# ── Registry Mutators ─────────────────────────────────────────────────────────

func register_listener(event_type: String, instance_id: String, ability_def: Dictionary) -> void:
	if not _event_listeners.has(event_type):
		_event_listeners[event_type] = []
	# Guard against duplicate registration for the same card instance
	for existing in _event_listeners[event_type]:
		if (existing as Dictionary).get("card_instance_id", "") == instance_id:
			return
	_event_listeners[event_type].append({
		"card_instance_id": instance_id,
		"ability_def": ability_def
	})

func register_modifier(mod_type: String, instance_id: String, value_modifier: int, conditions: Dictionary = {}, extra: Dictionary = {}) -> void:
	if not _state_modifiers.has(mod_type):
		_state_modifiers[mod_type] = []
	# Guard against duplicate registration
	for existing in _state_modifiers[mod_type]:
		if (existing as Dictionary).get("card_instance_id", "") == instance_id:
			return
	var entry := {
		"card_instance_id": instance_id,
		"value": value_modifier,
		"conditions": conditions
	}
	# Merge any extra fields (e.g. card_id, method for dynamic_base_strength)
	for key in extra:
		entry[key] = extra[key]
	_state_modifiers[mod_type].append(entry)

func unregister_all_card_effects(instance_id: String) -> void:
	for event_type in _event_listeners:
		var list: Array = _event_listeners[event_type]
		for i in range(list.size() - 1, -1, -1):
			if list[i]["card_instance_id"] == instance_id:
				list.remove_at(i)
				
	for mod_type in _state_modifiers:
		var list: Array = _state_modifiers[mod_type]
		for i in range(list.size() - 1, -1, -1):
			if list[i]["card_instance_id"] == instance_id:
				list.remove_at(i)

# Like unregister_all_card_effects but preserves a single event type's listener.
# Used by trash_self_on_use (Boomerang) to keep run_end alive until after the run.
func unregister_card_effects_except_event(instance_id: String, keep_event: String) -> void:
	for event_type in _event_listeners:
		if event_type == keep_event:
			continue
		var list: Array = _event_listeners[event_type]
		for i in range(list.size() - 1, -1, -1):
			if list[i]["card_instance_id"] == instance_id:
				list.remove_at(i)
	for mod_type in _state_modifiers:
		var list: Array = _state_modifiers[mod_type]
		for i in range(list.size() - 1, -1, -1):
			if list[i]["card_instance_id"] == instance_id:
				list.remove_at(i)


# ── Dynamic Cost and Value Queries ────────────────────────────────────────────

func query_rez_cost(card: InstalledCard) -> int:
	var base_cost: int = card.card_record.cost if card.card_record else 0
	base_cost = max(0, base_cost)

	var total_mod := 0

	# Standard rez_cost modifiers (numeric, with optional conditions)
	for mod in _state_modifiers.get("rez_cost", []):
		if _evaluate_modifier_condition(mod["conditions"] as Dictionary, card):
			total_mod += mod["value"] as int

	# Midnight Sun Ivik: rez cost reduced by 1 per currently-rezzed code gate ice.
	# The modifier is registered on Ivik itself; only applies when rezzing Ivik.
	for mod in _state_modifiers.get("rez_cost_reduction_per_rezzed_code_gate", []):
		var d := mod as Dictionary
		if d.get("card_instance_id", "") == card.runtime_instance_id:
			total_mod -= count_rezzed_code_gate_ice()

	# Midnight Sun Cat's Cradle: each code gate ice costs 1cr more to rez.
	# The modifier is registered on Cat's Cradle (runner rig); applies globally to code gates.
	if card.card_record != null and card.card_record.has_subtype("code_gate"):
		for mod in _state_modifiers.get("corp_ice_rez_cost_increase_by_subtype", []):
			var d := mod as Dictionary
			if d.get("subtype", "") == "code_gate":
				total_mod += d.get("value", 1) as int

	return max(0, base_cost + total_mod)

func _evaluate_modifier_condition(cond: Dictionary, card: InstalledCard) -> bool:
	if cond.is_empty():
		return true
	if cond.has("card_type") and card.card_record.card_type != cond["card_type"]:
		return false
	if cond.has("zone") and card.zone != cond["zone"]:
		return false
	return true


# ── Event Dispatching Engine ──────────────────────────────────────────────────

func notify_event(event_type: String, event_data: Dictionary, interpreter: AbilityInterpreter) -> void:
	if not _event_listeners.has(event_type):
		return
		
	var active_triggers: Array = _event_listeners[event_type]
	var corp_triggers: Array[Dictionary] = []
	var runner_triggers: Array[Dictionary] = []
	
	for trigger in active_triggers:
		var owner = get_card_owner_by_instance_id(trigger["card_instance_id"] as String)
		if owner == "corp":
			corp_triggers.append(trigger)
		else:
			runner_triggers.append(trigger)
			
	if active_player == "corp":
		await _execute_player_trigger_queue(corp_triggers, "corp", event_data, interpreter)
		await _execute_player_trigger_queue(runner_triggers, "runner", event_data, interpreter)
	else:
		await _execute_player_trigger_queue(runner_triggers, "runner", event_data, interpreter)
		await _execute_player_trigger_queue(corp_triggers, "corp", event_data, interpreter)


func _execute_player_trigger_queue(triggers: Array[Dictionary], player: String, event_data: Dictionary, interpreter: Object) -> void:
	if triggers.is_empty():
		return
		
	var dm = corp_decision_maker if player == "corp" else runner_decision_maker
	
	# While simultaneous triggers exist, let the choice maker pick execution order
	while not triggers.is_empty():
		var chosen_idx := 0
		if not simulation_mode and triggers.size() > 1 and dm != null and dm.has_method("choose_trigger_order"):
			chosen_idx = await dm.choose_trigger_order(triggers, self)
			
		# pop_at removes the element AND returns it cleanly
		var targeting_trigger: Dictionary = triggers.pop_at(chosen_idx)

		# Once-per-turn guard: if the ability block carries "once_per_turn_key",
		# skip firing if this card has already fired that key this turn.
		var opt_key: String = (targeting_trigger["ability_def"] as Dictionary).get("once_per_turn_key", "")
		if opt_key != "":
			var opt_iid: String = targeting_trigger.get("card_instance_id", "")
			var opt_full_key := "%s:%s" % [opt_iid, opt_key]
			if once_per_turn_triggered.get(opt_full_key, false):
				continue   # already fired this turn — skip
			once_per_turn_triggered[opt_full_key] = true

		# Midnight Sun: Light the Fire — suppress abilities of root cards in the targeted server.
		var ltf_server: String = run_modifiers.get("light_the_fire_server", "")
		if ltf_server != "":
			var ltf_trigger_iid: String = targeting_trigger.get("card_instance_id", "")
			if ltf_trigger_iid != "":
				var ltf_trigger_ic: InstalledCard = get_installed_card_by_instance_id(ltf_trigger_iid)
				if ltf_trigger_ic != null and ltf_trigger_ic.zone == "root" \
						and ltf_trigger_ic.server_id == ltf_server:
					continue  # suppressed by Light the Fire

		# Parhelion: Klevetnik — skip this card's abilities if it is currently suppressed.
		var klev_iid: String = targeting_trigger.get("card_instance_id", "")
		if klev_iid != "" and klevetnik_disabled_iids.has(klev_iid):
			send_log("[Klevetnik] %s's abilities are suppressed — skipping trigger." % klev_iid)
			continue

		# Set transient variable — merge card's own instance_id so self-referencing
		# effects (add_self_counters, etc.) can find the owning card
		var merged_data: Dictionary = event_data.duplicate()
		merged_data["card_instance_id"] = klev_iid
		self.current_event_data = merged_data
		await interpreter.execute_trigger(targeting_trigger["ability_def"] as Dictionary, self)


# Explicit board state scan to determine whether the Corp or Runner controls the effect
func get_card_owner_by_instance_id(instance_id: String) -> String:
	# 1. Check Corp servers
	for server in servers.values():
		var s: Server = server as Server
		for c in s.ice:
			if (c as InstalledCard).runtime_instance_id == instance_id:
				return "corp"
		for c in s.root:
			if (c as InstalledCard).runtime_instance_id == instance_id:
				return "corp"
	# 2. Check Runner Rig
	for card in runner_rig:
		var c: InstalledCard = card as InstalledCard
		if c.runtime_instance_id == instance_id:
			return "runner"
	# 3. Scored agendas (Dividends click actions)
	for card in corp_score_area_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return "corp"
	# 4. Runner score area (stolen agendas with ongoing effects, e.g. The Basalt Spire)
	for card in runner_score_area_cards:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.runtime_instance_id == instance_id:
			return "runner"
	# 5. Identity fallbacks
	if instance_id == "identity_runner" or instance_id.begins_with("runner_identity"):
		return "runner"
	if instance_id == "identity_corp":
		return "corp"
	return "corp"


# ── Score queries ─────────────────────────────────────────────────────────────

func corp_agenda_points() -> int:
	var total := 0
	for i in range(corp_score_area.size()):
		var record: CardRecord = corp_score_area[i] as CardRecord
		var pts = record.agenda_points
		# Megaprix Qualifier: worth 1 more agenda point while it has a hosted agenda counter.
		if record.id == "megaprix_qualifier" and i < corp_score_area_cards.size():
			var ic: InstalledCard = corp_score_area_cards[i] as InstalledCard
			if ic != null and ic.get_counter("agenda") > 0:
				pts += 1
		total += pts
	return total

func runner_agenda_points() -> int:
	var total := 0
	for i in range(runner_score_area.size()):
		var record: CardRecord = runner_score_area[i] as CardRecord
		var pts = record.agenda_points
		if i < runner_score_area_cards.size():
			var ic: InstalledCard = runner_score_area_cards[i] as InstalledCard
			if ic != null:
				# Project Vacheron: worth 0 agenda points while it has hosted agenda counters.
				if record.id == "project_vacheron" and ic.get_counter("agenda") > 0:
					pts = 0
				# Megaprix Qualifier: worth 1 more agenda point while it has a hosted agenda counter.
				elif record.id == "megaprix_qualifier" and ic.get_counter("agenda") > 0:
					pts += 1
		total += pts
	# Nightmare Archive (Parhelion): each copy in the Runner's score area is worth -1 point.
	total -= runner_nightmare_archive_count
	return total


# Parhelion Issuaq Adaptics: each power counter on the identity reduces the Corp's
# win threshold by 1 (minimum 1).  All win-condition checks go through this.
func corp_points_to_win() -> int:
	var base: int = agenda_points_to_win
	if corp_identity != null and corp_identity.id == "issuaq_adaptics_sustaining_diversity":
		base -= corp_identity_counters.get("power", 0)
	return max(1, base)


# ── Win conditions (rule 1.7) ─────────────────────────────────────────────────
# Every score-based win goes through check_win(): the Corp at corp_points_to_win()
# (Issuaq lowers it), the Runner at agenda_points_to_win or with 3 assassination
# agendas (Jeitinho). If both sides meet a condition together the game is a draw
# (rule 1.7.1a). Call it after anything that changes a score; TurnManager emits
# the game_over signal at its next _check_win_conditions().
# Returns true when the game is over, including when it already was.
func check_win() -> bool:
	if game_over:
		return true
	var corp_pts: int   = corp_agenda_points()
	var runner_pts: int = runner_agenda_points()
	var corp_wins: bool        = corp_pts >= corp_points_to_win()
	var runner_points_win: bool = runner_pts >= agenda_points_to_win
	var runner_wins: bool      = runner_points_win or runner_assassination_agendas >= 3
	if corp_wins and runner_wins:
		end_game("draw", "Both players reached a winning score at once (Corp %d, Runner %d)" % [corp_pts, runner_pts])
	elif corp_wins:
		end_game("corp", "%s scored %d agenda points" % [corp_name(), corp_pts])
	elif runner_points_win:
		end_game("runner", "%s scored %d agenda points" % [runner_name(), runner_pts])
	elif runner_wins:
		end_game("runner", "%s assembled 3 assassination agendas" % runner_name())
	return game_over


# Ends the game. winner is "corp", "runner" or "draw". The first ending stands:
# a later call does nothing, so a check after the game ended cannot overwrite it.
func end_game(who: String, reason: String) -> void:
	if game_over:
		return
	game_over  = true
	winner     = who
	win_reason = reason


# ── Drawing (rule 1.7.2c) ─────────────────────────────────────────────────────
# Every draw goes through draw_cards(). Cards are drawn one at a time. When the
# Corp must draw from an empty R&D it loses (rule 1.7.2c), so drawing 2 from a
# 1-card R&D draws 1 and then ends the game. When the Runner's stack is empty the
# Runner just stops drawing. Returns the CardRecords drawn; callers log and
# signal. Optional draws ("may draw") should check the deck first: choosing to
# draw from an empty R&D loses the game.
func draw_cards(side: String, amount: int) -> Array:
	var deck: Array = corp_deck if side == "corp" else runner_deck
	var hand: Array = corp_hand if side == "corp" else runner_hand
	var drawn: Array = []
	for _i in range(amount):
		if game_over:
			break
		if deck.is_empty():
			if side == "corp":
				send_log("%s must draw from an empty R&D — %s loses!" % [corp_name(), corp_name()])
				end_game("runner", "%s had to draw from an empty R&D" % corp_name())
			else:
				send_log("%s's stack is empty — cannot draw." % runner_name())
			break
		var card: CardRecord = deck.pop_front() as CardRecord
		hand.append({"card_id": card.id, "card_record": card})
		drawn.append(card)
	return drawn

# ── Threat ────────────────────────────────────────────────────────────────────
# "Threat level" is the runner's current agenda point total.
# Cards with "threat X" abilities are active whenever threat_level() >= X.
# All threat checks go through this single function so the definition stays
# consistent and can be extended later (e.g. threat bonuses from identity
# abilities) without touching every card.
func threat_level() -> int:
	return runner_agenda_points()


# ── Credit helpers ────────────────────────────────────────────────────────────

func query_breaker_strength_bonus() -> int:
	# Sum all active breaker_strength modifiers (e.g. Turbine)
	var total := 0
	var mods: Array = _state_modifiers.get("breaker_strength", [])
	for mod in mods:
		total += mod.get("value", 0) as int
	return total


func query_ice_strength_modifier() -> int:
	# Sum all active ice_strength modifiers (e.g. The Tungsten Tailor: -1 to all ice).
	# Returns a negative number when reductions are active.
	var total := 0
	var mods: Array = _state_modifiers.get("ice_strength", [])
	for mod in mods:
		total += mod.get("value", 0) as int
	return total


func query_dynamic_breaker_base(breaker: InstalledCard) -> int:
	# Returns a dynamic base strength for a specific breaker, or -1 if none applies.
	if breaker.card_record == null:
		return -1
	var mods: Array = _state_modifiers.get("dynamic_base_strength", [])
	for mod in mods:
		var d := mod as Dictionary
		if d.get("card_id", "") != breaker.card_id:
			continue
		var method: String = d.get("method", "")
		match method:
			"installed_icebreaker_count":
				# Both Unity and Echelon count all installed icebreakers including themselves
				return count_installed_icebreakers()
			"fracter_in_heap_count":
				# Rising Tide: +1 strength per fracter in the heap
				return count_fracters_in_heap()
			"shibboleth_threat_penalty":
				# Shibboleth (TAI): printed strength minus 2 at Threat 4.
				var shib_base: int = breaker.card_record.strength if breaker.card_record != null else 4
				return shib_base - (2 if threat_level() >= 4 else 0)
			"core_damage_taken":
				# Midnight Sun Begemot: strength equals runner's total core damage taken.
				return runner_core_damage_taken
	return -1


func count_installed_icebreakers() -> int:
	var count := 0
	for card in runner_rig:
		var c: InstalledCard = card as InstalledCard
		if c == null or c.card_record == null:
			continue
		if c.card_record.has_subtype("icebreaker") or \
		   c.card_record.subtypes.any(func(s): return s in ["fracter", "decoder", "killer", "ai"]):
			count += 1
	return count


func can_rez_ice_anytime_this_run() -> bool:
	# Rime: "During runs against this server, you can rez this ice any time
	# you could rez non-ice cards." Returns true if any unrezzed ice on the
	# currently-attacked server grants this timing.
	if not run_active:
		return false
	if not has_meta("ability_registry"):
		return false
	if not has_method("get_server"):
		return false
	var rime_srv: Object = get_server(run_target_server)
	if rime_srv == null:
		return false
	var rime_ab_reg: AbilityRegistry = get_meta("ability_registry") as AbilityRegistry
	for rime_ice in (rime_srv as Server).ice:
		var rime_ic: InstalledCard = rime_ice as InstalledCard
		if rime_ic == null or rime_ic.is_rezzed:
			continue
		var rime_ab: Dictionary = rime_ab_reg._abilities.get(rime_ic.card_id, {}) as Dictionary
		if rime_ab.get("rez_anytime_during_run_on_own_server", false):
			return true
	return false


func count_fracters_in_heap() -> int:
	# Count fracter icebreakers in the runner's discard pile (heap).
	# Used by Rising Tide's dynamic base-strength modifier.
	var count := 0
	for card in runner_discard:
		var r: CardRecord = card as CardRecord
		if r == null:
			continue
		if r.has_subtype("fracter") or r.subtypes.any(func(s): return s == "fracter"):
			count += 1
	return count


func corp_max_hand_size() -> int:
	return 5 + corp_hand_size_bonus

func runner_max_hand_size() -> int:
	return 5 + runner_hand_size_bonus - runner_core_damage_taken \
		+ query_hackerspace_hand_size_bonus() \
		+ query_hippocampic_hand_size_bonus() \
		+ query_marrow_hand_size_bonus() \
		+ query_passive_hand_size_bonus() \
		- query_keeling_hand_size_penalty()

func query_passive_hand_size_bonus() -> int:
	var bonus := 0
	for mod in _state_modifiers.get("runner_hand_size_bonus", []):
		bonus += int((mod as Dictionary).get("value", 0))
	return bonus


# Hippocampic Mechanocytes (Parhelion): +1 max hand size per power counter on each installed copy.
func query_hippocampic_hand_size_bonus() -> int:
	var bonus := 0
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic != null and ic.card_id == "hippocampic_mechanocytes":
			bonus += ic.get_counter("power")
	return bonus


# Marrow (Midnight Sun): +3 max hand size while Marrow is installed in the rig.
func query_marrow_hand_size_bonus() -> int:
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic != null and ic.card_id == "marrow":
			return 3
	return 0


# Dr. Vientiane Keeling (Parhelion): −1 max hand size per power counter on each rezzed copy.
func query_keeling_hand_size_penalty() -> int:
	var penalty := 0
	for srv in servers.values():
		var s: Server = srv as Server
		for root_c in s.root:
			var ic: InstalledCard = root_c as InstalledCard
			if ic != null and ic.is_rezzed and ic.card_id == "dr_vientiane_keeling":
				penalty += ic.get_counter("power")
	return penalty


# Odore (Uprising): counts all installed Runner cards with the given subtype
# (e.g. "virtual"), regardless of card type.
func count_installed_by_subtype(subtype: String) -> int:
	var count := 0
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic != null and ic.card_record != null and ic.card_record.has_subtype(subtype):
			count += 1
	return count


# Tremolo (Parhelion): counts all installed Runner hardware with the "cybernetic" subtype.
func count_installed_cybernetic_hardware() -> int:
	var count := 0
	for rig_c in runner_rig:
		var ic: InstalledCard = rig_c as InstalledCard
		if ic != null and ic.card_record != null \
				and ic.card_record.card_type == "hardware" \
				and ic.card_record.has_subtype("cybernetic"):
			count += 1
	return count


# Pulse (Parhelion): counts all rezzed ice with the "harmonic" subtype across all servers.
func count_rezzed_harmonic_ice() -> int:
	var count := 0
	for srv in servers.values():
		var s: Server = srv as Server
		for ice_c in s.ice:
			var ic: InstalledCard = ice_c as InstalledCard
			if ic != null and ic.is_rezzed and ic.card_record != null \
					and ic.card_record.has_subtype("harmonic"):
				count += 1
	return count


# Midnight Sun Ivik: count rezzed code gate ice across all Corp servers.
func count_rezzed_code_gate_ice() -> int:
	var count := 0
	for srv in servers.values():
		var s: Server = srv as Server
		for ice_c in s.ice:
			var ic: InstalledCard = ice_c as InstalledCard
			if ic != null and ic.is_rezzed and ic.card_record != null \
					and ic.card_record.has_subtype("code_gate"):
				count += 1
	return count


# Midnight Sun Bathynomus: returns server-location-dependent strength bonus for ice.
# Scans _state_modifiers["server_strength_bonus"] for this ice's instance_id.
func query_server_strength_bonus(ice: InstalledCard) -> int:
	var bonus := 0
	for mod in _state_modifiers.get("server_strength_bonus", []):
		var d := mod as Dictionary
		if d.get("card_instance_id", "") == ice.runtime_instance_id \
				and ice.server_id == d.get("server", "___never___"):
			bonus += d.get("value", 0) as int
	return bonus


# Hackerspace (VP6): +2 max hand size while it hosts at least one companion AND one connection.
func query_hackerspace_hand_size_bonus() -> int:
	for rig_entry in runner_rig:
		var ic: InstalledCard = rig_entry as InstalledCard
		if ic == null or ic.card_id != "hackerspace":
			continue
		var has_companion := false
		var has_connection := false
		for hosted in ic.hosted_runner_resources:
			var h: InstalledCard = hosted as InstalledCard
			if h == null or h.card_record == null:
				continue
			if h.card_record.has_subtype("companion"):
				has_companion = true
			if h.card_record.has_subtype("connection"):
				has_connection = true
		if has_companion and has_connection:
			return 2
	return 0


func get_credits(subject: String) -> int:
	match subject:
		"corp":   return corp_credits
		"runner": return runner_credits
	push_error("GameContext: unknown subject '%s'" % subject)
	return 0

# Total credits available to the runner including Overclock, Concerto, bad publicity, and
# central-run recurring credits (Cezve: spendable only on HQ/R&D/Archives runs).
func runner_available_credits() -> int:
	var total: int = runner_credits \
		+ run_modifiers.get("overclock_credits", 0) \
		+ run_modifiers.get("concerto_credits", 0) \
		+ run_modifiers.get("bad_pub_credits", 0)
	# MS-L012 Cezve: add central-run recurring credits only during central runs
	if run_active and run_target_server in ["hq", "rd", "archives"]:
		for mod in _state_modifiers.get("runner_central_run_recurring_credits", []):
			var d := mod as Dictionary
			var iid: String = d.get("card_instance_id", "")
			var card := get_installed_card_by_instance_id(iid)
			if card != null:
				total += card.get_counter("recurring_credits")
	return total

# Spend runner credits, drawing from Overclock → bad pub → own pool in order.
# Both Overclock and bad pub are "outside the credit pool" for Shackleton Grid.
# Returns false if insufficient total credits.
func runner_spend_credits(amount: int, reason: String = "") -> bool:
	var overclock:  int = run_modifiers.get("overclock_credits",  0)
	var concerto:   int = run_modifiers.get("concerto_credits",   0)
	var bad_pub:    int = run_modifiers.get("bad_pub_credits",    0)
	# Uprising — Mantle: "You can spend hosted credits to install or use
	# programs and hardware." Spends tagged reason: "other" (run costs, trace
	# costs, event/operation costs, etc.) cannot be paid from Mantle-style
	# recurring credits.
	var program_recurring: int = 0
	if reason != "other":
		for prc_mod in _state_modifiers.get("runner_program_run_recurring_credits", []):
			var prc_d := prc_mod as Dictionary
			var prc_card := get_installed_card_by_instance_id(prc_d.get("card_instance_id", "") as String)
			if prc_card != null:
				program_recurring += prc_card.get_counter("recurring_credits")
	var total: int      = runner_credits + overclock + concerto + bad_pub + program_recurring
	if total < amount:
		return false

	var remaining: int = amount

	# 1. Drain Overclock first (run-event outside credits)
	var from_overclock: int = min(remaining, overclock)
	run_modifiers["overclock_credits"] = overclock - from_overclock
	remaining -= from_overclock
	if from_overclock > 0 and run_active:
		runner_outside_credits_spent_pending += from_overclock

	# 2. Drain Concerto credits (run-event outside credits)
	var from_concerto: int = min(remaining, concerto)
	run_modifiers["concerto_credits"] = concerto - from_concerto
	remaining -= from_concerto
	if from_concerto > 0 and run_active:
		runner_outside_credits_spent_pending += from_concerto

	# 3. Drain bad publicity fund
	var from_bad_pub: int = min(remaining, bad_pub)
	run_modifiers["bad_pub_credits"] = bad_pub - from_bad_pub
	remaining -= from_bad_pub
	if from_bad_pub > 0 and run_active:
		runner_outside_credits_spent_pending += from_bad_pub

	# 4. MS-L012 Cezve: drain central-run recurring credits before own pool
	if run_active and run_target_server in ["hq", "rd", "archives"]:
		for mod in _state_modifiers.get("runner_central_run_recurring_credits", []):
			if remaining <= 0:
				break
			var d := mod as Dictionary
			var iid: String = d.get("card_instance_id", "")
			var card := get_installed_card_by_instance_id(iid)
			if card != null:
				var avail: int = card.get_counter("recurring_credits")
				var spend: int = min(avail, remaining)
				if spend > 0:
					card.remove_counter("recurring_credits", spend)
					send_log("%s: spends %d Cezve recurring credit(s) (%d remaining)." % [
						card.display_name(), spend, card.get_counter("recurring_credits")])
					remaining -= spend
					runner_outside_credits_spent_pending += spend

	# 5. Mantle (and similar): drain hosted recurring credits usable for
	#    program/hardware install-or-use costs (not "other" spends).
	for prc_mod in (_state_modifiers.get("runner_program_run_recurring_credits", []) if reason != "other" else []):
		if remaining <= 0:
			break
		var prc_d2 := prc_mod as Dictionary
		var prc_card2 := get_installed_card_by_instance_id(prc_d2.get("card_instance_id", "") as String)
		if prc_card2 != null:
			var prc_avail: int = prc_card2.get_counter("recurring_credits")
			var prc_spend: int = min(prc_avail, remaining)
			if prc_spend > 0:
				prc_card2.remove_counter("recurring_credits", prc_spend)
				send_log("%s: spends %d hosted recurring credit(s) (%d remaining)." % [
					prc_card2.display_name(), prc_spend, prc_card2.get_counter("recurring_credits")])
				remaining -= prc_spend
				if run_active:
					runner_outside_credits_spent_pending += prc_spend

	# 6. Drain own credit pool
	runner_credits -= remaining
	return true


# ── Recurring credit helpers ──────────────────────────────────────────────────

# Total credits available for trash costs: own pool + Overclock + Concerto + bad pub + Azimat recurring.
func runner_trash_credits_available() -> int:
	var total: int = runner_credits \
		+ run_modifiers.get("overclock_credits", 0) \
		+ run_modifiers.get("concerto_credits", 0) \
		+ run_modifiers.get("bad_pub_credits", 0)
	for mod in _state_modifiers.get("runner_trash_recurring_credits", []):
		var d := mod as Dictionary
		var iid: String = d.get("card_instance_id", "")
		var card := get_installed_card_by_instance_id(iid)
		if card != null:
			total += card.get_counter("recurring_credits")
	return total


# Spend credits for a trash cost: drain Azimat recurring credits first, then Overclock, then pool.
func runner_spend_for_trash(amount: int) -> bool:
	if runner_trash_credits_available() < amount:
		return false
	var remaining := amount
	# Drain recurring trash credits first (e.g. Azimat)
	for mod in _state_modifiers.get("runner_trash_recurring_credits", []):
		if remaining <= 0:
			break
		var d := mod as Dictionary
		var iid: String = d.get("card_instance_id", "")
		var card := get_installed_card_by_instance_id(iid)
		if card != null:
			var avail: int = card.get_counter("recurring_credits")
			var spend: int = min(avail, remaining)
			if spend > 0:
				card.remove_counter("recurring_credits", spend)
				send_log("%s: spends %d recurring credit(s) on trash (%d remaining)." % [
					card.display_name(), spend, card.get_counter("recurring_credits")
				])
				remaining -= spend
				# VP65 Shackleton Grid: recurring credits are "outside the credit pool"
				if run_active:
					runner_outside_credits_spent_pending += spend
	# Then drain Overclock pool
	if remaining > 0:
		var overclock: int = run_modifiers.get("overclock_credits", 0)
		var from_oc: int = min(remaining, overclock)
		if from_oc > 0:
			run_modifiers["overclock_credits"] = overclock - from_oc
			remaining -= from_oc
			# VP65 Shackleton Grid: Overclock is "outside the credit pool"
			if run_active:
				runner_outside_credits_spent_pending += from_oc
	# Finally drain runner's own credits
	if remaining > 0:
		runner_credits -= remaining
	return true


# Total credits Corp can use to rez a card on a specific server: corp pool + Mahkota recurring.
func corp_rez_credits_available(server_id: String) -> int:
	var total: int = corp_credits
	for mod in _state_modifiers.get("corp_rez_recurring_credits", []):
		var d := mod as Dictionary
		if d.get("server_id", "") == server_id:
			var iid: String = d.get("card_instance_id", "")
			var card := get_installed_card_by_instance_id(iid)
			if card != null and card.is_rezzed:
				total += card.get_counter("recurring_credits")
	return total


# Spend credits for a rez cost: drain Mahkota recurring credits first, then corp pool.
func corp_spend_for_rez(amount: int, server_id: String) -> bool:
	if corp_rez_credits_available(server_id) < amount:
		return false
	var remaining := amount
	# Drain Mahkota recurring credits first
	for mod in _state_modifiers.get("corp_rez_recurring_credits", []):
		if remaining <= 0:
			break
		var d := mod as Dictionary
		if d.get("server_id", "") == server_id:
			var iid: String = d.get("card_instance_id", "")
			var card := get_installed_card_by_instance_id(iid)
			if card != null and card.is_rezzed:
				var avail: int = card.get_counter("recurring_credits")
				var spend: int = min(avail, remaining)
				if spend > 0:
					card.remove_counter("recurring_credits", spend)
					send_log("%s: spends %d recurring credit(s) on rez (%d remaining)." % [
						card.display_name(), spend, card.get_counter("recurring_credits")
					])
					remaining -= spend
	# Then drain corp's own credits
	if remaining > 0:
		corp_credits -= remaining
	return true


func set_credits(subject: String, amount: int) -> void:
	match subject:
		"corp":   corp_credits   = max(0, amount)
		"runner": runner_credits = max(0, amount)
		_: push_error("GameContext: unknown subject '%s'" % subject)

func runner_is_tagged() -> bool:
	return runner_tags > 0


# ── Stealth credits ───────────────────────────────────────────────────────────

# Sum of all stealth credits hosted on installed stealth hardware/programs,
# plus any transient stealth credits placed into run_modifiers for this run.
func runner_stealth_credits() -> int:
	var total := 0
	for card in runner_rig:
		var c: InstalledCard = card as InstalledCard
		if c != null and c.card_record != null and c.card_record.has_subtype("stealth"):
			total += c.get_counter("stealth_credits")
	total += run_modifiers.get("stealth_credits", 0)
	return total


# Spend stealth credits, draining transient run_modifiers pool first, then
# hosted credits from the rig in order.  Returns false if insufficient credits.
func runner_spend_stealth_credits(amount: int) -> bool:
	if runner_stealth_credits() < amount:
		return false
	var remaining := amount
	# Drain transient pool first (run_modifiers["stealth_credits"])
	var run_stealth: int = run_modifiers.get("stealth_credits", 0)
	if run_stealth > 0 and remaining > 0:
		var from_run: int = mini(run_stealth, remaining)
		run_modifiers["stealth_credits"] = run_stealth - from_run
		remaining -= from_run
	# Then drain stealth counters from installed rig cards
	var emptied_cards: Array = []
	for card in runner_rig.duplicate():
		if remaining <= 0:
			break
		var c: InstalledCard = card as InstalledCard
		if c == null or c.card_record == null:
			continue
		if not c.card_record.has_subtype("stealth"):
			continue
		var avail: int = c.get_counter("stealth_credits")
		if avail <= 0:
			continue
		var spend: int = mini(avail, remaining)
		c.remove_counter("stealth_credits", spend)
		send_log("%s: spends %d stealth credit(s) (%d remaining)." % [
			c.display_name(), spend, c.get_counter("stealth_credits")])
		remaining -= spend
		if c.get_counter("stealth_credits") <= 0:
			emptied_cards.append(c)
	# Uprising — Penumbral Toolkit: trash immediately if hosted credits hit 0.
	for c in emptied_cards:
		trash_card_if_counter_empty(c as InstalledCard, "stealth_credits")
	# VP65 Shackleton Grid: all stealth credits are "outside the credit pool"
	if run_active:
		runner_outside_credits_spent_pending += amount
	return true


# Trash an installed card immediately if a given counter on it has reached
# zero. Shared by the "self_trash_if_empty" effect (turn-start fallback) and
# by runner_spend_stealth_credits (immediate check, e.g. Penumbral Toolkit).
# Returns true if the card was trashed.
func trash_card_if_counter_empty(card: InstalledCard, counter_type: String) -> bool:
	if card == null or card.get_counter(counter_type) > 0:
		return false
	var server: Server = get_server(card.server_id)
	if server:
		server.remove_from_root(card)
		remove_empty_remote_servers()
	var was_runner_card: bool = runner_rig.has(card)
	runner_rig.erase(card)
	unregister_all_card_effects(card.runtime_instance_id)
	if was_runner_card and card.card_record != null:
		runner_discard.append(card.card_record)
	send_log("%s is trashed (empty)." % card.display_name())
	return true


# ── Counter helper ────────────────────────────────────────────────────────────

func get_counters_on_accessed_card(counter_type: String) -> int:
	var card := get_installed_card_by_instance_id(accessed_card_id)
	if card == null:
		# Fall back to slug search if accessed_card_id was a fallback slug
		card = get_installed_card_by_id(accessed_card_id)
	if card == null:
		return 0
	return card.get_counter(counter_type)


# ── AirbladeX (JSRF Ed.) interrupt helpers ───────────────────────────────────

# Returns true when the runner has at least one power counter on an installed
# AirbladeX, meaning either interrupt ability is available.
func runner_has_airbladex_counter() -> bool:
	for rig_card in runner_rig:
		var ic: InstalledCard = rig_card as InstalledCard
		if ic != null and ic.card_id == "airbladex_jsrf_ed" and ic.get_counter("power") > 0:
			return true
	return false


# Consume one power counter from AirbladeX.  Trashes the hardware when the
# last counter is spent, placing it in the runner's discard pile.
func spend_airbladex_counter() -> void:
	for rig_card in runner_rig:
		var ic: InstalledCard = rig_card as InstalledCard
		if ic != null and ic.card_id == "airbladex_jsrf_ed" and ic.get_counter("power") > 0:
			ic.remove_counter("power", 1)
			var remaining: int = ic.get_counter("power")
			send_log("AirbladeX: 1 power counter spent (%d remaining)." % remaining)
			if remaining == 0:
				runner_rig.erase(ic)
				if ic.card_record != null:
					runner_discard.append(ic.card_record)
				send_log("AirbladeX (JSRF Ed.): no power counters remaining — trashed.")
			return


# ── Shackleton Grid helper ────────────────────────────────────────────────────

# Called by async contexts (process_encounter_action, _offer_trash) after any
# spend that may have drawn from outside-pool credits.  If the pending counter is
# positive it fires the runner_spends_outside_credits event and then resets the
# counter so the same spend does not fire Shackleton twice.
func check_outside_credits_trigger(interpreter: Object) -> void:
	if runner_outside_credits_spent_pending <= 0 or not run_active:
		runner_outside_credits_spent_pending = 0
		return
	runner_outside_credits_spent_pending = 0
	await notify_event("runner_spends_outside_credits", {}, interpreter)


# ── Log ───────────────────────────────────────────────────────────────────────

func send_log(message: String) -> void:
	if simulation_mode:
		return
	event_log.append(message)
	print("[GameContext] " + message)


# ── Simulation clone ──────────────────────────────────────────────────────────

# Returns a fully independent copy of this context suitable for headless simulation.
# CardRecord objects are shared (they are immutable card data).
# decision_makers are left null — the caller injects sim AIs before running.
# _event_listeners and _state_modifiers are deep-copied so the clone's listener
# registry matches its cloned installed cards without re-running registration.
func seed_rng(seed_value: int) -> void:
	rng_seed = seed_value
	rng.seed = seed_value
	_sim_clone_count = 0


# Fisher-Yates shuffle with the game's rng. Use instead of Array.shuffle(), which
# uses Godot's unseeded global generator.
func shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func clone_for_sim() -> GameContext:
	var c := GameContext.new()
	_sim_clone_count += 1
	c.seed_rng(hash([rng_seed, _sim_clone_count]))

	# ── Economy / click state ──────────────────────────────────────────────────
	c.corp_credits   = corp_credits
	c.runner_credits = runner_credits
	c.runner_tags    = runner_tags
	c.corp_bad_pub   = corp_bad_pub
	c.corp_clicks    = corp_clicks
	c.runner_clicks  = runner_clicks

	# ── Hands (dict entries share immutable CardRecord refs) ──────────────────
	c.corp_hand   = corp_hand.duplicate(true)
	c.runner_hand = runner_hand.duplicate(true)

	# ── Decks / discards / RFG (CardRecord arrays — shared refs are fine) ─────
	c.corp_deck               = corp_deck.duplicate()
	c.runner_deck             = runner_deck.duplicate()
	c.corp_discard            = corp_discard.duplicate()
	c.runner_discard          = runner_discard.duplicate()
	c.corp_rfg                = corp_rfg.duplicate()
	c.runner_rfg              = runner_rfg.duplicate()
	c.corp_discard_facedown   = corp_discard_facedown.duplicate()
	c.corp_removed_from_game  = corp_removed_from_game.duplicate()

	# ── Score areas ────────────────────────────────────────────────────────────
	c.corp_score_area    = corp_score_area.duplicate()
	c.runner_score_area  = runner_score_area.duplicate()
	c.corp_score_area_cards = []
	for ic in corp_score_area_cards:
		c.corp_score_area_cards.append((ic as InstalledCard).clone())
	c.runner_score_area_cards = []
	for ic in runner_score_area_cards:
		c.runner_score_area_cards.append((ic as InstalledCard).clone())
	c.active_lockdown_cards = []
	for ic in active_lockdown_cards:
		c.active_lockdown_cards.append((ic as InstalledCard).clone())

	# ── Servers ────────────────────────────────────────────────────────────────
	c.servers = {}
	for key in servers:
		c.servers[key] = (servers[key] as Server).clone()

	# ── Runner rig ─────────────────────────────────────────────────────────────
	c.runner_rig = []
	for ic in runner_rig:
		c.runner_rig.append((ic as InstalledCard).clone())

	# ── Per-turn install tracking ──────────────────────────────────────────────
	c.corp_installed_this_turn                          = corp_installed_this_turn.duplicate()
	c.corp_first_remote_install_triggered_this_turn     = corp_first_remote_install_triggered_this_turn
	c.a_teia_free_installed_instance_ids                = a_teia_free_installed_instance_ids.duplicate()
	c.runner_installed_this_turn                        = runner_installed_this_turn.duplicate()

	# ── Deferred click modifiers ───────────────────────────────────────────────
	c.pending_click_penalties = pending_click_penalties.duplicate()
	c.pending_click_bonuses   = pending_click_bonuses.duplicate()

	# ── Run state ──────────────────────────────────────────────────────────────
	c.run_active                                  = run_active
	c.run_ended                                   = run_ended
	c.run_successful                              = run_successful
	c.run_target_server                           = run_target_server
	c.accessed_card_id                            = accessed_card_id
	c.run_event_trash_credits                     = run_event_trash_credits
	c.runner_made_successful_run_this_turn        = runner_made_successful_run_this_turn
	c.runner_made_successful_run_last_turn        = runner_made_successful_run_last_turn
	c.runner_stole_or_trashed_last_runner_turn    = runner_stole_or_trashed_last_runner_turn
	c.runner_stole_agenda_this_run                = runner_stole_agenda_this_run
	c.corp_used_reality_plus_this_turn            = corp_used_reality_plus_this_turn
	c.runner_centrals_run_this_turn               = runner_centrals_run_this_turn.duplicate()
	c.runner_click_draws_this_turn                = runner_click_draws_this_turn
	c.runner_hq_breached_this_turn                = runner_hq_breached_this_turn
	c.runner_trashed_during_breach_this_turn      = runner_trashed_during_breach_this_turn
	c.runner_trashed_own_installed_this_turn      = runner_trashed_own_installed_this_turn
	c.runner_trashed_own_program_this_turn        = runner_trashed_own_program_this_turn
	c.runner_program_install_discounted_this_turn = runner_program_install_discounted_this_turn
	c.runner_az_install_discounted_this_turn      = runner_az_install_discounted_this_turn
	c.runner_paules_cafe_discount_used_this_turn  = runner_paules_cafe_discount_used_this_turn
	c.runner_accessed_card_this_turn              = runner_accessed_card_this_turn
	c.runner_carnivore_used_this_turn             = runner_carnivore_used_this_turn
	c.runner_stole_agenda_this_turn               = runner_stole_agenda_this_turn
	c.runner_assassination_agendas                = runner_assassination_agendas
	c.runner_successful_run_on_rd_this_turn       = runner_successful_run_on_rd_this_turn
	c.runner_successful_run_on_archives_this_turn = runner_successful_run_on_archives_this_turn
	c.run_level_strength_boosts                   = run_level_strength_boosts.duplicate()
	c.turn_level_strength_boosts                  = turn_level_strength_boosts.duplicate()
	c.run_had_subroutine_resolve                  = run_had_subroutine_resolve
	c.runner_cannot_steal_or_trash_this_run       = runner_cannot_steal_or_trash_this_run
	c.runner_cannot_access_except_self_card_id    = runner_cannot_access_except_self_card_id
	c.global_ice_strength_bonus_this_run          = global_ice_strength_bonus_this_run
	c.beta_build_installed_card_id                = beta_build_installed_card_id
	c.runner_steal_trash_blocked_card_ids         = runner_steal_trash_blocked_card_ids.duplicate()
	c.runner_access_blocked_card_iids             = runner_access_blocked_card_iids.duplicate()
	c.run_accessed_archives_card_ids              = run_accessed_archives_card_ids.duplicate()
	c.run_modifiers                               = run_modifiers.duplicate()
	c.run_s_dobrado_encounter_count               = run_s_dobrado_encounter_count
	c.arissana_installed_this_run_iid             = arissana_installed_this_run_iid
	c.runner_hq_successful_run_this_turn          = runner_hq_successful_run_this_turn
	c.runner_successful_run_servers_this_turn     = runner_successful_run_servers_this_turn.duplicate()
	c.runner_successful_run_servers_last_turn     = runner_successful_run_servers_last_turn.duplicate()
	c.runner_hq_successful_run_last_turn          = runner_hq_successful_run_last_turn
	c.corp_cannot_score_agendas_this_turn         = corp_cannot_score_agendas_this_turn

	# ── Per-turn Corp flags ────────────────────────────────────────────────────
	c.ice_rezzed_this_turn                        = ice_rezzed_this_turn
	c.doubles_played_this_turn                    = doubles_played_this_turn
	c.corp_scored_agenda_not_installed_this_turn  = corp_scored_agenda_not_installed_this_turn
	c.corp_played_operation_this_turn             = corp_played_operation_this_turn
	c.corp_mandates_played_this_turn              = corp_mandates_played_this_turn
	c.corp_finished_an_action_this_turn           = corp_finished_an_action_this_turn
	c.corp_gained_advance_credits_this_turn       = corp_gained_advance_credits_this_turn
	c.corp_last_scored_agenda_points              = corp_last_scored_agenda_points
	c.corp_agendas_scored_this_turn               = corp_agendas_scored_this_turn
	c.corp_discarded_to_hand_limit_last_turn      = corp_discarded_to_hand_limit_last_turn

	# ── Identity state ─────────────────────────────────────────────────────────
	c.corp_identity          = corp_identity
	c.runner_identity        = runner_identity
	c.corp_identity_counters  = corp_identity_counters.duplicate()
	c.runner_identity_counters = runner_identity_counters.duplicate()
	c.runner_identity_face_title = runner_identity_face_title
	c.corp_identity_face_title   = corp_identity_face_title

	# ── Game state ─────────────────────────────────────────────────────────────
	c.turn_number              = turn_number
	c.corp_hand_size_bonus     = corp_hand_size_bonus
	c.runner_hand_size_bonus   = runner_hand_size_bonus
	c.runner_core_damage_taken = runner_core_damage_taken
	c.active_player            = active_player
	c.game_over                = game_over
	c.winner                   = winner
	c.win_reason               = win_reason
	c.agenda_points_to_win     = agenda_points_to_win
	c.once_per_turn_triggered  = once_per_turn_triggered.duplicate()

	# Parhelion fields
	c.corp_advanced_this_turn           = corp_advanced_this_turn.duplicate()
	c.runner_mark_server                = runner_mark_server
	c.runner_breached_mark_this_turn    = runner_breached_mark_this_turn
	c.runner_nightmare_archive_count    = runner_nightmare_archive_count
	c.runner_stole_agenda_last_runner_turn = runner_stole_agenda_last_runner_turn
	c.klevetnik_disabled_iids              = klevetnik_disabled_iids.duplicate()
	c.bankhar_chosen_server               = bankhar_chosen_server
	c.bankhar_first_encounter_done        = bankhar_first_encounter_done
	# Midnight Sun
	c.corp_skip_discard_step_this_turn          = corp_skip_discard_step_this_turn
	c.corp_is_installing                        = corp_is_installing
	c.runner_bioroid_paid_abilities_suppressed  = runner_bioroid_paid_abilities_suppressed
	c.run_ice_passed_count                      = run_ice_passed_count
	c.mitosis_restricted_instance_ids           = mitosis_restricted_instance_ids.duplicate()
	c.trieste_locked_ice_instance_id            = trieste_locked_ice_instance_id
	c.corp_action_phase_force_end               = corp_action_phase_force_end
	c.corp_cards_added_to_archives_this_turn    = corp_cards_added_to_archives_this_turn

	# Transient execution fields — always reset for sim
	c.current_event_data               = {}
	c.current_ability_source_card_type = ""
	c.current_ability_source_card_id   = ""
	c.current_operation_play_source    = ""

	# ── Listener registry — deep-copy so sim mutations don't bleed back ────────
	# ability_def dicts are pure JSON data; sharing refs is safe (never mutated).
	c._event_listeners = {}
	for event_type in _event_listeners:
		var cloned_list: Array[Dictionary] = []
		for entry in (_event_listeners[event_type] as Array):
			cloned_list.append((entry as Dictionary).duplicate())
		c._event_listeners[event_type] = cloned_list

	c._state_modifiers = {}
	for mod_type in _state_modifiers:
		var cloned_mods: Array[Dictionary] = []
		for mod in (_state_modifiers[mod_type] as Array):
			cloned_mods.append((mod as Dictionary).duplicate())
		c._state_modifiers[mod_type] = cloned_mods

	c.simulation_mode = true
	c.amelia_hq_rd_access_count          = amelia_hq_rd_access_count
	c.ice_rezzed_this_turn_instance_ids  = ice_rezzed_this_turn_instance_ids.duplicate()
	c.lightning_lab_rezzed_ice_iids      = lightning_lab_rezzed_ice_iids.duplicate()
	c.corp_hq_used_card_iid              = corp_hq_used_card_iid
	return c

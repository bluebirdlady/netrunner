extends Node

# ── AICoverageAuditor ─────────────────────────────────────────────────────────
# Audits every card in a set CSV file and writes a coverage CSV with two separate
# judgements: whether the engine implements the card's rules, and how the AI models it.
#
# Usage:
#   godot --headless res://Scenes/CoverageAuditor.tscn -- <input.csv> <output.csv>
#   godot --headless res://Scenes/CoverageAuditor.tscn -- --all
#       (rewrites res://coverage_<set>.csv for every res://Sets/<set>.csv)
#
# RulesTest 67 fails when a committed coverage CSV differs from what this tool writes,
# so after changing abilities.json, the AI tables below or RULES_LIMITS, rerun --all.
#
# Rules column
# ─────────────────────────────────────────────────────────────────────────────
#   Handled  — the card has an abilities.json entry (every effect, condition and key
#              in it has a handler: RulesTest 42), or engine code handles it by id,
#              and no limit is recorded. Not a card-by-card check against the text.
#   Partial  — a known gap between the card text and the engine; see RULES_LIMITS.
#   Missing  — card text but no abilities.json entry and no engine code for it.
#
# Paths can be:
#   res://Sets/system_gateway.csv   (Godot resource path)
#   Sets/system_gateway.csv         (relative — resolved to res://)
#   C:/path/to/file.csv             (absolute)
#
# Defaults when no args given:
#   input  : res://Sets/system_gateway.csv
#   output : res://coverage_output.csv
#
# Coverage categories
# ─────────────────────────────────────────────────────────────────────────────
# Runner events:
#   Auto (full)     — AbilityRegistry.get_ai_projection() complete=true
#   Auto+Hint       — partial auto-projection supplemented by AiCardHints entry
#   Auto (partial)  — partial auto-projection, no hint
#   Hint            — modeled exclusively via AiCardHints
#   Legacy          — old hardcoded dict only; not yet in projection pipeline
#   Ignored         — no projection, no hint; never offered as a candidate
#
# Corp operations:
#   Explicit        — hardcoded case in project_corp_action match block
#   Explicit+Auto   — hardcoded AND also auto-derivable (redundant, no harm)
#   Auto (full)     — get_corp_ai_projection() complete=true
#   Auto (partial)  — partial auto-projection
#   Archives Op     — handled by play_from_archives branch
#   Stubbed         — none of the above; falls back to +2cr heuristic
#
# Other types:
#   Installable         — install/advance/score handled; no play-effect modeled
#   Installable+Click   — asset with click ability tracked in Corp snap
#   Identity            — identity abilities partially modeled in evaluator
# ─────────────────────────────────────────────────────────────────────────────

const AiCardHints = preload("res://Scripts/AI/AiCardHints.gd")

# Known gaps between a card's text and what the engine does, as card id -> note.
# Each comes from the plan (Planning/plan_audit_fixes.md); remove an entry once fixed.
const RULES_LIMITS: Dictionary = {
	"ansel_1_0": "Installs into the run's server or a new remote, not anywhere the Corp chooses (plan step 3.7a)",
	"anoetic_void": "Fires at the breach, once per turn, instead of whenever the Runner approaches the server (plan step 3.7a)",
	"docklands_pass": "Adds the access on every successful HQ run, not only the first breach each turn (plan step 3.7a)",
	"telework_contract": "No once-per-turn limit on its click ability (plan step 3.7a)",
	"jailbreak": "Doesn't draw 1 card when the run is successful (plan step 3.7a)",
	"spin_doctor": "Its ability costs a click and trashes it; on the card it is free and removes it from the game (plan step 3.7a)",
	"longevity_serum": "Never trashes cards from HQ (the card allows any number, including none) (plan step 3.7a)",
	"pantograph": "The grip install skips the normal install path (memory limits, install triggers) (plan step 3.7a)",
	"hansei_review": "Data is for another printing: needs a successful run and gains 3, instead of gaining 10 and trashing 1 from HQ (plan step 3.7b)",
	"jinteki_restoring_humanity": "Data is for another card: draws at turn start, instead of gaining 1 when the discard phase ends with a facedown card in Archives (plan step 3.7b)",
	"luminal_transubstantiation": "Data is for another card: gains 2 and draws 2, instead of gaining 3 clicks and blocking further scores (plan step 3.7b)",
	"manegarm_skunkworks": "Costs 4 credits to pass instead of 5 (plan step 3.7b)",
	"ping": "Gives a tag whenever rezzed, not only when rezzed during a run on its server (plan step 3.7b)",
	"tao_salonga_telepresence_magician": "Ice swap only offers ice in the same server; the card allows any 2 pieces (plan step 3.2)",
	"zahya_sadeghi_versatile_smuggler": "Fires when the breach ends rather than when the run ends (plan step 3.2)",
	"remastered_edition": "Hosted-counter ability is modelled as a click action; on the card it costs no click (plan step 3.3c)",
	"project_yagi_uda": "Hosted-counter ability costs a click here and needs a run in progress; the run's paid-ability window may not offer it (plan steps 3.3d, 6.3)",
	"transport_monopoly": "Ability needs a run in progress; the run's paid-ability window may not offer it (plan steps 3.3d, 6.3)",
	"cohort_guidance_program": "\"Trash 1 card from HQ: gain 2 and draw 1\" still pays with an empty HQ (plan step 3.3c)",
	"drafter": "Installs into a new remote or the attacked server only (plan step 3.3c)",
	"keiko": "The \"spend credits from a companion\" half isn't implemented: no event for spending hosted credits (plan step 3.3d)",
	"trickster_taka": "Its credits can pay for programs and hardware at any time, not only programs during runs (plan step 3.3d)",
	"curupira": "Gains a counter when any ice is fully broken during the encounter, not only by Curupira (plan step 3.3d)",
}

# ── Static coverage tables ────────────────────────────────────────────────────

# Corp operations with explicit projection in project_corp_action's match block.
const EXPLICIT_CORP_OPS: Array = [
	"hedge_fund", "government_subsidy", "predictive_planogram",
	"hansei_review", "spin_doctor",
	"neurospike", "ip_enforcement", "retribution", "bigger_picture",
	"boom", "scorched_earth", "punitive_counterstrike",
	"end_of_the_line", "distributed_tracing", "shipment_from_vladisibirsk",
	"hypoxia", "nonequivalent_exchange", "simulation_reset",
	"big_deal",
	"touch_ups",
	"flood_the_market",
	"sprint",
	"vulture_fund",
	"corporate_hospitality",
	"mitosis",
	"business_as_usual",
	"nanomanagement",
	"your_digital_life",
	"fully_operational",
	"oppo_research",
	"backroom_machinations",
	"complete_image",
	"measured_response",
	"bring_them_home",
	"public_trail",
	"scapenet",
	"trust_operation",
	"scapegoat",
	"realloc",
	"caveat_emptor",
	"active_policing",
	"game_over",
	"napd_cordon",
	"sync_rerouting",
	"next_activation_command",
	"argus_crackdown",
	"hyoubu_precog_manifold",
	"cultivate",
	"digital_rights_management",
	"retirement_plan",
	"reanimation_protocol",
	"secure_and_protect",
	"pivot",
	"myoshu",
	"kakurenbo",
	"focus_group",
	"mutually_assured_destruction",
	"unleash",
]

# Corp operations handled by the play_from_archives branch.
const CORP_ARCHIVES_OPS: Array = ["petty_cash"]

# Runner events still in the old hardcoded dicts in RunnerCandidateGenerator
# (legacy path; only reached when no projection and no hint exists).
const LEGACY_ECONOMY: Array = [
	"sure_gamble", "hedge_fund", "lucky_find", "bravado", "creative_commission",
]
const LEGACY_DRAW: Array = ["diesel", "quality_time"]
const LEGACY_RUN: Array  = [
	"legwork", "wanton_destruction", "the_makers_eye", "dirty_laundry",
]


# ── Entry point ───────────────────────────────────────────────────────────────

func _ready() -> void:
	var args: Array = OS.get_cmdline_user_args()
	var ab_reg := AbilityRegistry.new()
	ab_reg.load_from_file("res://Data/abilities.json")

	var jobs: Array = []   # [input_path, output_path]
	if args.size() >= 1 and args[0] == "--all":
		for set_path in set_csv_paths():
			jobs.append([set_path, coverage_path_for(set_path)])
	else:
		var raw_in:  String = args[0] if args.size() >= 1 else "Sets/system_gateway.csv"
		var raw_out: String = args[1] if args.size() >= 2 else "coverage_output.csv"
		jobs.append([_resolve_path(raw_in), _resolve_path(raw_out)])

	for job in jobs:
		print("AICoverageAuditor: %s -> %s" % [job[0], job[1]])
		var rows: Array = audit_set(job[0], ab_reg)
		if rows.size() <= 1:
			push_error("AICoverageAuditor: no cards loaded from %s" % job[0])
			get_tree().quit(1)
			return
		_write_csv(job[1], rows)
		for col in [4, 6]:
			var totals: Dictionary = {}
			for row in rows.slice(1):
				totals[row[col]] = (totals.get(row[col], 0) as int) + 1
			var parts: Array = []
			var keys: Array = totals.keys()
			keys.sort()
			for k in keys:
				parts.append("%s %d" % [k, totals[k]])
			print("  %-12s %s" % [rows[0][col] + ":", ", ".join(PackedStringArray(parts))])

	get_tree().quit()


# Every set CSV under res://Sets, sorted.
static func set_csv_paths() -> Array:
	var out: Array = []
	var dir := DirAccess.open("res://Sets")
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".csv"):
			out.append("res://Sets/" + f)
	out.sort()
	return out


static func coverage_path_for(set_path: String) -> String:
	return "res://coverage_%s.csv" % set_path.get_file().get_basename()


# The coverage rows (header first) for one set CSV.
func audit_set(input_path: String, ab_reg: AbilityRegistry) -> Array:
	var rows: Array = []
	rows.append(["Name", "ID", "Type", "Side", "Rules", "Rules notes", "AI coverage", "AI notes"])
	var engine_src: String = _engine_source()
	for entry in _read_set_csv(input_path):
		var card_id:   String = entry["id"]
		var card_name: String = entry["name"]
		var card: CardRecord = CardRegistry.get_card(card_id)
		if card == null:
			rows.append([card_name, card_id, "?", "?", "Unknown", "Not found in CardRegistry",
				"Unknown", "Not found in CardRegistry"])
			continue
		var rules: Dictionary = _check_rules(card_id, ab_reg, engine_src)
		var result: Dictionary = _check_coverage(card, ab_reg)
		rows.append([
			card.title,
			card.id,
			card.card_type,
			card.side,
			rules["status"],
			rules["notes"],
			result["status"],
			result["notes"],
		])
	return rows


# ── Rules implementation ──────────────────────────────────────────────────────

var _engine_src_cache: String = ""

# The rules engine's own scripts (not the AI, UI, tools or tests), where a card can be
# handled by id instead of through abilities.json.
func _engine_source() -> String:
	if _engine_src_cache != "":
		return _engine_src_cache
	var parts: PackedStringArray = []
	for dir_path in ["res://Scripts/Engine", "res://Scripts/Data", "res://Data"]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for f in dir.get_files():
			if f.ends_with(".gd"):
				parts.append(FileAccess.get_file_as_string(dir_path.path_join(f)))
	_engine_src_cache = "\n".join(parts)
	return _engine_src_cache


func _check_rules(card_id: String, ab_reg: AbilityRegistry, engine_src: String) -> Dictionary:
	if RULES_LIMITS.has(card_id):
		return {"status": "Partial", "notes": RULES_LIMITS[card_id]}
	if ab_reg._abilities.has(card_id):
		if (ab_reg._abilities[card_id] as Dictionary).is_empty():
			return {"status": "Handled", "notes": "No abilities"}
		return {"status": "Handled", "notes": "abilities.json"}
	if engine_src.contains('"%s"' % card_id):
		return {"status": "Handled", "notes": "Engine code, by card id"}
	return {"status": "Missing", "notes": "No abilities.json entry and no engine code"}


# ── Coverage dispatch ─────────────────────────────────────────────────────────

func _check_coverage(card: CardRecord, ab_reg: AbilityRegistry) -> Dictionary:
	match card.card_type:
		"event":
			return _check_runner_event(card.id, ab_reg)
		"operation":
			return _check_corp_operation(card.id, ab_reg)
		"program":
			return {"status": "Installable", "notes": "Runner install AI handles selection and MU tracking"}
		"hardware":
			return {"status": "Installable", "notes": "Runner install AI handles selection"}
		"resource":
			return {"status": "Installable", "notes": "Runner install AI handles selection"}
		"ice":
			return {"status": "Installable", "notes": "SCG installs; CorpRunAI handles encounters; subtype tracked in snap"}
		"asset":
			if _has_click_ability(card.id, ab_reg):
				return {"status": "Installable+Click", "notes": "SCG installs; click ability detected and offered in snap"}
			return {"status": "Installable", "notes": "SCG installs; no modeled click ability"}
		"upgrade":
			return {"status": "Installable", "notes": "SCG installs; defensive value approximated in evaluate()"}
		"agenda":
			return {"status": "Installable", "notes": "SCG installs, advances, scores; on-score effects not projected"}
		"identity":
			return {"status": "Identity", "notes": "Identity abilities partially modeled in evaluator match block"}
		_:
			return {"status": "Unknown", "notes": "Unrecognised card_type: " + card.card_type}


func _check_runner_event(card_id: String, ab_reg: AbilityRegistry) -> Dictionary:
	var proj: Variant  = ab_reg.get_ai_projection(card_id)
	var has_hint: bool = AiCardHints.has_hint(card_id)
	var in_legacy: bool = (card_id in LEGACY_ECONOMY) \
		or (card_id in LEGACY_DRAW) \
		or (card_id in LEGACY_RUN)

	if proj != null:
		var p: Dictionary  = proj as Dictionary
		var complete: bool = p.get("complete", false) as bool
		if complete:
			if has_hint:
				return {
					"status": "Auto (full)+Hint",
					"notes":  "Complete auto-projection; hint adds conditions/value_bonus",
				}
			return {
				"status": "Auto (full)",
				"notes":  "Complete projection auto-derived from abilities.json",
			}
		else:
			if has_hint:
				return {
					"status": "Auto+Hint",
					"notes":  "Partial auto-projection (complex effects) supplemented by AiCardHints",
				}
			return {
				"status": "Auto (partial)",
				"notes":  "Partial auto-projection; unmodelable effects not captured",
			}

	if has_hint:
		return {
			"status": "Hint",
			"notes":  "Fully modeled via AiCardHints snap_delta + conditions",
		}

	if in_legacy:
		var which: String = "ECONOMY_NET" if card_id in LEGACY_ECONOMY \
			else ("DRAW_NET" if card_id in LEGACY_DRAW else "RUN_EVENT_SERVER")
		return {
			"status": "Legacy",
			"notes":  "Old hardcoded %s dict; no projection or hint entry" % which,
		}

	return {
		"status": "Ignored",
		"notes":  "No projection, no hint — not offered as a candidate by _add_events()",
	}


func _check_corp_operation(card_id: String, ab_reg: AbilityRegistry) -> Dictionary:
	if card_id in CORP_ARCHIVES_OPS:
		return {
			"status": "Archives Op",
			"notes":  "Handled by play_from_archives branch (e.g. Petty Cash)",
		}

	var in_explicit: bool = card_id in EXPLICIT_CORP_OPS
	var proj: Variant     = ab_reg.get_corp_ai_projection(card_id)
	var proj_complete: bool = false
	var proj_partial:  bool = false
	if proj != null:
		var p: Dictionary = proj as Dictionary
		if p.get("complete", false) as bool:
			proj_complete = true
		else:
			proj_partial  = true

	if in_explicit:
		if proj_complete or proj_partial:
			return {
				"status": "Explicit+Auto",
				"notes":  "Hardcoded projection in match block; also auto-derivable (redundant, no conflict)",
			}
		return {
			"status": "Explicit",
			"notes":  "Specific projection in project_corp_action match block",
		}

	if proj_complete:
		return {
			"status": "Auto (full)",
			"notes":  "Complete projection auto-derived from abilities.json via get_corp_ai_projection()",
		}

	if proj_partial:
		return {
			"status": "Auto (partial)",
			"notes":  "Partial auto-projection; complex effects not captured",
		}

	return {
		"status": "Stubbed",
		"notes":  "No explicit case and no auto-projection; falls back to generic +2cr heuristic",
	}


# ── Helpers ───────────────────────────────────────────────────────────────────

func _has_click_ability(card_id: String, ab_reg: AbilityRegistry) -> bool:
	var abilities: Dictionary = ab_reg._abilities
	if not abilities.has(card_id):
		return false
	return (abilities[card_id] as Dictionary).has("click_action")


func _resolve_path(raw: String) -> String:
	if raw.begins_with("res://") or raw.begins_with("user://"):
		return raw
	if raw.is_absolute_path():
		return raw
	return "res://" + raw


func _read_set_csv(path: String) -> Array:
	if not FileAccess.file_exists(path):
		push_error("AICoverageAuditor: file not found: %s" % path)
		return []

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("AICoverageAuditor: cannot open: %s (error %d)" % [path, FileAccess.get_open_error()])
		return []

	var result: Array = []
	var header := true
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		# get_csv_line returns [""] on an empty line at EOF
		if row.size() < 3 or (row.size() == 1 and row[0] == ""):
			continue
		if header:
			header = false
			continue   # skip header row
		# CSV columns: index, text_code, name, text
		result.append({"id": row[1], "name": row[2]})
	f.close()
	return result


func _write_csv(path: String, rows: Array) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("AICoverageAuditor: cannot write: %s (error %d)" % [path, FileAccess.get_open_error()])
		return
	for row in rows:
		var cells: Array[String] = []
		for cell in row:
			var s: String = str(cell).replace('"', '""')
			cells.append('"%s"' % s)
		f.store_line(",".join(cells))
	f.close()

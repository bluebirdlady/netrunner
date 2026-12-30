class_name AbilityRegistry
extends RefCounted

# ── AbilityRegistry ───────────────────────────────────────────────────────────
# Loads hand-authored ability definitions from abilities.json and provides
# lookup by card id. Entirely separate from CardRegistry — one holds API data,
# the other holds behaviour definitions.
#
# Usage (via autoload or direct instantiation):
#   var defs = AbilityRegistry.new()
#   defs.load_from_file("res://Data/abilities.json")
#   var def = defs.get_on_play("hedge_fund")
#   var subs = defs.get_subroutines("palisade")

var _abilities: Dictionary = {}
var is_loaded: bool = false


# ── Loading ───────────────────────────────────────────────────────────────────

func load_from_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("AbilityRegistry: file not found: %s" % path)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("AbilityRegistry: could not open %s" % path)
		return false

	var parsed: Dictionary = JSON.parse_string(file.get_as_text()) as Dictionary
	file.close()

	if parsed == null:
		push_error("AbilityRegistry: failed to parse %s" % path)
		return false

	_abilities = parsed
	is_loaded  = true
	print("AbilityRegistry: loaded definitions for %d cards" % _abilities.size())
	if CardRegistry.is_loaded:
		var orphans: Array = ids_without_cards()
		if not orphans.is_empty():
			push_warning("AbilityRegistry: %d definition(s) match no card id and will never load: %s" % [
				orphans.size(), ", ".join(orphans)])
	if OS.is_debug_build():
		var gaps: Dictionary = unhandled_types()
		if not gaps.is_empty():
			push_warning("AbilityRegistry: %d effect/condition/modifier types or ability keys have no handler (see RulesTest's known-gap list)" % gaps.size())
	return true


# Keys in abilities.json that match no card in the card pool (plan step 3.2).
# Every lookup is by card id, so such a definition never loads. Flip faces (the
# "flip_to" targets of flip_identity effects) are ids the engine assigns itself
# and don't count. card_exists: Callable(id) -> bool; defaults to CardRegistry.
func ids_without_cards(card_exists: Callable = Callable()) -> Array:
	if not card_exists.is_valid():
		card_exists = func(id: String) -> bool: return CardRegistry.has_card(id)
	var flip_faces: Dictionary = {}
	_collect_flip_targets(_abilities, flip_faces)
	var orphans: Array = []
	for key in _abilities.keys():
		var id: String = key as String
		if id.begins_with("_") or flip_faces.has(id):
			continue
		if not card_exists.call(id):
			orphans.append(id)
	orphans.sort()
	return orphans


func _collect_flip_targets(node: Variant, out: Dictionary) -> void:
	if node is Dictionary:
		var d := node as Dictionary
		if d.has("flip_to"):
			out[str(d["flip_to"])] = true
		for v in d.values():
			_collect_flip_targets(v, out)
	elif node is Array:
		for v in node as Array:
			_collect_flip_targets(v, out)


# ── Unhandled types (plan step 3.3) ───────────────────────────────────────────
# Typed objects are effects when they sit under one of these keys, conditions
# under the next ones; passive_modifiers types are read by GameContext and others.
const _EFFECT_PARENTS := ["effects", "on_success", "on_flip", "on_mismatch", "on_match", "effect"]
const _CONDITION_PARENTS := ["condition", "conditions", "bonus_condition"]

# Top-level keys that are card data rather than abilities, so no script needs to
# read them: the engine gets the same facts from the card's text or subtypes.
const DATA_ONLY_KEYS := {
	"advanceable": "InstalledCard.can_be_advanced() reads the card text",
	"region": "region subtype on the card",
	"is_console": "console subtype on the card",
	"singleton_deck": "deck-building rule, not a game ability",
	"cross_faction_agendas_allowed": "deck-building rule, not a game ability",
}

# Every effect type, condition type, passive-modifier type and top-level key in
# the loaded definitions that no script handles, as "kind:name" -> [card ids].
# Kinds: effect (no arm in AbilityInterpreter._execute_effect), condition (no arm
# in _evaluate_condition), modifier and key (never named in any script). Reads the
# scripts' source text, so it returns {} where the .gd files are not present.
func unhandled_types() -> Dictionary:
	var interp_src := _read_text("res://Scripts/Engine/AbilityInterpreter.gd")
	if interp_src == "":
		return {}
	var effect_arms: Dictionary = _match_arms(interp_src, "func _execute_effect(")
	var cond_arms: Dictionary = _match_arms(interp_src, "func _evaluate_condition(")
	var literals: Dictionary = {}
	for dir in ["res://Scripts", "res://Data"]:
		_collect_script_literals(dir, literals)
	var found: Dictionary = {}
	for key in _abilities.keys():
		var card_id: String = key as String
		var def: Variant = _abilities[key]
		if card_id.begins_with("_") or not def is Dictionary:
			continue
		for top in (def as Dictionary).keys():
			var top_key: String = top as String
			if not top_key.begins_with("_") and not literals.has(top_key) and not DATA_ONLY_KEYS.has(top_key):
				_add_unhandled(found, "key:" + top_key, card_id)
		_walk_types(def, "", card_id, found, effect_arms, cond_arms, literals)
	return found


func _walk_types(node: Variant, parent: String, card_id: String, found: Dictionary,
		effect_arms: Dictionary, cond_arms: Dictionary, literals: Dictionary) -> void:
	if node is Dictionary:
		var d := node as Dictionary
		var t: Variant = d.get("type")
		if t is String:
			if parent in _EFFECT_PARENTS and not effect_arms.has(t):
				_add_unhandled(found, "effect:" + t, card_id)
			elif parent in _CONDITION_PARENTS and not cond_arms.has(t):
				_add_unhandled(found, "condition:" + t, card_id)
			elif parent == "passive_modifiers" and not literals.has(t):
				_add_unhandled(found, "modifier:" + t, card_id)
		for k in d.keys():
			_walk_types(d[k], str(k), card_id, found, effect_arms, cond_arms, literals)
	elif node is Array:
		for v in node as Array:
			_walk_types(v, parent, card_id, found, effect_arms, cond_arms, literals)


func _add_unhandled(found: Dictionary, what: String, card_id: String) -> void:
	if not found.has(what):
		found[what] = []
	if not (found[what] as Array).has(card_id):
		(found[what] as Array).append(card_id)


# The quoted names on the match arms of the function whose header starts with
# func_header (arms are indented two tabs, as in the interpreter's dispatchers).
func _match_arms(src: String, func_header: String) -> Dictionary:
	var arms: Dictionary = {}
	var start := src.find(func_header)
	if start < 0:
		return arms
	var end := src.find("\nfunc ", start + 1)
	if end < 0:
		end = src.length()
	var arm_re := RegEx.new()
	arm_re.compile("(?m)^\\t\\t(\"[^\"\\n]+\"(?:\\s*,\\s*\"[^\"\\n]+\")*)\\s*:")
	var name_re := RegEx.new()
	name_re.compile("\"([^\"]+)\"")
	for m in arm_re.search_all(src.substr(start, end - start)):
		for n in name_re.search_all(m.get_string(1)):
			arms[n.get_string(1)] = true
	return arms


func _collect_script_literals(dir_path: String, out: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	var lit_re := RegEx.new()
	lit_re.compile("\"([A-Za-z0-9_]+)\"")
	for sub in dir.get_directories():
		if sub != "Tests":
			_collect_script_literals(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.ends_with(".gd"):
			for m in lit_re.search_all(_read_text(dir_path.path_join(f))):
				out[m.get_string(1)] = true


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


# ── Lookups ───────────────────────────────────────────────────────────────────

# Returns the on_play definition dict, or null if not defined.
func get_on_play(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_play")

# Returns the on_access definition dict, or null if not defined.
func get_on_access(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_access")

# Returns the on_rez definition dict, or null if not defined.
func get_on_rez(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_rez")

# Returns the on_rez_during_run definition dict, or null if not defined.
# Used for ice abilities that fire when rezzed during an active run (e.g. Hákarl, Stavka, Wave).
func get_on_rez_during_run(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_rez_during_run")

# Returns the on_score definition dict, or null if not defined.
func get_on_score(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_score")

# Returns the on_steal definition dict, or null if not defined.
func get_on_steal(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_steal")

# Returns the on_forfeit definition dict, or null if not defined.
func get_on_forfeit(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_forfeit")

# Returns array of subroutine dicts, or [] if none defined.
func get_subroutines(card_id: String) -> Array:
	if not _abilities.has(card_id):
		return []
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	return card_def.get("subroutines", []) as Array


# Returns subroutines filtered by the installed card's current state.
# Used for cards like Pharos where subroutines are conditionally present.
func get_subroutines_for_card(card_id: String, installed: InstalledCard) -> Array:
	var all_subs: Array = get_subroutines(card_id)
	if all_subs.is_empty() or installed == null:
		return all_subs

	var result: Array = []
	for sub in all_subs:
		var s: Dictionary = sub as Dictionary
		# Check "require_advancement" condition — sub only exists if card has N+ counters
		var required: int = s.get("require_advancement", 0)
		if required > 0:
			var actual: int = installed.get_counter("advancement")
			if actual < required:
				continue   # sub doesn't exist yet
		# Check "require_server" condition — sub only exists while protecting that server
		# (e.g. Winchester's bonus Trace[3] sub while protecting HQ).
		var required_server: String = s.get("require_server", "")
		if required_server != "" and installed.server_id != required_server:
			continue
		result.append(s)
	return result

# Returns true if any ability is defined for this card.
func has_definition(card_id: String) -> bool:
	return _abilities.has(card_id)

# Returns the break definition for an icebreaker, or null if none.
func get_break(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has("break"):
		return null
	return card_def["break"]

# Returns the appropriate break definition for the given ice, accounting for
# dual-type breakers (e.g. Lobisomem) that have separate blocks per ice type.
# ice_subtypes should be CardRecord.subtypes(ice_card.card_id).
func get_break_for_ice(card_id: String, ice_subtypes: Array) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	# Prefer a type-specific break block when the ice matches.
	if card_def.has("break_barrier") and "barrier" in ice_subtypes:
		return card_def["break_barrier"]
	if not card_def.has("break"):
		return null
	return card_def["break"]

# Returns the alternative break interface for an icebreaker (e.g. Euler's free
# first-turn code-gate break, Odore's free sentry break with 3+ virtual
# resources), or null if this card has no break_alt or it doesn't apply to
# this ice's subtypes. Availability conditions (requires_installed_this_turn,
# installed_cards_by_subtype_gte) are checked separately by the caller, since
# they require GameContext/InstalledCard state this registry doesn't have.
func get_break_alt_for_ice(card_id: String, ice_subtypes: Array) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has("break_alt"):
		return null
	var alt: Dictionary = card_def["break_alt"] as Dictionary
	var restriction: String = alt.get("subtype_restriction", "")
	if restriction != "" and not (restriction in ice_subtypes):
		return null
	return alt

# Returns the on_fully_break_code_gate trigger for an icebreaker, or null if none.
# Fires when the breaker is used to break the last unbroken subroutine on a code gate.
func get_on_fully_break_code_gate(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has("on_fully_break_code_gate"):
		return null
	return card_def["on_fully_break_code_gate"]

# Returns the on_fully_break_sentry trigger for an icebreaker, or null if none.
# Fires when the breaker is used to break the last unbroken subroutine on a sentry.
# Used by: Orca (charge 1 installed card on first full-break per turn).
func get_on_fully_break_sentry(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has("on_fully_break_sentry"):
		return null
	return card_def["on_fully_break_sentry"]

# Returns the on_fully_break_ice trigger for an icebreaker, or null if none.
# Fires when the breaker is used to break the last unbroken subroutine on
# any piece of ice, regardless of subtype.
# Used by: Makler (first time per turn -> gain 1cr).
func get_on_fully_break_ice(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has("on_fully_break_ice"):
		return null
	return card_def["on_fully_break_ice"]

# Returns the boost definition for an icebreaker, or null if none.
func get_boost(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has("boost"):
		return null
	return card_def["boost"]

# Returns true if this card has icebreaker abilities.
func is_icebreaker(card_id: String) -> bool:
	if get_break(card_id) != null:
		return true
	if not _abilities.has(card_id):
		return false
	return (_abilities[card_id] as Dictionary).has("break_barrier")

# Returns a top-level boolean flag from the ability definition (e.g. "fracter_only_break").
func get_flag(card_id: String, flag_name: String) -> bool:
	if not _abilities.has(card_id):
		return false
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	return card_def.get(flag_name, false) as bool


# Returns the interface_break definition dict for a trojan, or null if none.
# Used by Slap Vandal and similar "Interface →" abilities on hosted trojans.
func get_interface_break(card_id: String) -> Variant:
	return _get_trigger(card_id, "interface_break")


# Returns the umbrella_break definition dict, or null if none.
# Used by Umbrella (and future rig programs that break via hosted-trojan condition).
func get_umbrella_break(card_id: String) -> Variant:
	return _get_trigger(card_id, "umbrella_break")


# Returns the on_runner_passes trigger dict for an ice card, or null if none.
# Fires after the runner passes that specific ice (Phoneutria, Tatu-Bola, VSA).
func get_on_runner_passes(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_runner_passes")


# Returns the on_runner_passes_host trigger dict for a trojan, or null if none.
# Fires after the runner passes the ice the trojan is hosted on (Pichação).
func get_on_runner_passes_host(card_id: String) -> Variant:
	return _get_trigger(card_id, "on_runner_passes_host")


# Returns an Array of "when encountered" ability dicts for an ice card.
# These are the ice's own abilities that fire at encounter time (e.g. Jaguarundi's
# tag-or-click). They are distinct from the global encounter_ice event and are
# interruptible by AirbladeX (JSRF Ed.).
# Each element is a trigger dict suitable for AbilityInterpreter.execute_trigger().
# A single dict value is wrapped in an Array for uniform iteration.
func get_on_encounter_self(card_id: String) -> Array:
	if not _abilities.has(card_id):
		return []
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	var result: Variant = card_def.get("on_encounter_self", null)
	if result == null:
		return []
	if result is Array:
		return result as Array
	return [result]


# ── AI Projection ─────────────────────────────────────────────────────────────

# Returns an AI projection dict for the given card's on_play effects, or null
# if the card has no entry or no auto-projectable effects.
#
# The dict always contains a "complete" key:
#   true  — every effect was modelled; the projector can trust the dict fully.
#   false — some effects are unmodelable; callers should supplement from
#           AiCardHints (the fallback hint layer).
#
# IMPORTANT: credits_delta reflects the ability's gross credit gain/loss.
# The card's play cost is NOT deducted here — the caller must deduct rec.cost
# separately, exactly as the action mechanism already does for installs/runs.
#
# Example: Sure Gamble (cost 5, gain 9) → credits_delta: +9, complete: true
#          Caller deducts 5 → net +4.
func get_ai_projection(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	var op: Variant = card_def.get("on_play", null)
	if op == null:
		return null
	var effects: Array = (op as Dictionary).get("effects", []) as Array
	if effects.is_empty():
		return null

	var proj: Dictionary = {
		"complete":          true,
		"credits_delta":     0,
		"cards_drawn":       0,
		"clicks_gained":     0,
		"tags_added":        0,
		"bad_pub_given":     0,
		"installs_program":  false,
		"installs_hardware": false,
		"installs_resource": false,
		"install_from_deck": false,
		"program_subtype":   "",
		"runs_server":       "",
		"run_is_replaced":   false,
		"value_bonus":       0.0,
	}

	for eff_any in effects:
		var eff: Dictionary    = eff_any as Dictionary
		var etype: String      = eff.get("type", "") as String
		var params: Dictionary = eff.get("params", {}) as Dictionary

		match etype:
			"gain_credits":
				# Only model runner self-gain; corp-side effects are irrelevant here.
				if (params.get("subject", "runner") as String) == "runner":
					proj["credits_delta"] = (proj["credits_delta"] as int) \
						+ (params.get("amount", 0) as int)
			"draw_cards":
				proj["cards_drawn"] = (proj["cards_drawn"] as int) \
					+ (params.get("amount", 0) as int)
			"gain_clicks", "runner_gain_clicks":
				proj["clicks_gained"] = (proj["clicks_gained"] as int) \
					+ (params.get("amount", 0) as int)
			"add_tags":
				proj["tags_added"] = (proj["tags_added"] as int) \
					+ (params.get("amount", 0) as int)
			"give_bad_pub":
				proj["bad_pub_given"] = (proj["bad_pub_given"] as int) \
					+ (params.get("amount", 1) as int)
			"lose_clicks_next_turn":
				# Affects next turn — not capturable in the current-turn snapshot.
				# Apply a value_bonus penalty to partially offset the loss.
				proj["value_bonus"] = (proj["value_bonus"] as float) \
					- float(params.get("amount", 0) as int) * 2.0
				proj["complete"] = false
			"install_from_grip":
				match (params.get("card_type", "") as String):
					"program":  proj["installs_program"]  = true
					"hardware": proj["installs_hardware"] = true
					"resource": proj["installs_resource"] = true
					_:          proj["complete"] = false
			"initiate_run":
				var sv: String = params.get("server", "") as String
				if sv != "":
					proj["runs_server"] = sv
				else:
					proj["complete"] = false
			"search_deck":
				# Tutor — result depends on deck contents, can't be fully resolved.
				# Mark incomplete; populate install flags so the hint layer can refine.
				proj["install_from_deck"] = true
				proj["installs_program"]  = true
				var subtypes: Array = params.get("subtypes", []) as Array
				if "fracter" in subtypes or "decoder" in subtypes or "killer" in subtypes:
					proj["program_subtype"] = "icebreaker"
				proj["complete"] = false
			_:
				# Unrecognised or complex effect (custom _play types, choose_and_run,
				# set_run_modifier, psi_game, etc.) — partial projection only.
				proj["complete"] = false

	# If no useful delta was produced, return null — every effect was unmodelable
	# and the card should fall through entirely to AiCardHints.
	if (proj["credits_delta"] as int) == 0 \
			and (proj["cards_drawn"] as int) == 0 \
			and (proj["clicks_gained"] as int) == 0 \
			and not (proj["installs_program"] as bool) \
			and not (proj["installs_hardware"] as bool) \
			and not (proj["installs_resource"] as bool) \
			and (proj["runs_server"] as String) == "" \
			and (proj["value_bonus"] as float) == 0.0:
		return null

	return proj


# Corp-perspective projection of an operation's on-play effects.
# Mirrors get_ai_projection() but models subject="corp" effects instead of runner effects.
# Used by CorpStateEvaluator.project_corp_action() to auto-derive economy/draw ops.
# Returns null when no useful Corp-side effects are auto-derivable.
# Schema:
#   credits_delta        : int   — Corp credit gain (gross; caller already deducted play cost)
#   runner_credits_delta : int   — Runner credit gain from Corp ops that give the runner credits
#   cards_drawn          : int   — Corp cards drawn
#   complete             : bool  — true only if every effect was fully modelled
func get_corp_ai_projection(card_id: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	var op_entry: Variant = card_def.get("on_play", null)
	if op_entry == null:
		return null
	var op: Dictionary = op_entry as Dictionary
	var effects: Array = op.get("effects", []) as Array
	if effects.is_empty():
		# Modal operations — use the first mode's effects as a conservative estimate.
		var modes: Array = op.get("modes", []) as Array
		if not modes.is_empty():
			effects = ((modes[0] as Dictionary).get("effects", []) as Array)
	if effects.is_empty():
		return null

	var proj: Dictionary = {
		"complete":              true,
		"credits_delta":         0,
		"runner_credits_delta":  0,
		"cards_drawn":           0,
		"advancement_counters":  0,
	}

	for eff_any in effects:
		var eff: Dictionary    = eff_any as Dictionary
		var etype: String      = eff.get("type",   "") as String
		var params: Dictionary = eff.get("params", {}) as Dictionary
		match etype:
			"gain_credits":
				var subject: String = params.get("subject", "corp") as String
				var amount: int     = params.get("amount",  0)      as int
				if   subject == "corp":   proj["credits_delta"]        = (proj["credits_delta"]        as int) + amount
				elif subject == "runner": proj["runner_credits_delta"] = (proj["runner_credits_delta"] as int) + amount
				else:                     proj["complete"] = false
			"draw_cards":
				if (params.get("subject", "corp") as String) == "corp":
					proj["cards_drawn"] = (proj["cards_drawn"] as int) + (params.get("amount", 0) as int)
				else:
					proj["complete"] = false
			"add_counters_to_target":
				if (params.get("counter_type", "") as String) == "advancement":
					proj["advancement_counters"] = (proj["advancement_counters"] as int) + (params.get("amount", 0) as int)
				else:
					proj["complete"] = false
			_:
				proj["complete"] = false

	if (proj["credits_delta"]        as int) == 0 \
			and (proj["runner_credits_delta"] as int) == 0 \
			and (proj["cards_drawn"]          as int) == 0 \
			and (proj["advancement_counters"] as int) == 0:
		return null

	return proj


# Diagnostic: logs auto-projection coverage across the full loaded ability set.
# Call once at startup (or from a test scene) to audit which events are covered.
func log_projection_coverage() -> void:
	var full: Array  = []
	var partial: Array = []
	var null_proj: Array = []

	for card_id in _abilities.keys():
		var card_def: Dictionary = _abilities[card_id] as Dictionary
		if not card_def.has("on_play"):
			continue
		var proj: Variant = get_ai_projection(card_id)
		if proj == null:
			null_proj.append(card_id)
		elif (proj as Dictionary).get("complete", false):
			full.append(card_id)
		else:
			partial.append(card_id)

	print("AbilityRegistry AI projection coverage:")
	print("  Full  (%d): %s" % [full.size(),     ", ".join(full)])
	print("  Part. (%d): %s" % [partial.size(),  ", ".join(partial)])
	print("  Null  (%d): %s" % [null_proj.size(), ", ".join(null_proj)])


# ── Internal ──────────────────────────────────────────────────────────────────

func _get_trigger(card_id: String, trigger: String) -> Variant:
	if not _abilities.has(card_id):
		return null
	var card_def: Dictionary = _abilities[card_id] as Dictionary
	if not card_def.has(trigger):
		return null
	return card_def[trigger]

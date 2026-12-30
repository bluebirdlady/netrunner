# Audit fix checkpoints

Self-play checkpoints for `plan_audit_fixes.md`. Every checkpoint plays the same seeded games
over the five tuner matchups, so later checkpoints compare with the baseline game for game.

**How to run a checkpoint**

```
python tuner/selfplay_report.py run --out Planning/checkpoints/<name> --title "<title>" --compare Planning/checkpoints/baseline/results.csv
```

That plays 50 games per matchup. Matchup k, in `tuner/weights_config.json` order, uses seeds
100000 + 1000k to 100000 + 1000k + 49, with `tuner/best_weights.json`. Each checkpoint folder
keeps `results.csv` (one row per game), `summary.txt` and `summary.svg`. The raw logs stay on
disk under `logs/`, which git ignores. Any game can be replayed on its own:

```
godot --path . --headless res://Scenes/SelfPlay.tscn -- --batch 1 --verbose --corp-opponent <corp> --runner-opponent <runner> --weights tuner/best_weights.json --seed <seed>
```

---

## Baseline: 2026-12-29, after step 2.4

Commit: step 2.4 (Phases 1 and 2.1 to 2.4 done; nothing in Phases 3 to 8 yet, apart from the
3.5b and 3.5c fixes pulled forward). 250 games, 50 per matchup. About 35 minutes on 15
processes.

![Baseline checkpoint](checkpoints/baseline/summary.svg)

| Matchup | Corp win rate (95% interval) | Mean turns | Endings |
|---|---|---|---|
| HB Midnight Glacier vs Lat | 6% (2–16%) | 20.1 | Corp decked 41, Runner scored 6, flatline 3 |
| NBN Reality Plus vs Zahya | 60% (46–72%) | 14.8 | Corp scored 26, Runner scored 14, Corp decked 6, flatline 4 |
| Jinteki Regenesis vs Arissana | 18% (10–31%) | 10.4 | Runner scored 39, flatline 6, Corp scored 3, Corp decked 2 |
| Weyland Built to Last vs Tao | 30% (19–44%) | 12.0 | Runner scored 35, flatline 13, Corp scored 2 |
| Ob Fast Advance vs Loup | 16% (8–29%) | 13.9 | Runner scored 40, Corp scored 8, Corp decked 2 |
| **All** | **26% (21–32%)** | **14.2** | |

**What it shows**

- **The Corp decks itself.** 51 of 250 games (20%) ended with the Corp drawing from an empty
  R&D. In the HB matchup it's 41 of 50. This is finding A2 (the Corp's planner never sees the
  cards it draws), fixed in step 4.3.
- **The Corp rarely scores out.** It won by agenda points in 39 of 250 games, and 26 of those
  were NBN. Its other wins came from damage. Findings A1 and A3 (it values nearly scoring above
  scoring, and treats every central run as a stolen agenda) are fixed in steps 4.1 and 4.2.
- **Script errors:** 1, the Big Deal `ctx.corp_score` crash planned for step 3.1
  (Ob vs Loup, chunk starting at seed 104017).

**Weights note.** The plan asked for `best_weights.json` and `best_corp_weights.json`. Both
files turn out to hold Corp weights: `best_weights.json` is the newer tuner result (738b978),
`best_corp_weights.json` an older run. There is no Runner weights file, so the Runner plays with
its defaults. The baseline uses `best_weights.json`, the file every gate batch has used.

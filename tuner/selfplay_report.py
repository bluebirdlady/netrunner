#!/usr/bin/env python3
"""
Self-play batches and reports (plan step 2.4).

Every self-play game prints one machine-readable line:
    RESULT {"seed": 100000, "corp": "...", "runner": "...", "winner": "corp",
            "end": "agenda_points", "turns": 14, ...}
This script runs seeded batches over the tuner matchups and turns those lines
into a CSV, a per-matchup summary and an SVG chart.

Run a checkpoint (the same seeds every time, so checkpoints compare game for game):
    python tuner/selfplay_report.py run --out Planning/checkpoints/baseline

Report on logs you already have (files or folders of .log files):
    python tuner/selfplay_report.py report some_dir/ --out Planning/checkpoints/x

Compare a checkpoint against the baseline, paired by seed:
    python tuner/selfplay_report.py report Planning/checkpoints/phase3 \
        --compare Planning/checkpoints/baseline/results.csv

Seeds: matchup k (in weights_config.json order) uses seeds
seed_base + 1000*k + i for game i = 0..games-1.  Standard library only.
"""

import argparse
import csv
import json
import math
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

TUNER_DIR = Path(__file__).resolve().parent
PROJECT_DIR = TUNER_DIR.parent

# End-reason buckets, in chart order.  Colours are the dataviz reference
# palette's categorical slots, in its fixed order (validated for adjacent pairs).
BUCKETS = [
    ("runner_agenda", "Runner scored out",       "#257de0", "#ffffff"),
    ("corp_agenda",   "Corp scored out",         "#f47230", "#191919"),
    ("decked",        "Corp drew from empty R&D", "#00b894", "#191919"),
    ("flatline",      "Damage flatline",         "#f2a600", "#191919"),
    ("hand_size",     "Hand-size flatline",      "#ee7fac", "#191919"),
    ("card_win",      "Card win condition",      "#008a17", "#ffffff"),
    ("draw",          "Draw",                    "#6a4ce2", "#ffffff"),
    ("other",         "Other / unknown",         "#ec4647", "#ffffff"),
]
BUCKET_KEYS = [b[0] for b in BUCKETS]

CSV_FIELDS = ["corp", "runner", "seed", "winner", "end", "bucket", "turns",
              "actions", "corp_points", "runner_points", "weights"]


def bucket_of(end: str, winner: str) -> str:
    if end == "agenda_points":
        return "runner_agenda" if winner == "runner" else "corp_agenda"
    if end == "decked":
        return "decked"
    if end == "flatline_damage":
        return "flatline"
    if end == "flatline_hand_size":
        return "hand_size"
    if end in ("card_win_condition", "assassination"):
        return "card_win"
    if end in ("turn_limit", "simultaneous_win") or winner == "draw":
        return "draw"
    return "other"


def wilson(k: int, n: int, z: float = 1.96) -> tuple[float, float]:
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


# ── Running batches ───────────────────────────────────────────────────────────

def load_matchups() -> list[dict]:
    cfg = json.loads((TUNER_DIR / "weights_config.json").read_text(encoding="utf-8"))
    return cfg["matchups"]


def run_chunk(godot: str, matchup: dict, seed: int, games: int, weights: str,
              log_path: Path, timeout: int) -> tuple[Path, int]:
    cmd = [godot, "--path", str(PROJECT_DIR), "--headless", "res://Scenes/SelfPlay.tscn", "--",
           "--batch", str(games), "--corp-opponent", matchup["corp"],
           "--runner-opponent", matchup["runner"], "--seed", str(seed)]
    if weights:
        cmd += ["--weights", weights]
    with open(log_path, "w", encoding="utf-8", errors="replace") as fh:
        try:
            proc = subprocess.run(cmd, stdout=fh, stderr=subprocess.STDOUT,
                                  cwd=PROJECT_DIR, timeout=timeout)
            return log_path, proc.returncode
        except subprocess.TimeoutExpired:
            fh.write("\nSELFPLAY_REPORT: TIMEOUT\n")
            return log_path, -1


def cmd_run(args) -> None:
    out = Path(args.out)
    logs = out / "logs"
    logs.mkdir(parents=True, exist_ok=True)
    jobs = []
    for k, m in enumerate(load_matchups()):
        first = args.seed_base + 1000 * k
        per = math.ceil(args.games / args.chunks)
        start = 0
        while start < args.games:
            n = min(per, args.games - start)
            log = logs / f"{m['corp']}__{m['runner']}__{first + start}.log"
            jobs.append((m, first + start, n, log))
            start += n
    print(f"Running {len(jobs)} chunks ({args.games} games x {len(jobs) // args.chunks} matchups), "
          f"{args.parallel} at a time; logs in {logs}")
    with ThreadPoolExecutor(max_workers=args.parallel) as pool:
        futures = [pool.submit(run_chunk, args.godot, m, s, n, args.weights, log, args.timeout)
                   for (m, s, n, log) in jobs]
        for f in futures:
            log, code = f.result()
            print(f"  done ({'ok' if code == 0 else 'exit ' + str(code)}): {log.name}")
    args.inputs = [str(logs)]
    cmd_report(args)


# ── Reading results ───────────────────────────────────────────────────────────

def read_logs(inputs: list[str]) -> tuple[list[dict], int, list[str]]:
    files: list[Path] = []
    for i in inputs:
        p = Path(i)
        files += sorted(p.glob("*.log")) if p.is_dir() else [p]
    rows, script_errors, timeouts = [], 0, []
    for f in files:
        text = f.read_text(encoding="utf-8", errors="replace")
        script_errors += text.count("SCRIPT ERROR")
        if "SELFPLAY_REPORT: TIMEOUT" in text:
            timeouts.append(f.name)
        for line in text.splitlines():
            if line.startswith("RESULT "):
                r = json.loads(line[7:])
                r["bucket"] = bucket_of(r.get("end", ""), r.get("winner", ""))
                rows.append(r)
    rows.sort(key=lambda r: (r["corp"], r["runner"], int(r["seed"])))
    return rows, script_errors, timeouts


def read_csv(path: str) -> list[dict]:
    with open(path, newline="", encoding="utf-8") as fh:
        return list(csv.DictReader(fh))


def summarise(rows: list[dict]) -> list[dict]:
    groups: dict[tuple, list[dict]] = {}
    for r in rows:
        groups.setdefault((r["corp"], r["runner"]), []).append(r)
    order = [(m["corp"], m["runner"]) for m in load_matchups()]
    keys = [k for k in order if k in groups] + sorted(k for k in groups if k not in order)
    out = []
    for key in keys:
        g = groups[key]
        n = len(g)
        corp = sum(1 for r in g if r["winner"] == "corp")
        runner = sum(1 for r in g if r["winner"] == "runner")
        lo, hi = wilson(corp, n)
        counts = {b: sum(1 for r in g if r["bucket"] == b) for b in BUCKET_KEYS}
        out.append({"corp": key[0], "runner": key[1], "n": n, "corp_wins": corp,
                    "runner_wins": runner, "draws": n - corp - runner,
                    "corp_rate": corp / n, "lo": lo, "hi": hi,
                    "mean_turns": sum(int(r["turns"]) for r in g) / n, "buckets": counts})
    return out


ACRONYMS = {"hb": "HB", "nbn": "NBN", "rp": "RP", "ob": "Ob", "btl": "BtL"}


def short(corp: str, runner: str) -> str:
    c = " ".join(ACRONYMS.get(w, w.capitalize()) for w in corp.split("_"))
    rn = runner.replace("runner_", "").split("_")[0].capitalize()
    return f"{c} vs {rn}"


# ── Chart ─────────────────────────────────────────────────────────────────────

def esc(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def write_svg(summary: list[dict], path: Path, title: str) -> None:
    W, label_w, gap = 960, 250, 40
    pa_w = 250                       # panel A: Corp win rate
    pb_x = label_w + pa_w + gap      # panel B: end reasons
    pb_w = W - pb_x - 20
    # legend for panel B, wrapped to the panel's width
    legend, lx, ly = [], pb_x, 70
    for key, label, col, _ in BUCKETS:
        if not any(s["buckets"][key] for s in summary):
            continue
        item_w = 14 + 6.0 * len(label) + 12
        if lx + item_w > W - 10 and lx > pb_x:
            lx, ly = pb_x, ly + 16
        legend.append((lx, ly, label, col))
        lx += item_w
    row_h, top = 34, ly + 42
    H = top + row_h * len(summary) + 40
    pa_x = label_w
    ink, ink2, grid, surf = "#191919", "#666666", "#e5e5e5", "#ffffff"
    font = "font-family='system-ui, -apple-system, Segoe UI, sans-serif'"
    o = [f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {W} {H}' width='{W}' height='{H}' {font}>",
         f"<rect width='{W}' height='{H}' fill='{surf}'/>",
         f"<text x='20' y='28' font-size='16' font-weight='600' fill='{ink}'>{esc(title)}</text>",
         f"<text x='{pa_x}' y='60' font-size='12' font-weight='600' fill='{ink}'>Corp win rate (95% interval)</text>",
         f"<text x='{pb_x}' y='60' font-size='12' font-weight='600' fill='{ink}'>How games ended</text>"]
    for lx, ly, label, col in legend:
        o.append(f"<rect x='{lx}' y='{ly}' width='10' height='10' rx='2' fill='{col}'/>")
        o.append(f"<text x='{lx + 14}' y='{ly + 9}' font-size='10.5' fill='{ink2}'>{esc(label)}</text>")
    # panel A axis
    bottom = top + row_h * len(summary)
    for pct in (0, 25, 50, 75, 100):
        x = pa_x + pa_w * pct / 100
        stroke = "#b3b3b3' stroke-dasharray='3 3" if pct == 50 else grid
        o.append(f"<line x1='{x}' y1='{top - 8}' x2='{x}' y2='{bottom}' stroke='{stroke}' stroke-width='1'/>")
        o.append(f"<text x='{x}' y='{bottom + 16}' font-size='10.5' fill='{ink2}' text-anchor='middle'>{pct}%</text>")
    for i, s in enumerate(summary):
        cy = top + row_h * i + row_h / 2
        o.append(f"<text x='{label_w - 12}' y='{cy + 4}' font-size='12' fill='{ink}' text-anchor='end'>"
                 f"{esc(short(s['corp'], s['runner']))}</text>")
        x0, x1 = pa_x + pa_w * s["lo"], pa_x + pa_w * s["hi"]
        xp = pa_x + pa_w * s["corp_rate"]
        o.append(f"<line x1='{x0}' y1='{cy}' x2='{x1}' y2='{cy}' stroke='#257de0' stroke-width='2' stroke-linecap='round'/>")
        o.append(f"<circle cx='{xp}' cy='{cy}' r='5' fill='#257de0' stroke='{surf}' stroke-width='2'/>")
        o.append(f"<text x='{xp}' y='{cy - 9}' font-size='10.5' fill='{ink2}' text-anchor='middle'>"
                 f"{round(100 * s['corp_rate'])}%</text>")
        # panel B stacked bar
        bx, bh = pb_x, 18
        usable = pb_w - 90
        segs = [(k, c, t, s["buckets"][k]) for (k, _, c, t) in BUCKETS if s["buckets"][k]]
        for j, (k, col, tcol, cnt) in enumerate(segs):
            w = usable * cnt / s["n"]
            wd = max(1.0, w - (2 if j < len(segs) - 1 else 0))
            o.append(f"<rect x='{bx:.1f}' y='{cy - bh / 2}' width='{wd:.1f}' height='{bh}' rx='2' fill='{col}'>"
                     f"<title>{esc(dict((b[0], b[1]) for b in BUCKETS)[k])}: {cnt} of {s['n']}</title></rect>")
            if wd >= 22:
                o.append(f"<text x='{bx + wd / 2:.1f}' y='{cy + 4}' font-size='10.5' fill='{tcol}' "
                         f"text-anchor='middle'>{cnt}</text>")
            bx += w
        o.append(f"<text x='{pb_x + usable + 8}' y='{cy + 4}' font-size='10.5' fill='{ink2}'>"
                 f"{s['mean_turns']:.1f} turns</text>")
    n_total = sum(s["n"] for s in summary)
    o.append(f"<text x='20' y='{H - 10}' font-size='10.5' fill='{ink2}'>{n_total} games; "
             f"{summary[0]['n'] if summary else 0} per matchup. Counts inside bars; mean game length at right.</text>")
    o.append("</svg>")
    path.write_text("\n".join(o), encoding="utf-8")


# ── Report ────────────────────────────────────────────────────────────────────

def cmd_report(args) -> None:
    rows, script_errors, timeouts = read_logs(args.inputs)
    if not rows:
        sys.exit("No RESULT lines found.")
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    with open(out / "results.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=CSV_FIELDS, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)
    summary = summarise(rows)
    write_svg(summary, out / "summary.svg", args.title)

    lines = [f"{len(rows)} games, {script_errors} script errors"
             + (f", {len(timeouts)} timed-out chunks: {', '.join(timeouts)}" if timeouts else "")]
    lines.append(f"{'matchup':44} {'n':>3} {'corp%':>6} {'95% CI':>13} {'turns':>6}  end reasons")
    for s in summary:
        ends = ", ".join(f"{b[1]} {s['buckets'][b[0]]}" for b in BUCKETS if s["buckets"][b[0]])
        lines.append(f"{short(s['corp'], s['runner']):44} {s['n']:3} {100 * s['corp_rate']:5.0f}% "
                     f"{100 * s['lo']:5.0f}-{100 * s['hi']:3.0f}% {s['mean_turns']:6.1f}  {ends}")
    tc = sum(s["corp_wins"] for s in summary)
    lo, hi = wilson(tc, len(rows))
    lines.append(f"{'all matchups':44} {len(rows):3} {100 * tc / len(rows):5.0f}% {100 * lo:5.0f}-{100 * hi:3.0f}% "
                 f"{sum(int(r['turns']) for r in rows) / len(rows):6.1f}")

    if args.compare:
        base = {(r["corp"], r["runner"], int(r["seed"])): r for r in read_csv(args.compare)}
        lines.append("")
        lines.append(f"Compared with {args.compare}, paired by seed:")
        lines.append(f"{'matchup':44} {'pairs':>5} {'corp% then':>10} {'now':>5} {'change':>7}  "
                     f"{'same winner':>11}")
        for s in summary:
            pairs = [(base[(r["corp"], r["runner"], int(r["seed"]))], r) for r in rows
                     if (r["corp"], r["runner"]) == (s["corp"], s["runner"])
                     and (r["corp"], r["runner"], int(r["seed"])) in base]
            if not pairs:
                continue
            n = len(pairs)
            then = sum(1 for b, _ in pairs if b["winner"] == "corp") / n
            now = sum(1 for _, r in pairs if r["winner"] == "corp") / n
            same = sum(1 for b, r in pairs if b["winner"] == r["winner"])
            lines.append(f"{short(s['corp'], s['runner']):44} {n:5} {100 * then:9.0f}% {100 * now:4.0f}% "
                         f"{100 * (now - then):+6.0f}%  {same:5}/{n}")
    text = "\n".join(lines)
    (out / "summary.txt").write_text(text + "\n", encoding="utf-8")
    print(text)
    print(f"\nWrote {out / 'results.csv'}, {out / 'summary.txt'}, {out / 'summary.svg'}")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    def common(p):
        p.add_argument("--out", required=True, help="output folder")
        p.add_argument("--title", default="Self-play checkpoint")
        p.add_argument("--compare", help="results.csv of an earlier checkpoint to pair against")

    r = sub.add_parser("run", help="run seeded games over every tuner matchup, then report")
    common(r)
    r.add_argument("--games", type=int, default=50, help="games per matchup (default 50)")
    r.add_argument("--seed-base", type=int, default=100000)
    r.add_argument("--weights", default="tuner/best_weights.json")
    r.add_argument("--chunks", type=int, default=2, help="processes per matchup (default 2)")
    r.add_argument("--parallel", type=int, default=10, help="processes at once (default 10)")
    r.add_argument("--godot", default="godot")
    r.add_argument("--timeout", type=int, default=6 * 3600, help="seconds per chunk")
    r.set_defaults(func=cmd_run)

    p = sub.add_parser("report", help="report on existing self-play logs")
    common(p)
    p.add_argument("inputs", nargs="+", help="log files or folders of .log files")
    p.set_defaults(func=cmd_report)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()

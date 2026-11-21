"""Weighted mean and verbal interpretation of the ISO/IEC 25010 survey (for Chapter 5, Sections 5.2 and 5.3).

Input: a CSV with one row per respondent. Columns: respondent_id, group, then FS1..FS5, PE1..PE5,
CO1..CO5, US1..US5, RE1..RE5, SE1..SE5, MA1..MA5, PO1..PO5. Ratings are whole numbers 1 to 5.
A blank cell means the item was not answered (it is left out of N for that item).

Formula (Section 4.5): WM = sum(f x w) / N, where f is the number of respondents who gave rating w
and N is the number of respondents who answered.
  * Item WM: over the answers to that item.
  * Characteristic WM: over all answers to the five items of that characteristic.
  * Overall WM: the average of the eight characteristic WMs.
Each mean is rounded to two decimals, then interpreted with the scale in Table 4.7.

Usage:  python weighted_mean.py responses.csv [--by-group] [--out results.md]
Uses only the Python standard library.
"""
import argparse
import csv
import sys
from collections import Counter

CHARACTERISTICS = [
    ("FS", "Functional Suitability"), ("PE", "Performance Efficiency"), ("CO", "Compatibility"),
    ("US", "Usability"), ("RE", "Reliability"), ("SE", "Security"),
    ("MA", "Maintainability"), ("PO", "Portability"),
]
ITEMS = [f"{code}{n}" for code, _ in CHARACTERISTICS for n in range(1, 6)]
SCALE = [(4.21, "Strongly Agree (Excellent)"), (3.41, "Agree (Very Good)"), (2.61, "Neutral (Good)"),
         (1.81, "Disagree (Fair)"), (1.00, "Strongly Disagree (Poor)")]


def interpret(mean):
    """Verbal interpretation of a mean already rounded to two decimals (Table 4.7)."""
    if mean is None:
        return "No answers"
    for lower, label in SCALE:
        if mean >= lower:
            return label
    raise ValueError(f"mean {mean} is below 1.00")


def weighted_mean(ratings):
    """WM = sum(f * w) / N, rounded to two decimals; None when nobody answered."""
    if not ratings:
        return None, Counter(), 0
    f = Counter(ratings)
    n = sum(f.values())
    return round(sum(w * count for w, count in f.items()) / n + 1e-9, 2), f, n


def read_responses(path):
    rows, problems = [], []
    with open(path, newline="", encoding="utf-8-sig") as handle:
        reader = csv.DictReader(handle)
        missing = [c for c in ["respondent_id", "group", *ITEMS] if c not in (reader.fieldnames or [])]
        if missing:
            sys.exit(f"The CSV is missing these columns: {', '.join(missing)}")
        for line, row in enumerate(reader, start=2):
            clean = {"respondent_id": row["respondent_id"].strip(), "group": row["group"].strip() or "(no group)"}
            for item in ITEMS:
                value = (row.get(item) or "").strip()
                if value == "":
                    clean[item] = None
                elif value in {"1", "2", "3", "4", "5"}:
                    clean[item] = int(value)
                else:
                    clean[item] = None
                    problems.append(f"line {line}, {item}: '{value}' is not a rating from 1 to 5 (left out)")
            rows.append(clean)
    return rows, problems


def summarize(rows):
    result = {"items": {}, "characteristics": {}, "respondents": len(rows)}
    for code, name in CHARACTERISTICS:
        pooled = []
        for n in range(1, 6):
            item = f"{code}{n}"
            answers = [r[item] for r in rows if r[item] is not None]
            pooled += answers
            wm, f, count = weighted_mean(answers)
            result["items"][item] = {"wm": wm, "n": count, "f": f, "vi": interpret(wm)}
        wm, f, count = weighted_mean(pooled)
        result["characteristics"][code] = {"name": name, "wm": wm, "n": count, "f": f, "vi": interpret(wm)}
    means = [c["wm"] for c in result["characteristics"].values() if c["wm"] is not None]
    overall = round(sum(means) / len(means) + 1e-9, 2) if means else None
    result["overall"] = {"wm": overall, "vi": interpret(overall)}
    return result


def table(result, title):
    lines = [f"**{title}** (respondents: {result['respondents']})", "",
             "| Quality Characteristic | Weighted Mean | Verbal Interpretation |", "|---|---|---|"]
    for c in result["characteristics"].values():
        wm = "-" if c["wm"] is None else f"{c['wm']:.2f}"
        lines.append(f"| {c['name']} | {wm} | {c['vi']} |")
    o = result["overall"]
    lines.append(f"| **Overall Mean** | **{'-' if o['wm'] is None else format(o['wm'], '.2f')}** | **{o['vi']}** |")
    lines += ["", "| Item | 5 | 4 | 3 | 2 | 1 | N | WM | Verbal Interpretation |", "|---|---|---|---|---|---|---|---|---|"]
    for item, s in result["items"].items():
        f = s["f"]
        wm = "-" if s["wm"] is None else f"{s['wm']:.2f}"
        lines.append(f"| {item} | {f[5]} | {f[4]} | {f[3]} | {f[2]} | {f[1]} | {s['n']} | {wm} | {s['vi']} |")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("csv")
    parser.add_argument("--by-group", action="store_true", help="also show results for each respondent group")
    parser.add_argument("--out", help="write the Markdown tables to this file")
    args = parser.parse_args()
    rows, problems = read_responses(args.csv)
    if not rows:
        sys.exit("The CSV has no responses yet.")
    parts = [table(summarize(rows), "Table 5.x. Mean Scores per Quality Characteristic (all respondents)")]
    if args.by_group:
        for group in sorted({r["group"] for r in rows}):
            parts.append(table(summarize([r for r in rows if r["group"] == group]), f"Table 5.x. Mean Scores per Quality Characteristic ({group})"))
    if problems:
        parts.append("Data problems (these cells were left out):\n" + "\n".join(f"- {p}" for p in problems))
    text = "\n\n".join(parts) + "\n"
    if args.out:
        with open(args.out, "w", encoding="utf-8") as handle:
            handle.write(text)
    sys.stdout.reconfigure(encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()

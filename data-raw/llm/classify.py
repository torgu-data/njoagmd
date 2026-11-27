"""Second reader for the charge categories: Claude, through the Message Batches API.

Outside the package build. Reads data-raw/llm/texts.csv (from export_texts.R) and
instructions.md; sends each text's agency name and charge text, never the rules' categories.

    python classify.py submit --dry-run            # build the requests, send nothing
    python classify.py submit --sample 60          # pilot: 60 random texts
    python classify.py submit                      # all texts
    python classify.py fetch <batch_id>            # wait for the batch, write out/llm_<batch_id>.csv
    python classify.py compare out/llm_<id>.csv    # compare with the rules: out/compare_<id>.csv

submit keeps a copy of the texts it sends as out/texts_<batch_id>.csv, which compare and
merge_ledger.R read (texts.csv may have been re-exported since).

Run from data-raw/llm/. Credentials: ANTHROPIC_API_KEY, or an `ant auth login` profile.
"""

import argparse
import csv
import json
import random
import sys
import time
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
MODEL = "claude-opus-5-5"
EFFORT = "medium"
MAX_TOKENS = 4000

CATEGORIES = [
    "Abuse of authority",
    "Alcohol and drugs",
    "Attendance and leave",
    "Computers and confidential information",
    "Courtesy and conduct toward others",
    "Criminal conduct",
    "Domestic violence",
    "Equipment and property",
    "Failure to report",
    "Firearms and weapons",
    "Fitness for duty",
    "Harassment and discrimination",
    "Improper contact with inmates",
    "Insubordination and orders",
    "Neglect of duty and performance",
    "Off-duty conduct and outside employment",
    "Security and custody",
    "Sexual misconduct",
    "Training, certification and licensing",
    "Untruthfulness and falsification",
    "Use of force and physical abuse",
    "Vehicles and driving",
    "General misconduct (unspecified)",
]
FALLBACK = "General misconduct (unspecified)"

SCHEMA = {
    "type": "object",
    "properties": {
        "categories": {"type": "array", "items": {"type": "string", "enum": CATEGORIES}},
        "note": {"type": "string"},
    },
    "required": ["categories", "note"],
    "additionalProperties": False,
}

# Batch prices for claude-opus-5-5, USD per million tokens: half of $4 input / $20 output;
# cache reads $0.20 and cache writes 1.25x input, both halved. For the estimate printed by fetch.
PRICE = {"input": 2.00, "output": 10.00, "cache_read": 0.10, "cache_write": 2.50}


def read_texts():
    with open(HERE / "texts.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def system_blocks():
    text = (HERE / "instructions.md").read_text(encoding="utf-8")
    return [{"type": "text", "text": text, "cache_control": {"type": "ephemeral", "ttl": "1h"}}]


def user_message(row):
    return f"Agency: {row['agency_name']}\n\nCharge text:\n{row['sustained_charges']}"


def build_requests(rows):
    system = system_blocks()
    return [
        {
            "custom_id": row["id"],
            "params": {
                "model": MODEL,
                "max_tokens": MAX_TOKENS,
                "system": system,
                "output_config": {
                    "effort": EFFORT,
                    "format": {"type": "json_schema", "schema": SCHEMA},
                },
                "messages": [{"role": "user", "content": user_message(row)}],
            },
        }
        for row in rows
    ]


def cmd_submit(args):
    rows = read_texts()
    if args.sample:
        rows = random.Random(args.seed).sample(rows, args.sample)
    requests = build_requests(rows)
    if args.dry_run:
        print(json.dumps(requests[0], indent=2, ensure_ascii=False)[:3000])
        sys_chars = len(requests[0]["params"]["system"][0]["text"])
        msg_chars = sum(len(r["params"]["messages"][0]["content"]) for r in requests)
        print(f"\n{len(requests)} requests; system prompt {sys_chars} chars "
              f"(~{sys_chars // 4} tokens), messages {msg_chars} chars (~{msg_chars // 4} tokens).")
        return
    import anthropic

    client = anthropic.Anthropic()
    batch = client.messages.batches.create(requests=requests)
    OUT.mkdir(exist_ok=True)
    with open(OUT / "batches.txt", "a", encoding="utf-8") as f:
        f.write(f"{batch.id}\t{len(requests)}\t{time.strftime('%Y-%m-%d %H:%M')}\n")
    with open(OUT / f"texts_{batch.id}.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    print(f"Submitted {len(requests)} requests: batch {batch.id}")
    print(f"The texts sent are in out/texts_{batch.id}.csv")


def cmd_fetch(args):
    import anthropic

    client = anthropic.Anthropic()
    while True:
        batch = client.messages.batches.retrieve(args.batch_id)
        if batch.processing_status == "ended":
            break
        print(f"{batch.processing_status}: {batch.request_counts.processing} processing")
        time.sleep(60)
    usage = Counter()
    out_rows = []
    for result in client.messages.batches.results(args.batch_id):
        row = {"id": result.custom_id, "result": result.result.type,
               "stop_reason": "", "llm_categories": "", "note": ""}
        if result.result.type == "succeeded":
            msg = result.result.message
            row["stop_reason"] = msg.stop_reason
            u = msg.usage
            usage.update({
                "input": u.input_tokens, "output": u.output_tokens,
                "cache_read": u.cache_read_input_tokens or 0,
                "cache_write": u.cache_creation_input_tokens or 0,
            })
            text = next((b.text for b in msg.content if b.type == "text"), None)
            if msg.stop_reason == "end_turn" and text:
                answer = json.loads(text)
                cats = [c for c in CATEGORIES if c in set(answer["categories"])]
                row["llm_categories"] = "; ".join(cats)
                row["note"] = answer["note"]
        out_rows.append(row)
    out_rows.sort(key=lambda r: r["id"])
    OUT.mkdir(exist_ok=True)
    path = OUT / f"llm_{args.batch_id}.csv"
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(out_rows[0]))
        w.writeheader()
        w.writerows(out_rows)
    print(f"{len(out_rows)} results written to {path}")
    print("results:", dict(Counter(r["result"] for r in out_rows)),
          " stop reasons:", dict(Counter(r["stop_reason"] for r in out_rows)))
    cost = sum(usage[k] * PRICE[k] for k in PRICE) / 1e6
    print("tokens:", dict(usage), f" estimated cost: ${cost:.2f}")


def split(s):
    return set(filter(None, (c.strip() for c in s.split(";"))))


def cmd_compare(args):
    # The texts this batch was sent (kept by submit), or texts.csv for batches before that.
    sent = Path(args.llm_csv).with_name(Path(args.llm_csv).name.replace("llm_", "texts_", 1))
    if sent.exists():
        with open(sent, newline="", encoding="utf-8") as f:
            texts = {r["id"]: r for r in csv.DictReader(f)}
    else:
        texts = {r["id"]: r for r in read_texts()}
    with open(args.llm_csv, newline="", encoding="utf-8") as f:
        llm = [r for r in csv.DictReader(f)]
    rows, by_cat = [], Counter()
    for r in llm:
        t = texts[r["id"]]
        answered = r["result"] == "succeeded" and r["stop_reason"] == "end_turn"
        a, b = split(t["rules_categories"]), split(r["llm_categories"])
        weak = (not a) or a == {FALLBACK} or (answered and ((not b) or b == {FALLBACK}))
        status = ("no answer" if not answered else "agree" if a == b else "disagree")
        for c in a - b:
            by_cat[(c, "rules only")] += 1
        for c in b - a:
            by_cat[(c, "llm only")] += 1
        rows.append({
            "id": r["id"], "agency_id": t["agency_id"], "agency_name": t["agency_name"],
            "status": status, "review": status != "agree" or weak,
            "rules_only": "; ".join(sorted(a - b)) if answered else "",
            "llm_only": "; ".join(sorted(b - a)) if answered else "",
            "rules_categories": t["rules_categories"], "llm_categories": r["llm_categories"],
            "note": r["note"], "sustained_charges": t["sustained_charges"],
        })
    path = OUT / Path(args.llm_csv).name.replace("llm_", "compare_")
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    n = len(rows)
    status = Counter(r["status"] for r in rows)
    print(f"{n} texts: " + ", ".join(f"{k} {v} ({100 * v / n:.0f}%)" for k, v in status.items()))
    print(f"to review (disagree, no answer, or fallback-only / empty on either side): "
          f"{sum(r['review'] for r in rows)}")
    print("\ncategories given by one reader only:")
    for cat in CATEGORIES:
        r_only, l_only = by_cat[(cat, "rules only")], by_cat[(cat, "llm only")]
        if r_only or l_only:
            print(f"  {cat:42s} rules only {r_only:4d}   llm only {l_only:4d}")
    print(f"\nwritten to {path}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("submit")
    s.add_argument("--sample", type=int)
    s.add_argument("--seed", type=int, default=2026)
    s.add_argument("--dry-run", action="store_true")
    s.set_defaults(func=cmd_submit)
    f = sub.add_parser("fetch")
    f.add_argument("batch_id")
    f.set_defaults(func=cmd_fetch)
    c = sub.add_parser("compare")
    c.add_argument("llm_csv")
    c.set_defaults(func=cmd_compare)
    args = p.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()

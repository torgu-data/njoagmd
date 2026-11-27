# Second reader for the charge categories

Not part of the package build. `classify.py` gives each charge text to Claude (Message Batches
API) with `instructions.md`, the category rules in prose, and compares its answers with the
categories the vignette's rules give. Texts where the two disagree, or where either gives only
the fallback or nothing, are the ones to review by hand before they go into the ledger
(`inst/extdata/charge_category_ledger.csv`).

## Setup

Python 3.10 or later. From this folder:

```sh
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

Credentials: `ANTHROPIC_API_KEY`, or a profile from `ant auth login`.

## Run

From the package root, after `data-raw/build_and_save_data.R`:

```sh
Rscript data-raw/llm/export_texts.R        # -> data-raw/llm/texts.csv
```

Then from this folder:

```sh
.venv/bin/python classify.py submit --dry-run      # builds the requests, sends nothing
.venv/bin/python classify.py submit --sample 60    # a pilot; prints the batch id
.venv/bin/python classify.py fetch <batch_id>      # waits, writes out/llm_<batch_id>.csv
.venv/bin/python classify.py compare out/llm_<batch_id>.csv
```

`fetch` prints the tokens used and an estimated cost. `compare` writes
`out/compare_<batch_id>.csv`, one row per text, with `review` marking the texts to check.
`submit` keeps a copy of the texts it sends as `out/texts_<batch_id>.csv`; `compare` and
`merge_ledger.R` read that copy. `texts.csv` and `out/` are not committed.

`rules_categories` in `texts.csv` is the build's answer: the rules' for a text not yet in the
ledger, the ledger's for a reviewed one.

## Handling new charge texts from the OAG

When there is a new OAG file to process, thee build gives each charge text that isn't in the ledger the rules'
answer and lists it. To review those texts and add them to the ledger, from the package root:

```sh
Rscript data-raw/llm/export_texts.R --new          # only the texts not in the ledger
cd data-raw/llm
.venv/bin/python classify.py submit                # prints <batch_id>
.venv/bin/python classify.py fetch <batch_id>
.venv/bin/python classify.py compare out/llm_<batch_id>.csv   # optional: the per-category summary
cd ../..
Rscript data-raw/llm/merge_ledger.R agree <batch_id>
```

`agree` adds each text where the rules and the LLM give the same categories to the ledger as a
`rules` row, and lists the agreed texts that have only the fallback or no category. It writes
the rest (disagreements, and texts with no answer) to `out/review_<batch_id>.csv`. For each row
there, set `decision`: `rules`, `llm`, or `manual` with `categories` filled in (separated by
`; `). Add a `note` saying why wherever the answer isn't the rules'. Then:

```sh
Rscript data-raw/llm/merge_ledger.R settle data-raw/llm/out/review_<batch_id>.csv
Rscript -e 'source("data-raw/build_and_save_data.R")'
```

If the review leads to a rule change instead, change the vignette, rebuild, and export and
compare again: `settle` takes `rules_categories` as they were at export. Neither command
changes a row already in the ledger, and a run that fails writes nothing.

The model is `claude-opus-5-5` at effort `medium`. Its answers are not deterministic. We use them only to feed the review process.

# Second reader for the charge categories

Not part of the package build. `classify.py` gives each charge text to Claude (Message Batches
API) with `instructions.md`, the category rules in prose, and compares its answers with the
categories the vignette's rules give. Texts where the two disagree, or where either gives only
the fallback or nothing, are the ones to review by hand before they go into the ledger
(`inst/extdata/charge_category_ledger.csv`).

The model gets the agency's name and the charge text, never the rules' answer. The charge texts
are public (OAG publishes them, and so does this package), but some name officers.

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
`texts.csv` and `out/` are not committed.

The model is `claude-opus-5-5` at effort `medium`. Its answers are not deterministic: they only
feed the review, never the build.

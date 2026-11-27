# Add reviewed charge texts to the ledger, inst/extdata/charge_category_ledger.csv, after a batch
# of new texts has been read by the LLM (see data-raw/llm/README.md, "New charge texts").
# Run from the package root:
#
#   Rscript data-raw/llm/merge_ledger.R agree <batch_id>
#   Rscript data-raw/llm/merge_ledger.R settle data-raw/llm/out/review_<batch_id>.csv
#
# agree:  reads out/texts_<batch_id>.csv (what was sent) and out/llm_<batch_id>.csv (from fetch).
#         Each text where the rules and the LLM give the same categories enters the ledger as a
#         `rules` row; this includes agreement on the fallback only, or on no category, and
#         those are listed. Every other text (a disagreement, or no answer) goes to
#         out/review_<batch_id>.csv, for the reviewer.
# settle: reads the filled-in review file and adds its rows to the ledger. For each row the
#         reviewer sets `decision`: `rules` (the rules' categories), `llm` (the LLM's), or
#         `manual` (the `categories` column, separated by "; "). An answer that differs from the
#         rules' becomes a `manual` row and needs a `note` saying why.
#
# Options: --ledger=PATH (default inst/extdata/charge_category_ledger.csv) and --out=DIR (default
# data-raw/llm/out). Neither command changes a row already in the ledger: a text that is already
# there stops the run. Rebuild (data-raw/build_and_save_data.R) afterwards: the build stops if a
# `rules` row no longer matches the rules.

suppressPackageStartupMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default) {
  hit <- grep(paste0("^--", name, "="), args, value = TRUE)
  if (length(hit)) sub(paste0("^--", name, "="), "", hit[1]) else default
}
pos <- grep("^--", args, value = TRUE, invert = TRUE)
if (length(pos) != 2 || !pos[1] %in% c("agree", "settle")) {
  stop("usage: merge_ledger.R agree <batch_id> | settle <review csv> [--ledger=PATH] [--out=DIR]")
}
ledger_path <- opt("ledger", "inst/extdata/charge_category_ledger.csv")
out_dir <- opt("out", "data-raw/llm/out")

show <- function(x) print(tibble::as_tibble(x), n = Inf, width = 120)

read_chr <- function(path) {
  read.csv(path, colClasses = "character", na.strings = character(0), check.names = FALSE)
}

load("data/discipline_charge_category.rda")
category_levels <- levels(discipline_charge_category$charge_category)
fallback <- "General misconduct (unspecified)"

# "; "-separated categories -> the same, checked and in level order ("" stays "").
level_order <- function(x, what) {
  vapply(strsplit(x, "; ", fixed = TRUE), function(v) {
    v <- trimws(v[v != ""])
    bad <- setdiff(v, category_levels)
    if (length(bad)) stop(what, ": not a category: ", paste(bad, collapse = ", "))
    paste(unique(v[order(match(v, category_levels))]), collapse = "; ")
  }, "")
}

ledger <- read_chr(ledger_path)
stopifnot(identical(names(ledger), c("agency_id", "sustained_charges", "categories", "source", "note")))

check_not_in_ledger <- function(rows) {
  dup <- semi_join(rows, ledger, by = c("agency_id", "sustained_charges"))
  if (nrow(dup)) {
    show(select(dup, agency_id, sustained_charges))
    stop(nrow(dup), " of these texts are already in the ledger (export with --new, or merged twice?)")
  }
}

write_ledger <- function(new_rows) {
  stopifnot(
    !anyDuplicated(new_rows[c("agency_id", "sustained_charges")]),
    all(new_rows$source %in% c("rules", "manual")),
    all(new_rows$note[new_rows$source == "manual"] != "")
  )
  out <- bind_rows(ledger, select(new_rows, all_of(names(ledger)))) |>
    arrange(agency_id, sustained_charges)
  write.csv(out, ledger_path, row.names = FALSE)
  message(nrow(new_rows), " rows added to ", ledger_path, " (now ", nrow(out), "; ",
          paste(names(table(out$source)), table(out$source), collapse = ", "), ")")
}

if (pos[1] == "agree") {
  batch <- pos[2]
  texts <- read_chr(file.path(out_dir, paste0("texts_", batch, ".csv")))
  llm <- read_chr(file.path(out_dir, paste0("llm_", batch, ".csv")))
  stopifnot(setequal(texts$id, llm$id), !anyDuplicated(texts$id))
  check_not_in_ledger(texts)

  both <- inner_join(texts, select(llm, id, result, stop_reason, llm_categories, llm_note = note),
                     by = "id") |>
    mutate(
      rules_categories = level_order(rules_categories, "rules_categories"),
      llm_categories = level_order(llm_categories, "llm_categories"),
      answered = result == "succeeded" & stop_reason == "end_turn",
      agree = answered & rules_categories == llm_categories
    )

  agreed <- filter(both, agree)
  weak <- filter(agreed, rules_categories %in% c("", fallback))
  if (nrow(weak)) {
    message(nrow(weak), " of the agreed texts have only the fallback or no category (worth a look):")
    show(select(weak, id, agency_id, categories = rules_categories, sustained_charges))
  }

  review <- filter(both, !agree) |>
    transmute(id, agency_id, agency_name, sustained_charges, rules_categories, llm_categories,
              llm_note = if_else(answered, llm_note, paste0("(no answer: ", result, " ", stop_reason, ")")),
              decision = "", categories = "", note = "")
  review_path <- file.path(out_dir, paste0("review_", batch, ".csv"))
  if (nrow(review)) {
    if (file.exists(review_path)) stop(review_path, " already exists: it may hold review work")
    write.csv(review, review_path, row.names = FALSE)
  }

  write_ledger(transmute(agreed, agency_id, sustained_charges, categories = rules_categories,
                         source = "rules", note = ""))
  message(nrow(review), " texts to review", if (nrow(review)) paste0(": ", review_path) else "")
}

if (pos[1] == "settle") {
  review <- read_chr(pos[2])
  stopifnot(all(c("agency_id", "sustained_charges", "rules_categories", "llm_categories",
                  "decision", "categories", "note") %in% names(review)))
  undecided <- filter(review, !decision %in% c("rules", "llm", "manual"))
  if (nrow(undecided)) {
    show(select(undecided, any_of("id"), agency_id, decision, sustained_charges))
    stop(nrow(undecided), " rows have no decision (rules, llm or manual)")
  }
  check_not_in_ledger(review)

  settled <- review |>
    mutate(
      rules_categories = level_order(rules_categories, "rules_categories"),
      answer = case_when(
        decision == "rules" ~ rules_categories,
        decision == "llm" ~ level_order(llm_categories, "llm_categories"),
        .default = level_order(categories, "categories")
      ),
      source = if_else(answer == rules_categories, "rules", "manual"),
      note = if_else(source == "rules", "", trimws(note))
    )
  no_note <- filter(settled, source == "manual", note == "")
  if (nrow(no_note)) {
    show(select(no_note, any_of("id"), agency_id, answer, sustained_charges))
    stop(nrow(no_note), " rows differ from the rules and have no note")
  }
  write_ledger(transmute(settled, agency_id, sustained_charges, categories = answer, source, note))
}

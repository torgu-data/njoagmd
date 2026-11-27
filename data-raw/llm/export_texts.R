# Write data-raw/llm/texts.csv: each distinct (agency, charge text) in discipline, with the
# agency's name and the build's categories for it (rules_categories: the rules' answer for a text
# not yet in the ledger, the ledger's for a reviewed one). Run from the package root after
# data-raw/build_and_save_data.R. classify.py sends only the agency name and the text to the
# model; rules_categories is kept for the comparison.
#
#   Rscript data-raw/llm/export_texts.R          # every text
#   Rscript data-raw/llm/export_texts.R --new    # only the texts not yet in the ledger
#
# Options: --ledger=PATH (default inst/extdata/charge_category_ledger.csv, used with --new) and
# --out=PATH (default data-raw/llm/texts.csv). Ids number the texts written, so they differ
# between exports: classify.py keeps a copy of what it sends as out/texts_<batch_id>.csv.

suppressPackageStartupMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default) {
  hit <- grep(paste0("^--", name, "="), args, value = TRUE)
  if (length(hit)) sub(paste0("^--", name, "="), "", hit[1]) else default
}
only_new <- "--new" %in% args
ledger_path <- opt("ledger", "inst/extdata/charge_category_ledger.csv")
out_path <- opt("out", "data-raw/llm/texts.csv")

load("data/discipline.rda")
load("data/discipline_charge_category.rda")

rules <- discipline_charge_category |>
  summarize(rules_categories = paste(charge_category, collapse = "; "), .by = source_row)

texts <- discipline |>
  filter(!is.na(sustained_charges)) |>
  left_join(rules, by = "source_row") |>
  mutate(rules_categories = coalesce(rules_categories, "")) |>
  summarize(
    year = min(year),
    rules_categories = first(rules_categories),
    n_rules = n_distinct(rules_categories),
    .by = c(agency_id, sustained_charges)
  )
stopifnot(all(texts$n_rules == 1))
if (only_new) {
  ledger <- read.csv(ledger_path, colClasses = "character", na.strings = character(0))
  texts <- anti_join(texts, ledger, by = c("agency_id", "sustained_charges"))
  if (!nrow(texts)) stop("every charge text is already in the ledger: nothing to export")
}

names_by_year <- bind_rows(lapply(sort(unique(texts$year)), function(y) {
  njlea::get_agencies(y) |> transmute(agency_id, year = y, agency_name)
}))
texts <- texts |>
  left_join(names_by_year, by = c("agency_id", "year")) |>
  arrange(agency_id, sustained_charges) |>
  mutate(id = sprintf("t%04d", row_number())) |>
  select(id, agency_id, agency_name, sustained_charges, rules_categories)
stopifnot(!anyNA(texts$agency_name))

write.csv(texts, out_path, row.names = FALSE)
message(nrow(texts), if (only_new) " new" else "", " texts written to ", out_path)

# Write data-raw/llm/texts.csv: each distinct (agency, charge text) in discipline, with the
# agency's name and the categories the rules give it. Run from the package root after
# data-raw/build_and_save_data.R. classify.py sends only the agency name and the text to the
# model; the rules' categories are kept for the comparison.

library(dplyr)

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

names_by_year <- bind_rows(lapply(sort(unique(texts$year)), function(y) {
  njlea::get_agencies(y) |> transmute(agency_id, year = y, agency_name)
}))
texts <- texts |>
  left_join(names_by_year, by = c("agency_id", "year")) |>
  arrange(agency_id, sustained_charges) |>
  mutate(id = sprintf("t%04d", row_number())) |>
  select(id, agency_id, agency_name, sustained_charges, rules_categories)
stopifnot(!anyNA(texts$agency_name))

write.csv(texts, "data-raw/llm/texts.csv", row.names = FALSE)
message(nrow(texts), " texts written to data-raw/llm/texts.csv")

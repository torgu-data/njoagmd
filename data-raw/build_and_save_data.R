# Rebuild data/discipline.rda, data/discipline_njac_cause.rda and
# data/discipline_charge_category.rda. Run from the package root.
#
# The vignette is the build script: this extracts its code into data-raw/build_data.R
# (generated: never edit it), runs it, and saves the result. The vignette reads the installed
# package's major_discipline_raw, so after changing that table (data-raw/major_discipline_raw.R),
# reinstall first: devtools::install(upgrade = FALSE).
#
# It also keeps data-raw/charge_category_ledger.csv: see below.

knitr::purl("vignettes/data_cleaning_workbook.Rmd", "data-raw/build_data.R", quiet = TRUE)
source("data-raw/build_data.R")

# The ledger of reviewed charge texts: each agency's charge text and the categories it was given
# when it was reviewed. A rebuild that gives a reviewed text different categories stops here.
# After a deliberate change to the category rules, review the differences printed, then rerun
# with update_ledger <- TRUE. Texts not yet in the ledger are listed and added.
ledger_file <- "data-raw/charge_category_ledger.csv"
if (!exists("update_ledger")) update_ledger <- FALSE
ledger <- discipline |>
  filter(!is.na(sustained_charges)) |>
  left_join(
    discipline_charge_category |>
      summarize(categories = paste(charge_category, collapse = "; "), .by = source_row),
    by = "source_row"
  ) |>
  distinct(agency_id, sustained_charges, categories = coalesce(categories, "")) |>
  arrange(agency_id, sustained_charges)
stopifnot(!anyDuplicated(ledger[c("agency_id", "sustained_charges")]))
if (file.exists(ledger_file)) {
  reviewed <- read.csv(ledger_file, colClasses = "character", na.strings = character(0))
  both <- inner_join(ledger, reviewed, by = c("agency_id", "sustained_charges"),
                     suffix = c("", "_reviewed"))
  changed <- filter(both, categories != categories_reviewed)
  new_texts <- anti_join(ledger, reviewed, by = c("agency_id", "sustained_charges"))
  if (nrow(new_texts)) {
    message(nrow(new_texts), " charge texts are not in the ledger yet:")
    print(count(new_texts, categories, sort = TRUE), n = Inf)
  }
  if (nrow(changed) && !update_ledger) {
    print(select(changed, agency_id, sustained_charges, categories_reviewed, categories), n = Inf)
    stop(nrow(changed), " reviewed charge texts have different categories; see above")
  }
  ledger <- bind_rows(
    ledger,
    anti_join(reviewed, ledger, by = c("agency_id", "sustained_charges"))
  ) |>
    arrange(agency_id, sustained_charges)
}
write.csv(ledger, ledger_file, row.names = FALSE)

usethis::use_data(discipline, discipline_njac_cause, discipline_charge_category, overwrite = TRUE)

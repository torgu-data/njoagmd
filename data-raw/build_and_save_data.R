# Rebuild data/discipline.rda, data/discipline_njac_cause.rda and
# data/discipline_charge_category.rda. Run from the package root.
#
# The vignette is the build script: this extracts its code into data-raw/build_data.R
# (generated: never edit it), runs it, and saves the result. The vignette reads the installed
# package's major_discipline_raw, so after changing that table (data-raw/major_discipline_raw.R),
# reinstall first: devtools::install(upgrade = FALSE).
#
# It also writes back the reviewed ledger, inst/extdata/charge_category_ledger.csv: see below.

knitr::purl("vignettes/data_cleaning_workbook.Rmd", "data-raw/build_data.R", quiet = TRUE)
source("data-raw/build_data.R")

# The reviewed ledger of charge categories (inst/extdata/charge_category_ledger.csv) is applied by
# the vignette (section "The reviewed ledger"): a rebuild that gives a reviewed `rules` text
# different categories stops there. After a deliberate change to the category rules, review the
# differences printed, then rerun with update_ledger <- TRUE: the vignette takes the rules' answer
# for those rows and this writes the ledger back. Manual rows are never changed, and new texts are
# not added here: they enter the ledger after review (data-raw/llm/).
write.csv(charge_category_ledger, "inst/extdata/charge_category_ledger.csv", row.names = FALSE)

usethis::use_data(discipline, discipline_njac_cause, discipline_charge_category, overwrite = TRUE)

# Rebuild data/discipline.rda and data/discipline_njac_cause.rda. Run from the package root.
#
# The vignette is the build script: this extracts its code into data-raw/build_data.R
# (generated: never edit it), runs it, and saves the result. The vignette reads the installed
# package's major_discipline_raw, so after changing that table (data-raw/major_discipline_raw.R),
# reinstall first: devtools::install(upgrade = FALSE).

knitr::purl("vignettes/data_cleaning_workbook.Rmd", "data-raw/build_data.R", quiet = TRUE)
source("data-raw/build_data.R")

usethis::use_data(discipline, discipline_njac_cause, overwrite = TRUE)

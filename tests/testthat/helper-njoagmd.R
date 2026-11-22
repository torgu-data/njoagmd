# Datasets are lazy-loaded, not exported, so they are reached through data().
md_data <- function(name) {
  e <- new.env(parent = emptyenv())
  utils::data(list = name, package = "njoagmd", envir = e)
  get(name, envir = e)
}

all_tables <- c(
  "discipline", "discipline_njac_cause", "discipline_charge_category", "major_discipline_raw"
)

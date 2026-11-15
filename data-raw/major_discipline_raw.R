# Build data/major_discipline_raw.rda from the source xlsx. Run from the package root.
#
# The xlsx is build-time input only: it is gitignored, and data-raw/ is .Rbuildignore'd, so it
# doesn't ship. Get it with data-raw/download_source.R. The raw table keeps every cell exactly as
# in the file, as text (decision T6): no trimming, no type guessing, no cleaning. All cleaning
# happens in vignettes/data_cleaning_workbook.Rmd, which starts from this table.

source_file <- "data-raw/Major_Discipline_Data_2020-2025.xlsx"

source_sheet <- readxl::excel_sheets(source_file)
stopifnot(identical(source_sheet, "Major Discipline Data"))

major_discipline_raw <- readxl::read_excel(
  source_file,
  sheet = "Major Discipline Data",
  col_types = "text",
  trim_ws = FALSE,
  .name_repair = "minimal"
)
major_discipline_raw <- tibble::add_column(
  major_discipline_raw,
  source_row = seq_len(nrow(major_discipline_raw)),
  .before = 1
)

usethis::use_data(major_discipline_raw, overwrite = TRUE)

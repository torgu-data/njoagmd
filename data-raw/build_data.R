## ----include = FALSE----------------------------------------------------------
knitr::opts_chunk$set(collapse = TRUE, comment = "#>")


## ----setup, message = FALSE---------------------------------------------------
library(dplyr)
library(stringr)


## -----------------------------------------------------------------------------
raw <- njoagmd::major_discipline_raw
dim(raw)


## -----------------------------------------------------------------------------
raw_names <- c(
  "source_row",
  "Year", "County", "Agency", "Rank", "First Name", "Last Name",
  "Terminated", "Demoted", "Suspended", "# Days Suspended",
  "Resigned, retired, transferred, or separated while IA Pending",
  "Specify other sanction type, if applicable",
  "Sustained charge(s) -- 2021 and later",
  "Description"
)
stopifnot(identical(names(raw), raw_names))
source_cols <- raw_names[-1]
stopifnot(identical(raw$source_row, seq_len(nrow(raw))))


## -----------------------------------------------------------------------------
stopifnot(
  all(str_detect(raw$Year, "^20[0-9]{2}$")),
  !anyNA(raw$County), !anyNA(raw$Agency), !anyNA(raw$Rank),
  !anyNA(raw$`First Name`), !anyNA(raw$`Last Name`), !anyNA(raw$Description)
)


## -----------------------------------------------------------------------------
yes_no_cols <- c(
  "Terminated", "Demoted", "Suspended",
  "Resigned, retired, transferred, or separated while IA Pending"
)
for (col in yes_no_cols) {
  stopifnot(all(raw[[col]] %in% c("Yes", "No", NA)))
}
stopifnot(all(
  is.na(raw$`# Days Suspended`) | str_detect(raw$`# Days Suspended`, "^[0-9]+$")
))

other_sanction_levels <- c(
  "Job forfeiture pursuant to N.J.S.A. 2C:51-2(d).",
  "Loss of time",
  "Monetary fine or loss of pay",
  "Oral reprimand or performance notice",
  "Training, coaching, or counseling",
  "Written reprimand or written warning"
)
stopifnot(all(
  raw$`Specify other sanction type, if applicable` %in%
    c(other_sanction_levels, "Training coaching or counseling", "NA", NA)
))


## -----------------------------------------------------------------------------
year <- as.integer(raw$Year)
stopifnot(
  all(is.na(raw$`Sustained charge(s) -- 2021 and later`[year == 2020])),
  all(is.na(raw$`Resigned, retired, transferred, or separated while IA Pending`[year <= 2022])),
  all(is.na(raw$`Specify other sanction type, if applicable`[year <= 2022]))
)


## -----------------------------------------------------------------------------
md <- raw |>
  mutate(
    year = as.integer(Year),
    agency_id = njlea::resolve_agency(
      "njoag-major-discipline", County, Agency,
      year = year, strict = TRUE
    )
  )
stopifnot(!anyNA(md$agency_id))


## -----------------------------------------------------------------------------
clean_text <- function(x) {
  x <- str_replace_all(x, "\r\n?", "\n")
  x <- str_replace_all(x, "[\t ]", " ")
  x <- str_replace_all(x, fixed("€™"), "’")
  vapply(x, function(s) {
    if (is.na(s)) {
      return(NA_character_)
    }
    lines <- str_squish(str_split_1(s, "\n"))
    paste(lines[lines != ""], collapse = "\n")
  }, character(1), USE.NAMES = FALSE)
}


## -----------------------------------------------------------------------------
md <- md |> mutate(officer_rank = str_trim(Rank))


## -----------------------------------------------------------------------------
md <- md |>
  mutate(
    officer_first_name = str_squish(`First Name`),
    officer_last_name = str_squish(`Last Name`)
  )
stopifnot(all(md$officer_first_name != ""), all(md$officer_last_name != ""))


## -----------------------------------------------------------------------------
yes_no <- function(x) {
  stopifnot(all(x %in% c("Yes", "No", NA)))
  x == "Yes"
}
md <- md |>
  mutate(
    terminated = yes_no(Terminated),
    demoted = yes_no(Demoted),
    suspended = yes_no(Suspended),
    separated_ia_pending =
      yes_no(`Resigned, retired, transferred, or separated while IA Pending`)
  )




## -----------------------------------------------------------------------------
md <- md |> mutate(days_suspended = as.integer(`# Days Suspended`))
stopifnot(all(md$days_suspended >= 0, na.rm = TRUE))


## -----------------------------------------------------------------------------
md <- md |>
  mutate(
    other_sanction = `Specify other sanction type, if applicable`,
    other_sanction = case_when(
      other_sanction == "Training coaching or counseling" ~ "Training, coaching, or counseling",
      other_sanction == "NA" ~ NA_character_,
      .default = other_sanction
    ),
    other_sanction = factor(other_sanction, levels = other_sanction_levels)
  )
stopifnot(identical(
  is.na(md$other_sanction),
  md$`Specify other sanction type, if applicable` %in% c("NA", NA)
))


## -----------------------------------------------------------------------------
md <- md |>
  mutate(
    sustained_charges = clean_text(`Sustained charge(s) -- 2021 and later`),
    sustained_charges = if_else(
      sustained_charges %in% c("Not provided", "N/A"), NA_character_, sustained_charges
    )
  )


## -----------------------------------------------------------------------------
dash_spaced <- str_count(md$Description, "(?<=\\w)--(?=\\w)") >= 3
md |>
  filter(dash_spaced) |>
  count(year, agency_id)
stopifnot(
  sum(dash_spaced) == 4,
  all(md$year[dash_spaced] == 2020),
  all(md$agency_id[dash_spaced] == "NJLEA0529")
)
md <- md |>
  mutate(
    description = if_else(dash_spaced, str_replace_all(Description, fixed("--"), " "), Description),
    description = clean_text(description)
  )


## -----------------------------------------------------------------------------
md <- md |> mutate(duplicate_row = duplicated(raw[source_cols]))
md |>
  filter(duplicate_row) |>
  count(year)
stopifnot(
  sum(md$duplicate_row) == 10,
  !any(duplicated(raw[source_cols]) & duplicated(raw[source_cols], fromLast = TRUE))
)


## -----------------------------------------------------------------------------
group_cols <- c("year", "County", "Agency", "First Name", "Last Name")
same_cols <- c(
  "Description", "Terminated", "Demoted", "Suspended",
  "Resigned, retired, transferred, or separated while IA Pending",
  "Specify other sanction type, if applicable"
)
md <- md |>
  group_by(across(all_of(group_cols))) |>
  mutate(
    charge_per_row = n() > 1 &
      all(vapply(across(all_of(same_cols)), n_distinct, integer(1)) == 1) &
      !anyNA(sustained_charges) &
      n_distinct(sustained_charges) == n() &
      sum(days_suspended > 0, na.rm = TRUE) <= 1,
    group_first_row = min(source_row)
  ) |>
  ungroup()


## -----------------------------------------------------------------------------
merged <- md |> filter(charge_per_row)
merged |>
  distinct(year, agency_id, group_first_row, .keep_all = FALSE) |>
  count(year, agency_id)
stopifnot(
  nrow(merged) == 18,
  n_distinct(merged$group_first_row) == 7,
  identical(
    merged |> distinct(year, agency_id, group_first_row) |> count(year, agency_id) |>
      as.data.frame(),
    data.frame(year = c(2021L, 2024L), agency_id = c("NJLEA0237", "NJLEA0529"), n = c(6L, 1L))
  ),
  !any(merged$duplicate_row)
)


## -----------------------------------------------------------------------------
merged_rows <- merged |>
  group_by(group_first_row) |>
  arrange(source_row, .by_group = TRUE) |>
  summarize(
    sustained_charges = paste(sustained_charges, collapse = "; "),
    days_suspended = if (all(is.na(days_suspended))) NA_integer_ else
      max(days_suspended, na.rm = TRUE),
    .groups = "drop"
  ) |>
  rename(source_row = group_first_row)

discipline_cols <- c(
  "source_row", "year", "agency_id", "officer_rank",
  "officer_first_name", "officer_last_name",
  "terminated", "demoted", "suspended", "days_suspended", "separated_ia_pending",
  "other_sanction", "sustained_charges", "description", "duplicate_row"
)
discipline <- md |>
  filter(!charge_per_row | source_row == group_first_row) |>
  rows_update(merged_rows, by = "source_row") |>
  select(all_of(discipline_cols)) |>
  arrange(source_row)


## -----------------------------------------------------------------------------
stopifnot(
  nrow(discipline) == nrow(raw) - (nrow(merged) - n_distinct(merged$group_first_row)),
  !anyDuplicated(discipline$source_row),
  all(discipline$source_row %in% raw$source_row),
  identical(names(discipline), discipline_cols)
)


## -----------------------------------------------------------------------------
njlea::check_agency_years(discipline$agency_id, discipline$year)


## -----------------------------------------------------------------------------
md_agencies <- njlea::agency_alias |>
  filter(source == "njoag-major-discipline") |>
  distinct(agency_id)
stopifnot(all(md_agencies$agency_id %in% discipline$agency_id))


## -----------------------------------------------------------------------------
for (col in c("sustained_charges", "description")) {
  stopifnot(!any(str_detect(discipline[[col]], "[\r\t ]|  |€™"), na.rm = TRUE))
}


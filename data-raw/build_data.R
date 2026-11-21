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


## -----------------------------------------------------------------------------
njac_causes <- tribble(
  ~njac_number, ~label,
  1L, "Incompetency, inefficiency or failure to perform duties",
  2L, "Insubordination",
  3L, "Inability to perform duties",
  4L, "Chronic or excessive absenteeism or lateness",
  5L, "Conviction of a crime",
  6L, "Conduct unbecoming a public employee",
  7L, "Neglect of duty",
  8L, "Misuse of public property, including motor vehicles",
  9L, "Discrimination that affects equal employment opportunity, including sexual harassment",
  10L, "Violation of federal drug and alcohol rules for commercial motor vehicle operators",
  11L, "Violation of New Jersey residency requirements",
  12L, "Other sufficient cause"
)


## -----------------------------------------------------------------------------
agree_key <- c(
  "incompeten|incompetancy|inefficien|ineffiency|failure to (perform|preform|perfom)",
  "insubordinat",
  "(in)?abilit(y|ies) to perf",
  "chronic|absenteeism|lateness|attendance",
  "conviction",
  "conduct unbecom|unbecoming conduct|conducting unbecoming",
  "neglect",
  "misuse",
  "discriminat|harass",
  "violation of federal|federal regulations|drug|alcohol",
  "residen(cy|ce)",
  "other suff?ic?i?e?n?t|sufficient cause"
)
name_key <- c(
  "incompeten(cy|ce)|incompetancy|failure to perform",
  "insubordination",
  "(in)?ability to perform duties",
  "chronic or excessive absenteeism",
  "conviction of a crime",
  "conduct unbecoming|conducting unbecoming",
  "neglect of duty",
  "misuse of public property",
  "discrimination that (affects|effects)",
  "violation of federal regulations",
  "violation of new jersey residency",
  "other sufficient"
)
wording <- c(
  paste0(
    "(incompeten(cey|cy|ce|t)|incompetancy)( ?,)?( or)? (ineff?i?ci?en(cy|t)|ineffiency)( ?,)?( or)?",
    "( failure to (perform|preform|perfom)( his| her| their)? dut(y|ies))?",
    "|failure to (perform|preform|perfom)( his| her| their)? dut(y|ies)",
    "|(inefficiency|ineffiency) or incompeten(cy|ce)|incompeten(cy|ce)|incompetancy"
  ),
  "insubordination",
  "(in)?abilit(y|ies) to perfo?r?m( his| her| their)? dut(y|ies)",
  paste0(
    "chronic (or |and )?excessive absenteeism( (or|and) lateness)?",
    "|chronic (absenteeism|lateness)( or (absenteeism|lateness))?|excessive absenteeism",
    "|attendance|absenteeism"
  ),
  "conviction of a crime",
  paste0(
    "conduct unbecom(ing|mig)( of)?( an?| and)?( (public|publice))? (employee|emloyee|employe)",
    "|conducting unbecoming( a public employee)?|conduct unbecom(ing|mig)|unbecoming conduct"
  ),
  "neglect( of)? duty",
  "misuse of public property(,? (including|include|includiing) motor vehicles)?",
  paste0(
    "discrimination that (affects|effects) equal employment opportunity",
    "( \\(as defined in n\\.?j\\.?a\\.?c\\.? 4a: ?7-1\\.1\\))?",
    "(,? including (racial and )?sexual harassment)?"
  ),
  "violation of federal regulations concerning drug and alcohol use[a-z ,]*",
  "violation of new jersey residency requirements[a-z0-9 .,]*",
  "other suff?ic?i?e?n?t?[- ]?(causes?)?"
)

anchor <- "(n\\.? ?j\\.? ?a\\.? ?c\\.? ?)?4-?a ?:? ?2 ?[-.] ?2 ?\\. ?3(?!\\d)"
after_anchor <- paste0(
  "^ ?[,:]? ?(\\( ?2?a ?\\)|a(?=[ (:,\\d]))? ?[:.,\\-–]? ?",
  "(general (caus?u?es?|casues)\\.?)? ?[:.,\\-–]? ?",
  "(an employee may be subject to discipline for:?)?"
)
separator <- "^[ ,;/&.:)\\-–]*((and|&) )?"
cause_number <- paste0(
  "^(\\(a\\) ?)?\\(?(\\d{1,2})\\)?(?![\\d])(?![.:]\\d) ?[.)\\-–:]* ?",
  "(general causes? ?[-–:]? ?)?((for|entitled) )?"
)
other_code <- "^(hrb|84-17|as amended|h-?r:? ?19\\.7|[a-e]\\.? ?\\d{1,2}[a-z]? ?[:\\-–.])"
# A number written before a cause's name, as in "6. Conduct unbecoming a public employee".
numbered_item <- paste0(
  "(?:^|[ ;,/])\\(?(\\d{1,2}) ?[.)]\\)?\\.? ?(", paste(agree_key, collapse = "|"), ")"
)

which_cause <- function(s, keys) {
  hit <- which(str_detect(s, paste0("^(", keys, ")")))
  if (length(hit)) hit[1] else NA_integer_
}
skip_wording <- function(s, k) {
  m <- str_extract(s, paste0("^(", wording[k], ")"))
  if (is.na(m)) m <- str_extract(s, paste0("^(", agree_key[k], ")"))
  substring(s, nchar(m) + 1)
}

# One citation's list. `seg` is the text after the citation, up to the next one. Returns the
# causes, any number whose name names a different cause, and the text after the list.
read_citation <- function(seg) {
  seg <- sub(after_anchor, "", seg, perl = TRUE)
  causes <- integer(0)
  disagree <- character(0)
  repeat {
    seg <- sub(separator, "", seg, perl = TRUE)
    if (!nchar(seg) || grepl(other_code, seg, perl = TRUE)) break
    m <- str_match(seg, cause_number)
    if (!is.na(m[1, 1])) {
      n <- as.integer(m[1, 3])
      if (n < 1 || n > 12) break
      seg <- substring(seg, nchar(m[1, 1]) + 1)
      k <- which_cause(seg, agree_key)
      if (!is.na(k)) {
        if (k != n) disagree <- c(disagree, paste(n, k))
        seg <- skip_wording(seg, k)
      }
      causes <- c(causes, n)
      next
    }
    name <- sub("^\\( ?(?=[a-z])", "", seg, perl = TRUE)
    k <- which_cause(name, name_key)
    if (is.na(k)) break
    causes <- c(causes, k)
    seg <- skip_wording(name, k)
  }
  list(causes = causes, disagree = disagree, rest = seg)
}


## -----------------------------------------------------------------------------
quirks <- tribble(
  ~agency_id,  ~pattern,                                                    ~replacement,
  "NJLEA0023", "\\b11(?= ?[–\\-.)]* ?other suff)",                          "12",
  "NJLEA0431", "2 ?\\. ?3 ?\\(a\\) ?\\d{1,2}\\.\\d",                        NA,
  "NJLEA0177", "(?<=\\(a\\):) ?[ivx]+\\. [a-z][a-z ]*?(?= \\(\\d{1,2}\\))", "",
  "NJLEA0529", "\\(60(?= conduct unbecoming)",                              "(6)",
  "NJLEA0539", "\\b8\\. ?(?=conduct unbecoming a public employee)",         ""
)

charges <- discipline |>
  filter(!is.na(sustained_charges)) |>
  transmute(source_row, agency_id, text = str_squish(str_to_lower(sustained_charges)))

quirk_hits <- vapply(quirks$pattern, \(p) str_detect(charges$text, regex(p)), logical(nrow(charges)))
quirks |> mutate(cells = colSums(quirk_hits)) |> select(agency_id, cells)
stopifnot(
  !any(quirk_hits & outer(charges$agency_id, quirks$agency_id, `!=`)),
  all(colSums(quirk_hits) > 0)
)
for (i in which(!is.na(quirks$replacement))) {
  at <- charges$agency_id == quirks$agency_id[i]
  charges$text[at] <- str_replace_all(charges$text[at], regex(quirks$pattern[i]), quirks$replacement[i])
}


## -----------------------------------------------------------------------------
numbered_accept <- c("NJLEA0539", "NJLEA0094")
numbered_ignore <- c(
  "NJLEA0529", "NJLEA0275", "NJLEA0335", "NJLEA0453", "NJLEA0447", "NJLEA0163"
)


## -----------------------------------------------------------------------------
read_charge <- function(s) {
  loc <- str_locate_all(s, regex(anchor))[[1]]
  out <- list(cited = integer(0), disagree = character(0), leftover = character(0),
              empty = 0L, numbered = integer(0), numbered_bad = character(0))
  uncited <- s
  if (nrow(loc)) {
    for (j in seq_len(nrow(loc))) {
      end <- if (j < nrow(loc)) loc[j + 1, 1] - 1 else nchar(s)
      r <- read_citation(substr(s, loc[j, 2] + 1, end))
      out$cited <- c(out$cited, r$causes)
      out$disagree <- c(out$disagree, r$disagree)
      out$empty <- out$empty + (length(r$causes) == 0)
      left <- str_match_all(paste0(" ", r$rest), numbered_item)[[1]]
      for (q in seq_len(nrow(left))) {
        if (identical(which_cause(left[q, 3], agree_key), as.integer(left[q, 2]))) {
          out$leftover <- c(out$leftover, left[q, 1])
        }
      }
    }
    uncited <- substr(s, 1, loc[1, 1] - 1)
  }
  m <- str_match_all(uncited, numbered_item)[[1]]
  for (q in seq_len(nrow(m))) {
    n <- as.integer(m[q, 2])
    out$numbered <- c(out$numbered, n)
    if (!identical(which_cause(m[q, 3], agree_key), n)) {
      out$numbered_bad <- c(out$numbered_bad, m[q, 1])
    }
  }
  out
}
parsed <- lapply(charges$text, read_charge)
field <- function(name) lapply(parsed, `[[`, name)
has_numbered <- lengths(field("numbered")) > 0
accept <- charges$agency_id %in% numbered_accept
stopifnot(
  all(lengths(field("disagree")) == 0),
  all(lengths(field("leftover")) == 0),
  all(charges$agency_id[has_numbered] %in% c(numbered_accept, numbered_ignore)),
  all(lengths(field("numbered_bad")[accept]) == 0)
)


## -----------------------------------------------------------------------------
charges |>
  mutate(empty = unlist(field("empty"))) |>
  filter(empty > 0) |>
  count(agency_id, wt = empty, name = "citations")
stopifnot(sum(unlist(field("empty"))) == 17)


## -----------------------------------------------------------------------------
causes <- Map(
  \(cited, numbered, accepted) sort(unique(c(cited, if (accepted) numbered))),
  field("cited"), field("numbered"), accept
)
discipline_njac_cause <- tibble(
  source_row = rep(charges$source_row, lengths(causes)),
  njac_number = unlist(causes)
)
residency <- str_detect(
  charges$text[match(discipline_njac_cause$source_row, charges$source_row)],
  "residen(cy|ce) req"
)
stopifnot(!any(discipline_njac_cause$njac_number == 11 & !residency))
discipline_njac_cause <- discipline_njac_cause |>
  mutate(njac_cause = factor(njac_causes$label[njac_number], levels = njac_causes$label)) |>
  select(source_row, njac_cause) |>
  arrange(source_row, njac_cause)


## -----------------------------------------------------------------------------
cause_counts <- discipline_njac_cause |> count(njac_cause, .drop = FALSE)
cause_counts
stopifnot(
  identical(cause_counts$n, c(79L, 16L, 35L, 92L, 0L, 253L, 109L, 7L, 1L, 0L, 0L, 415L)),
  !anyDuplicated(discipline_njac_cause),
  all(discipline_njac_cause$source_row %in% discipline$source_row)
)


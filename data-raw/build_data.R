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


## -----------------------------------------------------------------------------
category_levels <- c(
  "Abuse of authority",
  "Alcohol and drugs",
  "Attendance and leave",
  "Computers and confidential information",
  "Courtesy and conduct toward others",
  "Criminal conduct",
  "Domestic violence",
  "Equipment and property",
  "Failure to report",
  "Firearms and weapons",
  "Fitness for duty",
  "Harassment and discrimination",
  "Improper contact with inmates",
  "Insubordination and orders",
  "Neglect of duty and performance",
  "Off-duty conduct and outside employment",
  "Security and custody",
  "Sexual misconduct",
  "Training, certification and licensing",
  "Untruthfulness and falsification",
  "Use of force and physical abuse",
  "Vehicles and driving",
  "General misconduct (unspecified)"
)


## -----------------------------------------------------------------------------
cat_charges <- discipline |>
  filter(!is.na(sustained_charges)) |>
  transmute(source_row, agency_id, text = str_squish(str_to_lower(sustained_charges)))


## -----------------------------------------------------------------------------
cat_quirks <- tribble(
  ~agency_id,  ~pattern,                                          ~replacement,                     ~seen_at,
  "NJLEA0395", "^03:05\\.8$",                                     "3:5.8 truthfulness",             NA,
  "NJLEA0240", "3:4\\.3 - reports|reports \\[3:4\\.3\\]",            "3:4.3 falsification of records", "NJLEA0476",
  "NJLEA0529", "2c: ?39-4-50",                                    "39:4-50",                        NA,
  "NJLEA0529", "2c: ?(?=39 ?:)",                                  "",                               NA,
  "NJLEA0529", "2c: ?20-20-11",                                   "2c:20-11",                       NA,
  "NJLEA0529", "2c: ?29-11(?=f\\. shoplifting)",                  "2c:20-11",                       NA
)
for (i in seq_len(nrow(cat_quirks))) {
  at <- cat_charges$agency_id == cat_quirks$agency_id[i]
  seen <- cat_charges$agency_id %in% cat_quirks$seen_at[i]
  hit <- str_detect(cat_charges$text, regex(cat_quirks$pattern[i]))
  stopifnot(any(hit & at), !any(hit & !at & !seen))
  cat_charges$text[at] <- str_replace_all(
    cat_charges$text[at], regex(cat_quirks$pattern[i]), cat_quirks$replacement[i]
  )
}


## -----------------------------------------------------------------------------
jjc <- cat_charges$agency_id == "NJLEA0539"
stopifnot(any(str_detect(cat_charges$text[jjc], "19\\.7")))
cat_charges$text[jjc] <- str_replace_all(
  cat_charges$text[jjc], "\\b([a-e])\\.? ?(\\d{1,2})\\b", "hr197\\1\\2"
)


## -----------------------------------------------------------------------------
alt <- function(...) paste(c(...), collapse = "|")
shared_mask <- alt(
  paste0(
    "(danger|injur\\w*|damage)( and/or| or|/)? ?(danger|injur\\w*|damage)? to ",
    "(persons?|people|others)( (and|or|and/or|/) ?(damage to )?(the )?property)?"
  ),
  "(result(ing|s)?|resulted) in [^.;]{0,40}?(damage to )?property",
  "(on|of) state property( or in state vehicles)?",
  "includ\\w* motor vehicles?"
)
cat_text <- str_replace_all(cat_charges$text, fixed("\u2019"), "'")
cat_text <- str_replace_all(cat_text, regex(shared_mask), " ")


## -----------------------------------------------------------------------------
topic <- function(category, include, mask = NULL) {
  tibble(category = category, include = alt(include), mask = if (is.null(mask)) NA else alt(mask))
}
inmate <- "(an? )?(inmate|incarcerated|resident|parolee|offender|prisoner|youth|juvenile|detainee)"
topics <- bind_rows(
  topic("Abuse of authority", c(
    "abuse (or misuse )?of (his |her |their )?(authority|position|power|office)",
    "misuse of (his |her |their )?(authority|position|office)", "\\be2\\b",
    "use of (his |her |their |one'?s )?(official )?position", "color of (law|office)",
    "deprivation of (civil )?rights", "gratuit", "\\bgifts?\\b", "(private|personal) gain",
    "compromis\\w* (criminal|traffic)", "compromis\\w* (an? |the )?investigation",
    "(improper|illegal|unlawful) search", "search and seizure", "official misconduct", "brib",
    "position to intimidate", "(unlawful|improper) orders?",
    "unjustified (motor vehicle|mv|traffic) stops?"
  )),
  topic("Alcohol and drugs", c(
    "alcohol", "intoxica", "drunk", "\\bdwi\\b", "\\bdui\\b", "under the influence", "liquor",
    "breath(alyzer)? (test|sample)", "blood (test|sample)", "chemical test", "open container",
    "\\bdrugs?\\b", "narcotic", "controlled (dangerous )?substance", "\\bcds\\b", "marijuana",
    "cannabis", "cocaine", "heroin", "paraphernalia", "prescription", "substance abuse",
    "\\bbeverages?\\b", "\\bbeer\\b", "use,? possession,? or sale of any", "(substance|drug) testing",
    "drinking", "\\bintox"
  )),
  topic("Attendance and leave", c(
    "attendance", "absen(t|ce|ces|teeism)", "\\bawol\\b", "\\bsick", "tard(y|iness)", "lateness",
    "\\blate\\b", "job abandonment", "abandon\\w* (of )?(the |his |her )?(job|position|employment)",
    "resign\\w* (not in good standing|without)", "leave of absence", "\\bleave\\b", "overtime",
    "time ?clock", "report(ing)? (late|for duty|to duty|to work)",
    "fail\\w* to report (for|to) (duty|work)", "call(ing)?[- ]?(out|off)", "\\bfmla\\b",
    "failure to return", "proof of illness", "illness", "malinger", "punctual", "puncual",
    "convalescen", "absens"
  ), mask = c("employment,? application,? attendance", "leaving the scene")),
  topic("Computers and confidential information", c(
    "computer", "database", "\\bcjis\\b", "\\bncic\\b", "\\bscic\\b",
    "\\bmvc (records|inquir|database|system|look)", "e-?mail", "\\binternet\\b",
    "electronic (device|communication|mail|equipment)", "cell(ular)? ?(tele)?phones?",
    "\\bphones?\\b", "telephones?", "confidential", "disclos", "dissemin", "divulg",
    "release of (information|records)", "public statement", "publicity", "\\bmedia\\b",
    "facebook", "instagram", "twitter", "infoshare", "records access", "electronic transmission",
    "recording devices?", "social network", "web ?page"
  ), mask = c(
    "phone while driving",
    "loss or careless control of keys, pagers, beepers,? or cellular telephone",
    "possession of (a )?cell ?phone", "personal cell phones", "undisclosed",
    "divulge relevant information", "including the internet"
  )),
  topic("Courtesy and conduct toward others", c(
    "courte", "\\brespect", "demeanor",
    paste0(
      "conduct (toward|towards) (the |other |fellow )?(public|superior|subordinate|other|",
      "employee|citizen|member|co-?worker|law enforcement)"
    ),
    "unprofessional conduct (toward|towards)", "obscen", "profan", "\\bcurs(e|ing)\\b", "vulgar",
    "offensive language", "abusive language", "insulting", "disparag", "verbal(ly)? abus",
    "\\brude", "fighting", "creating a disturbance", "treatment of (the )?public",
    "criticism of (\\w+ )?(acts|orders)"
  ), mask = c(
    "disrespect,? or use of insulting or abusive language to (a )?supervisor",
    "with respect to", "in respect", "obscene (material|image|photo)"
  )),
  topic("Criminal conduct", c(
    "criminal", "\\bcrimes?\\b", "indict", "\\barrest(ed|s)?\\b", "convict", "\\b2c ?:",
    "\\bu\\.? ?s\\.? ?c\\.?\\b", "4a: ?2-2\\.7", "offen[cs]es?\\b", "disorderly (persons|conduct)",
    "\\btheft\\b", "\\bsteal", "\\bstole", "shoplift", "fraud", "forg(ery|ed)",
    "official misconduct", "terroristic", "endanger\\w* (the )?wel+fare", "\\bassault",
    "contempt", "stalking", "burglar", "robbery", "homicide", "manslaughter", "conspiracy",
    "brib", "extortion", "tampering with (physical )?evidence", "obstruct\\w* (the )?administration",
    "hindering", "endanger\\w* (an? )?injur\\w* victim"
  ), mask = c(
    "arrest(s)?,? (and|&) (detention|transport\\w*|processing)", "arrest procedures?",
    "in any arrest or investigation", "assisting criminals", "criminal element", "crime scene",
    "(criminal|traffic) (or|and) (criminal|traffic) cases", "assaulting or resisting authority",
    "(first|second|third|1st|2nd|3rd) offen[cs]e", "class [ivx0-9]+ offen[cs]e",
    "(dwi|dui) and related offen[cs]es", "report(ing)? (a |the )?theft",
    "compromis\\w* (\\w+ )?criminal (\\w+ )?cases?", "report(ing)? (of )?(a |the )?crimes?",
    "arrest violators", "conviction of (driving while intoxicated|driving under|dwi|dui)",
    "(dwi|dui) conviction"
  )),
  topic("Domestic violence",
    c("domestic (violence|dispute|incident|abuse)", "\\bdv\\b", "\\bd\\.v\\.", "restraining order",
      "\\b[tf]ro\\b"),
    mask = c("domestic violence investigations?", "dv rights", "dv victims?")
  ),
  topic("Equipment and property", c(
    "propert(y|ies)", "equipment", "\\bequip\\b", "\\bradios?\\b", "\\bkeys?\\b", "handcuff",
    "body[- ]?worn", "\\bbwc\\b", "\\bbwr\\b", "\\bmvr\\b", "in[- ]car (video|camera)",
    "mobile video", "uniform", "appearance", "grooming", "\\bbadge", "credentials", "\\bid card",
    "\\bnjsp id\\b", "\\bmace\\b", "pepper spray", "safeguard"
  ), mask = c(
    "safeguard\\W+(\\w+\\W+){0,3}(weapon|firearm|gun)", "safeguard\\W+(\\w+\\W+){0,2}(troop car|vehicle)",
    "(firearms?|weapons?) and related equipment", "radio calls?", "property evidence",
    "uniformed", "not in uniform",
    "in uniform", "uniform crime", "court appearance",
    "personal cell phones/employee personal property",
    "(private|personal|another'?s?|other'?s?|immovable|movable|stolen) property",
    "property of another", "bad reputation", "person[’']?s property"
  )),
  topic("Failure to report", c(
    "fail\\w* to (immediately |promptly |properly )?(report|notify|disclose|inform)",
    "report(ing)? requirements?", "report(ing|s)? (of )?off[- ]duty incidents?",
    "duty to (self-?)?report", "self-?report", "notification of",
    "report(ing)? (of )?police contact", "\\bd9\\b", "self[- ]report",
    "report(ing)? (of )?(a |the )?crimes?", "reporting (unusual )?incidents",
    "prompts? reports? of (sickness|illness|injur)", "report(ing)? (of )?violations",
    "immediate notice"
  ), mask = c("fail\\w* to report (for|to) (duty|work)", "notify (dispatch|communications)")),
  topic("Firearms and weapons", c(
    "firearm", "weapon", "\\bguns?\\b", "handgun", "pistol", "rifle", "shotgun", "ammunition",
    "\\bammo\\b", "holster", "discharg", "\\bd6c\\b", "conducted energy", "\\btasers?\\b", "\\bced\\b"
  ), mask = c(
    "discharg\\w* (from|of) (employment|duty|duties|service)", "honorabl\\w* discharg",
    "discharge (of )?(ones?|one's|his|her|their) dut"
  )),
  topic("Fitness for duty", c(
    "fit(ness)? for duty", "unfit", "incapacity to discharge", "mental or physical disability",
    "medical (policy|clearance|evaluation|examination)", "psychological (evaluation|exam)"
  )),
  topic("Harassment and discrimination", c(
    "discriminat", "retaliat", "hostile (work|working)? ?environment", "\\bbias", "\\beeo\\b",
    "equal employment", "differential treatment", "sexual harr?ass", "harr?ass\\w* in the workplace",
    "workplace harr?ass", "\\bracis", "\\bracial", "\\bethnic", "\\bslurs?\\b", "derogatory",
    "protected class"
  )),
  topic("Improper contact with inmates", c(
    "undue familiarity", "fraterniz",
    paste0(
      "(improper|unauthorized|inappropriate|prohibited|undue) (\\w+ ){0,2}",
      "(contact|relationship|association|communication|interaction)s? (with|between) ", inmate
    ),
    "\\bd4\\b", "staff[- ]youth", "financial transactions? with inmates"
  )),
  topic("Insubordination and orders", c(
    "insubordinat", "insub\\w*dinat", "disobe", "refus\\w* (to )?(obey|follow|comply|accept)",
    "refus\\w* (of )?(an? |a proper |proper |lawful |direct )?orders?",
    paste0(
      "fail\\w* to (obey|follow|comply with|carry out) (an? |the |a direct |direct |lawful |",
      "written |verbal |any |all )?(\\w+'?s? )?(orders?|directives?|instructions?|commands?)"
    ),
    "direct order", "carrying out an order", "\\bc9\\b", "\\bb6\\b", "chief'?s orders?",
    "orders? of (the |a )?(chief|sheriff|superior|supervisor)", "chain of command",
    "(?<!un)lawful orders?", "violation of orders\\b"
  ), mask = c(
    paste0(
      "obedience to (all )?(the )?laws?((,|,? and|,? &|/|;)? ?(ordinances?|rules|regulations|regs",
      "|(general |written |departmental )?orders|(written )?directives))*"
    ),
    "refus\\w* (to submit to|to take|to provide) (a |an )?(breath|blood|chemical|drug|urine)",
    "refus\\w* (or failure )?to work overtime"
  )),
  topic("Neglect of duty and performance", c(
    "neglect", "negelect", "supervis(ion|ory)", "negligen", "performance",
    "perform(ing)? (his |her |their |of )?dut", "incompeten", "ineffic", "failure to perform",
    "careless(ness)?(?! (driving|operation|control))", "serious mistake", "sleep", "loaf",
    "\\bidl(e|ing|eness)", "inattentive", "failure to supervise", "supervision of subordinates",
    "leav\\w* (the |his |her |their )?(assigned )?(post|work area|area|assignment)",
    "left (the |his |her |their )?(assigned )?(post|area|assignment)",
    "fail\\w* to (take|render) (the )?(appropriate |proper )?(police )?action",
    "rendering appropriate action",
    paste0(
      "fail\\w* to (patrol|investigate|conduct|respond|answer|complete|submit|follow up|collect|",
      "search|thoroughly|document|secure|monitor|observe|check|properly|prepare)"
    ),
    "improper(ly)? (handling|investigation|processing|inventory)", "incomplete",
    "reports? (and|&) bookings?", "probationary", "duty responsibilities",
    "patrol officer responsibilities", "general responsibilities", "responsibilities in general", "competen(ce|cy)",
    "work expectations", "judge?ment", "unsatisfactory (work|performance)",
    "domestic violence investigations?", "dv rights", "search procedures", "records accountab",
    "inattentiveness", "fail\\w* to supervise", "general duties",
    "(lieutenant|sergeant|captain|supervisor'?s?|officer'?s?) responsibilit",
    "responsibilit\\w* of (a |an |the )?(ranking |police |patrol |superior |commanding )?officers?",
    "duty responsibilit", "distract(er|or)s?", "availab\\w* (while|whi?te) on duty",
    "command of (the )?scene", "evidence (bag|handling|packaging|documentation|collection)",
    "(collection|preservation) (and preservation )?of evidence", "property evidence",
    "traffic enforcement", "stop procedures?", "call(ed)? in (an? )?(mv|motor vehicle) stop"
  ), mask = c(
    "loss or careless control", "abusive language to (a )?supervisor",
    "(in)?abilit(y|ies) to perform (his |her |their |of )?dut(y|ies)",
    "improper(ly)? handling of (a |the )?(firearm|weapon|gun|equipment)s?",
    "neglect of (a )?child(ren)?", "fail\\w* to complete (\\w+ )?training",
    "fail\\w* to conduct (him|her|them)sel(f|ves)", "unjustified (motor vehicle|mv|traffic) stops?"
  )),
  topic("Off-duty conduct and outside employment", c(
    "off[- ]?duty", "outside employment", "secondary employment", "extra[- ]?duty",
    "private business", "moonlight", "bad reputation", "criminal element",
    "questionable associations?", "\\bsocialization\\b", "association with",
    "unauthorized employment", "private conduct"
  ), mask = c(
    "off[- ]?duty (firearm|weapon|holster|gun|handgun)s?", "on ?(and|or|/|&) ?off[- ]?duty",
    "report(ing|s)? (of )?(an )?off[- ]duty incidents?",
    "fail\\w* to report (an? )?off[- ]duty incidents?", "in an off[- ]duty capacity"
  )),
  topic("Security and custody", c(
    "contraband", "escape", "custod", "prisoner", "guarding", "inmate counts?",
    "\\bcounts? (procedure|sheet)", "post orders?", "housing unit",
    "security (assignment|tour|round|check|post)", "tour rounds", "suicide", "booking and intake",
    "temporary detention",
    "transport\\w* (of )?(inmates?|prisoners?|persons|detainees?|arrestees?|citizens)",
    "possession of (a )?cell ?phone", "personal cell phones", "ps\\.cus\\.", "detention facil",
    "inmate supervision", "post checks"
  ), mask = c("child custody", "troop transportation")),
  topic("Sexual misconduct", c(
    "sexual", "\\bsex\\b", "\\bprea\\b", "lewd", "indecent", "pornograph",
    "child (sexual abuse|exploitation)", "intimate (parts|images)", "invasion of privacy",
    "prostitut", "\\brape\\b"
  ), mask = c(
    "sexual orientation",
    "equal employment opportunity[^;]{0,60}?includ\\w* (racial and )?sexual harr?ass\\w*"
  )),
  topic("Training, certification and licensing",
    c("training", "\\bacademy\\b", "\\bftos?\\b", "certif", "\\bptc\\b", "licens", "\\bqualif"),
    mask = c(
      "driv\\w*'?s? licen[cs]e", "licen[cs]e (plate|suspen|revoc|forfeit)",
      "(suspended|revoked) licen", "unlicensed", "certified mail", "licensed premises"
    )
  ),
  topic("Untruthfulness and falsification", c(
    "untruth", "truthful", "candor", "\\blie(s|d)?\\b", "\\blying\\b", "\\bfalse", "falsif",
    "misleading", "mislead", "misrepresent", "deceit", "dishonest", "fabricat",
    "tamper\\w* with (\\w+ )?(public )?(records?|reports?|documents?|information)",
    "tamper\\w* with (physical )?evidence", "destruction of evidence",
    "\\bc8\\b", "fictitious", "ficticious", "perjury", "forg(ery|ed)", "withholding information",
    "divulge relevant information"
  ), mask = "false (arrest|imprisonment|alarm)"),
  topic("Use of force and physical abuse", c(
    "\\bforce\\b", "chokehold", "choke ?hold", "neck restraint", "carotid", "physical(ly)? abus",
    "physical or mental abuse", "mistreat",
    "abuse of (an? )?(inmate|incarcerated|prisoner|patient|resident|arrestee|detainee|juvenile|youth|person)",
    "assault\\w* (on |upon |of )?(an? )?(inmate|incarcerated|prisoner|arrestee|detainee|resident|juvenile|youth)",
    "inappropriate physical contact", "de-?escalat", "descal", "\\buof\\b", "interce(de|ssion)"
  ), mask = c(
    "use of force (policy )?addendum b", "(task|work|police|labor) force", "in force",
    "verbal(ly)? abuse of (an? )?(inmate|incarcerated|prisoner|patient|resident|arrestee|detainee|juvenile|youth|person|employee)",
    "\\bforced? (entry|to)"
  )),
  topic("Vehicles and driving", c(
    "vehicle", "\\bmva\\b", "motor vehicle", "\\bdriv(e|er|ers|ing|en)\\b", "\\bdwi\\b", "\\bdui\\b",
    "pursuit", "accident", "crash", "collision", "traffic", "speeding", "reckless", "troop car",
    "patrol car", "police car", "cruiser", "seat ?belt", "\\blanes?\\b", "\\byield\\b",
    "leaving the scene", "troop transportation", "insurance card", "parking", "code 2",
    "emergency (response|driving|operation)", "urgent/immediate calls", "\\bmv\\b",
    "vehicular", "sirens?", "red lights?"
  ), mask = c(
    "traffic enforcement( and control)?", "(motor vehicle|mv|traffic) stops?", "stop procedures?",
    "in state vehicles?", "injury, abuse,? or accident",
    "(criminal|traffic) (or|and) (criminal|traffic) cases",
    "traffic (tickets?|summons\\w*|complaints?)", "reckless (disregard|endanger)",
    "\\bmvc (records|inquir|database|system|look)"
  ))
)
stopifnot(setequal(topics$category, head(category_levels, -1)))

topic_hits <- vapply(seq_len(nrow(topics)), function(i) {
  x <- if (is.na(topics$mask[i])) cat_text else str_replace_all(cat_text, regex(topics$mask[i]), " ")
  str_detect(x, regex(topics$include[i]))
}, logical(nrow(cat_charges)))
colnames(topic_hits) <- topics$category


## -----------------------------------------------------------------------------
criminal_context <- str_detect(cat_text, alt(
  "domestic", "off[- ]?duty", "arrest", "criminal", "terroristic", "contempt", "2c ?:",
  "disorderly", "stalking", "\\bdv\\b", "mischief", "assault", "offensive touching"
))
bare_harassment <- str_detect(cat_text, "harr?ass") &
  !str_detect(cat_text, "sexual harass|harr?ass\\w* in the workplace|workplace harr?ass")
topic_hits[, "Harassment and discrimination"] <-
  topic_hits[, "Harassment and discrimination"] | (bare_harassment & !criminal_context)
topic_hits[, "Criminal conduct"] <- topic_hits[, "Criminal conduct"] | (bare_harassment & criminal_context)


## -----------------------------------------------------------------------------
statute_topics <- tribble(
  ~section,     ~sub,   ~topics,
  "2c:5-2",     NA,     "",                                         # conspiracy
  "2c:12-1",    "c",    "Vehicles and driving",                     # assault by auto
  "2c:12-1",    NA,     "",                                         # assault
  "2c:12-3",    NA,     "",                                         # terroristic threats
  "2c:14-2",    NA,     "Sexual misconduct",                        # sexual assault
  "2c:14-3",    NA,     "Sexual misconduct",                        # criminal sexual contact
  "2c:14-9",    NA,     "Sexual misconduct",                        # invasion of privacy
  "2c:17-3",    NA,     "",                                         # criminal mischief
  "2c:20-3",    NA,     "",                                         # theft
  "2c:20-11",   NA,     "",                                         # shoplifting
  "2c:20-25",   NA,     "Computers and confidential information",   # computer criminal activity
  "2c:21-1",    NA,     "Untruthfulness and falsification",         # forgery
  "2c:21-4",    NA,     "Untruthfulness and falsification",         # falsifying records
  "2c:21-4.6",  NA,     "",                                         # insurance fraud
  "2c:21-6",    NA,     "",                                         # credit cards
  "2c:24-4",    "b",    "Sexual misconduct",                        # child sexual abuse material
  "2c:24-4",    "a(1)", "Sexual misconduct",                        # sexual conduct with a child
  "2c:24-4",    NA,     "",                                         # endangering a child
  "2c:24-7.1",  NA,     "",                                         # endangering another person
  "2c:27-2",    NA,     "Abuse of authority",                       # bribery
  "2c:28-2",    NA,     "Untruthfulness and falsification",         # false swearing
  "2c:28-3",    NA,     "Untruthfulness and falsification",         # unsworn falsification
  "2c:28-4",    NA,     "Untruthfulness and falsification",         # false reports
  "2c:28-7",    NA,     "Untruthfulness and falsification",         # tampering with public records
  "2c:29-3",    NA,     "",                                         # hindering
  "2c:29-9",    NA,     "",                                         # contempt
  "2c:30-2",    NA,     "Abuse of authority",                       # official misconduct
  "2c:30-7",    NA,     "Abuse of authority",                       # pattern of official misconduct
  "2c:33-4",    NA,     "",                                         # harassment
  "2c:35-10",   NA,     "Alcohol and drugs",                        # possession or use of CDS
  "2c:36-2",    NA,     "Alcohol and drugs",                        # drug paraphernalia
  "2c:39-4",    NA,     "Firearms and weapons",                     # weapons for unlawful purposes
  "2c:39-5",    NA,     "Firearms and weapons",                     # unlawful possession of weapons
  "2c:39-10",   NA,     "Firearms and weapons",                     # firearms regulatory offenses
  "2c:51-2",    NA,     "",                                         # forfeiture of public office
  "39:3-29",    NA,     "Vehicles and driving",                     # license, registration, insurance card
  "39:4-50",    NA,     "Alcohol and drugs;Vehicles and driving",   # driving while intoxicated
  "39:4-50.2",  NA,     "Alcohol and drugs;Vehicles and driving",   # implied consent to breath tests
  "39:4-50.4",  NA,     "Alcohol and drugs;Vehicles and driving",   # 39:4-50.4a, refusing a test
  "39:4-88",    NA,     "Vehicles and driving",                     # marked lanes
  "39:4-90",    NA,     "Vehicles and driving",                     # right of way
  "39:4-96",    NA,     "Vehicles and driving",                     # reckless driving
  "39:4-97",    NA,     "Vehicles and driving",                     # careless driving
  "39:4-97.2",  NA,     "Vehicles and driving",                     # unsafe driving
  "39:4-98",    NA,     "Vehicles and driving",                     # speed limits
  "39:4-129",   NA,     "Vehicles and driving",                     # leaving the scene
  "39:4-130",   NA,     "Vehicles and driving;Failure to report"    # reporting an accident
)
stopifnot(all(unlist(str_split(statute_topics$topics[statute_topics$topics != ""], ";")) %in% category_levels))

statute_re <- paste0(
  "\\b(2c|39) ?: ?(\\d{1,2}) ?- ?(\\d{1,3})(\\.\\d+[a-z]?)?",
  "( ?\\( ?([a-z]) ?\\)| ?([a-z])\\b)?( ?\\( ?(\\d+) ?\\))?"
)
read_statutes <- function(s) {
  m <- str_match_all(s, statute_re)[[1]]
  sub <- coalesce(m[, 7], m[, 8])
  tibble(
    section = paste0(m[, 2], ":", m[, 3], "-", m[, 4], str_remove(coalesce(m[, 5], ""), "[a-z]$")),
    sub = if_else(!is.na(sub) & sub == "a" & !is.na(m[, 10]), paste0("a(", m[, 10], ")"), sub)
  )
}
cited_statutes <- bind_rows(Map(
  \(s, row) read_statutes(s) |> mutate(source_row = row),
  cat_text, cat_charges$source_row
))
stopifnot(all(cited_statutes$section %in% statute_topics$section))
statute_rows <- cited_statutes |>
  left_join(filter(statute_topics, !is.na(sub)), by = c("section", "sub")) |>
  left_join(filter(statute_topics, is.na(sub)) |> select(section, any_sub = topics), by = "section") |>
  mutate(topics = coalesce(topics, any_sub)) |>
  filter(topics != "") |>
  distinct(source_row, topics) |>
  reframe(charge_category = str_split_1(topics, ";"), .by = c(source_row, topics)) |>
  select(source_row, charge_category)


## -----------------------------------------------------------------------------
cause_topics <- c(
  "Neglect of duty and performance", "Insubordination and orders", NA, "Attendance and leave",
  "Criminal conduct", NA, "Neglect of duty and performance", "Equipment and property",
  "Harassment and discrimination", "Alcohol and drugs", NA, NA
)
cause_rows <- discipline_njac_cause |>
  transmute(source_row, charge_category = cause_topics[as.integer(njac_cause)]) |>
  filter(!is.na(charge_category))
general_cause <- discipline_njac_cause$source_row[as.integer(discipline_njac_cause$njac_cause) %in% c(3, 6, 12)]


## -----------------------------------------------------------------------------
general_wording <- alt(
  "conduct unbecom", "unbecoming", "undecoming", "standards? of conduct", "code of (ethics|conduct)",
  "ethic",
  "violation of (\\w+ ){0,4}(rules?|regulations?|polic(y|ies)|procedures?|directives?|general orders?|sops?|guidelines?|standards?)",
  "rules? (and|&|ad) regulations?", "\\brules?\\b", "\\bregs\\b", "regulations?", "polic(y|ies)",
  "procedures?", "directives?", "infraction", "obedience to", "observance of laws", "other suff",
  "general causes?", "(in)?abilit(y|ies) to perform", "\\bc11\\b", "\\be1\\b", "\\bd7\\b",
  "safety (and|&|/) ?security", "misconduct", "improper conduct", "unprofessional",
  "inappropriate (conduct|behavior|actions?)", "questionable conduct", "conduct subversive",
  "prejudicial", "immoral", "good order", "40a: ?14-147", "morale", "conduct in public",
  "personal conduct", "other conduct", "^conduct$", "prohibited activit", "4a: ?2[-.]?2?\\.3",
  "\\d{1,2}:\\d{1,2}(\\.\\d+)?", "\\b[a-e]-\\d", "\\d\\.\\d\\.\\d", "\\bpd rr\\b"
)


## -----------------------------------------------------------------------------
discipline_charge_category <- tibble(
  source_row = rep(cat_charges$source_row, ncol(topic_hits)),
  charge_category = rep(colnames(topic_hits), each = nrow(topic_hits))
)[as.vector(topic_hits), ] |>
  bind_rows(statute_rows, cause_rows) |>
  distinct()
general_only <- cat_charges$source_row[
  (str_detect(cat_text, regex(general_wording)) | cat_charges$source_row %in% general_cause) &
    !cat_charges$source_row %in% discipline_charge_category$source_row
]
discipline_charge_category <- discipline_charge_category |>
  bind_rows(tibble(source_row = general_only, charge_category = "General misconduct (unspecified)")) |>
  mutate(charge_category = factor(charge_category, levels = category_levels)) |>
  arrange(source_row, charge_category)


## -----------------------------------------------------------------------------
ledger_file <- c("inst/extdata/charge_category_ledger.csv", "../inst/extdata/charge_category_ledger.csv")
ledger_file <- c(
  ledger_file[file.exists(ledger_file)],
  system.file("extdata", "charge_category_ledger.csv", package = "njoagmd")
)[1]
ledger <- read.csv(ledger_file, colClasses = "character", na.strings = character(0))
level_order <- function(x) {
  vapply(str_split(x, "; "), \(v) paste(v[order(match(v, category_levels))], collapse = "; "), "")
}
stopifnot(
  identical(names(ledger), c("agency_id", "sustained_charges", "categories", "source", "note")),
  !anyDuplicated(ledger[c("agency_id", "sustained_charges")]),
  all(ledger$source %in% c("rules", "manual")),
  all(ledger$note[ledger$source == "manual"] != ""),
  all(unlist(str_split(ledger$categories[ledger$categories != ""], "; ")) %in% category_levels),
  identical(level_order(ledger$categories), ledger$categories)
)
if (!exists("update_ledger")) update_ledger <- FALSE

by_rules <- discipline |>
  filter(!is.na(sustained_charges)) |>
  select(source_row, agency_id, sustained_charges) |>
  left_join(
    discipline_charge_category |>
      summarize(rules = paste(charge_category, collapse = "; "), .by = source_row),
    by = "source_row"
  ) |>
  mutate(rules = coalesce(rules, "")) |>
  left_join(ledger, by = c("agency_id", "sustained_charges"))
ledger_texts <- distinct(by_rules, agency_id, sustained_charges, rules, categories, source, note)
stopifnot(!anyDuplicated(ledger_texts[c("agency_id", "sustained_charges")]))

stale <- filter(ledger_texts, source == "rules", categories != rules)
if (nrow(stale) && !update_ledger) {
  print(select(stale, agency_id, sustained_charges, ledger = categories, rules), n = Inf)
  stop(nrow(stale), " reviewed charge texts get different categories from the rules; see above")
}
back_to_rules <- filter(ledger_texts, source == "manual", categories == rules)
if (nrow(back_to_rules)) {
  message(nrow(back_to_rules), " manual ledger rows now match the rules (mark them `rules`):")
  print(select(back_to_rules, agency_id, sustained_charges, categories), n = Inf)
}
new_texts <- filter(ledger_texts, is.na(source))
if (nrow(new_texts)) {
  message(nrow(new_texts), " charge texts are not in the ledger yet (the rules' answer is used):")
  print(count(new_texts, rules, sort = TRUE), n = Inf)
}
# Ledger rows whose text is no longer in the data are kept (a text can return); count them.
gone <- anti_join(ledger, ledger_texts, by = c("agency_id", "sustained_charges"))
if (nrow(gone)) {
  message(nrow(gone), " ledger rows match no charge text in this file (kept): ",
          paste(names(table(gone$source)), table(gone$source), collapse = ", "))
}

discipline_charge_category <- by_rules |>
  mutate(answer = case_when(
    is.na(source) ~ rules,
    source == "rules" & update_ledger ~ rules,
    .default = categories
  )) |>
  filter(answer != "") |>
  reframe(charge_category = str_split_1(answer, "; "), .by = source_row) |>
  mutate(charge_category = factor(charge_category, levels = category_levels)) |>
  arrange(source_row, charge_category)

# The ledger as data-raw/build_and_save_data.R writes it back: rules rows refreshed when
# update_ledger is set; texts no longer in the data are kept; new texts are not added.
charge_category_ledger <- ledger_texts |>
  filter(!is.na(source)) |>
  mutate(categories = if_else(source == "rules" & update_ledger, rules, categories)) |>
  select(all_of(names(ledger))) |>
  bind_rows(anti_join(ledger, ledger_texts, by = c("agency_id", "sustained_charges"))) |>
  arrange(agency_id, sustained_charges)
table(ledger$source)


## -----------------------------------------------------------------------------
no_category <- cat_charges |> filter(!source_row %in% discipline_charge_category$source_row)
no_category |> count(text, sort = TRUE)
stopifnot(setequal(no_category$text, c(
  "pending", "none", "not charged", "pending court", "charges filed", "see description", "yes",
  "other", "terminated prior to sustained charges", "resignation",
  "responsibilities of ones own actions", "217-1 excessive noise"
)))


## -----------------------------------------------------------------------------
category_counts <- discipline_charge_category |> count(charge_category, .drop = FALSE)
category_counts
stopifnot(
  identical(category_counts$n, c(
    43L, 121L, 676L, 46L, 87L, 220L, 29L, 117L, 50L, 55L, 9L, 45L, 21L, 256L, 724L, 88L, 48L,
    20L, 20L, 226L, 52L, 117L, 408L
  )),
  !anyNA(discipline_charge_category),
  !anyDuplicated(discipline_charge_category),
  all(discipline_charge_category$source_row %in% cat_charges$source_row)
)


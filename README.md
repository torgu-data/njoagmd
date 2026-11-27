
<!-- README.md is generated from README.Rmd. Please edit that file -->

# njoagmd

<!-- badges: start -->

[![R-CMD-check](https://github.com/torgu-data/njoagmd/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/torgu-data/njoagmd/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

This is a cleaned-up version of the NJ OAG Major Discipline data,
available from <https://www.njoag.gov/majordiscipline/>. Major
discipline is a termination, a reduction in rank, or a suspension of
more than five days, imposed on a New Jersey law enforcement officer on
or after 2020-06-15. Agencies report it to the Office of the Attorney
General.

## Installation

``` r
# install.packages("remotes")
remotes::install_github("torgu-data/njoagmd")
```

## Dataset Overview

This package is built from OAG’s combined file covering 2020 to 2025. It
contains three tables.

- `discipline` One row per disciplinary action: the year, the agency,
  the officer’s rank and name, the outcome (terminated, demoted,
  suspended and for how long, separated while an internal affairs
  investigation was pending, other sanctions), the sustained charges,
  and OAG’s description.
- `discipline_njac_cause` Where an action’s charges cite N.J.A.C.
  4A:2-2.3(a), the general causes for discipline they cite, one row per
  action and cause. Most actions cite none.
- `discipline_charge_category` The topics an action’s charges are about
  (use of force, untruthfulness, attendance, …), from a fixed list of 22
  topics and a fallback for charges that are only general, one row per
  action and topic.
- `major_discipline_raw` The source file exactly as published, as text.

The tables identify agencies by `agency_id`, a stable identifier from
the [`njlea`](https://github.com/torgu-data/njlea) registry of NJ law
enforcement agencies. The same `agency_id` is used by
[`njoaguof`](https://github.com/torgu-data/njoaguof) (use of force) and
[`njoagleod`](https://github.com/torgu-data/njoagleod) (officer
diversity). This package re-exports njlea’s functions for looking
agencies up:

- `get_agencies(year)` The agencies in a year, with their names as of
  that year, county, level and function.
- `get_agency_municipalities(year)` The municipalities each agency
  serves, identified as in the
  [`njmunicipalities`](https://github.com/torgu-data/njmunicipalities)
  package.
- `find_agency(pattern)` Search agency names and every source spelling.

## Examples

``` r
library(njoagmd)
library(dplyr)
```

Ten pairs of source rows are identical in every column. Both rows are
kept, so that counts match OAG’s, and the second of each pair is flagged
`duplicate_row`. Here we drop the copies, and count actions by year and
outcome. An outcome can be `NA` where the agency left it blank.

``` r
actions <- discipline |> filter(!duplicate_row)

actions |>
  group_by(year) |>
  summarize(
    median_days_suspended = median(days_suspended[suspended %in% TRUE], na.rm = TRUE),
    actions = n(),
    terminated = sum(terminated, na.rm = TRUE),
    demoted = sum(demoted, na.rm = TRUE),
    suspended = sum(suspended, na.rm = TRUE)
  ) |>
  relocate(median_days_suspended, .after = last_col())
#> # A tibble: 6 × 6
#>    year actions terminated demoted suspended median_days_suspended
#>   <int>   <int>      <int>   <int>     <int>                 <dbl>
#> 1  2020     225         51       5       180                  22.5
#> 2  2021     368         83      15       302                  20  
#> 3  2022     398         83      11       319                  19  
#> 4  2023     542         60       8       405                  19.5
#> 5  2024     636        100       9       457                  15  
#> 6  2025     815         87      10       646                  15
```

`discipline` has no agency names, only `agency_id`. An agency’s name can
change from year to year, so to attach names to several years of data,
get each year’s agencies and join on `agency_id` and `year`:

``` r
agency_names <- function(years) {
  bind_rows(lapply(years, function(y) mutate(get_agencies(y), year = y)))
}

actions |>
  left_join(agency_names(2020:2025), by = c("agency_id", "year")) |>
  count(agency_name, agency_function, name = "actions", sort = TRUE) |>
  head(10)
#> # A tibble: 10 × 3
#>    agency_name                                 agency_function actions
#>    <chr>                                       <fct>             <int>
#>  1 New Jersey Department of Corrections        Corrections         572
#>  2 Camden County Department of Corrections     Corrections         332
#>  3 Atlantic County Division of Adult Detention Corrections         125
#>  4 New Jersey State Police                     Police              106
#>  5 Newark Police Department                    Police               87
#>  6 Jersey City Police Department               Police               82
#>  7 Essex County Department of Corrections      Corrections          62
#>  8 Burlington County Department of Corrections Corrections          51
#>  9 Camden County Police Department             Police               49
#> 10 Bergen County Sheriff's Office              Sheriff              47
```

By the agency’s function:

``` r
actions |>
  left_join(agency_names(2020:2025), by = c("agency_id", "year")) |>
  count(agency_function, name = "actions", sort = TRUE)
#> # A tibble: 8 × 2
#>   agency_function       actions
#>   <fct>                   <int>
#> 1 Corrections              1365
#> 2 Police                   1328
#> 3 Sheriff                   196
#> 4 Prosecutor                 39
#> 5 College or university      29
#> 6 Authority or transit       19
#> 7 Park and conservation       4
#> 8 Investigative               4
```

Other sanctions, from 2023 on (they weren’t collected before):

``` r
actions |>
  filter(year >= 2023) |>
  count(other_sanction, sort = TRUE)
#> # A tibble: 7 × 2
#>   other_sanction                                      n
#>   <fct>                                           <int>
#> 1 <NA>                                             1753
#> 2 Loss of time                                      114
#> 3 Monetary fine or loss of pay                       89
#> 4 Training, coaching, or counseling                  25
#> 5 Written reprimand or written warning                7
#> 6 Oral reprimand or performance notice                4
#> 7 Job forfeiture pursuant to N.J.S.A. 2C:51-2(d).     1
```

The causes cited under N.J.A.C. 4A:2-2.3(a), from
`discipline_njac_cause`. An action can cite several. Actions whose
charges cite none (most of them) have no rows there:

``` r
actions |>
  inner_join(discipline_njac_cause, by = "source_row") |>
  count(njac_cause, name = "actions", sort = TRUE)
#> # A tibble: 9 × 2
#>   njac_cause                                                                            actions
#>   <fct>                                                                                   <int>
#> 1 Other sufficient cause                                                                    415
#> 2 Conduct unbecoming a public employee                                                      253
#> 3 Neglect of duty                                                                           109
#> 4 Chronic or excessive absenteeism or lateness                                               92
#> 5 Incompetency, inefficiency or failure to perform duties                                    79
#> 6 Inability to perform duties                                                                35
#> 7 Insubordination                                                                            16
#> 8 Misuse of public property, including motor vehicles                                         7
#> 9 Discrimination that affects equal employment opportunity, including sexual harassment       1
```

The topics of the charges, from `discipline_charge_category`, with the
share of actions that ended in termination. An action can have several
topics, so the counts add up to more than the number of actions.
“General misconduct (unspecified)” is for charges that are only general,
such as “Conduct unbecoming”. Actions without charges (all of 2020, and
placeholders such as “Pending”) have no rows:

``` r
actions |>
  inner_join(discipline_charge_category, by = "source_row") |>
  summarize(
    actions = n(),
    share_terminated = round(mean(terminated, na.rm = TRUE), 2),
    .by = charge_category
  ) |>
  arrange(desc(actions))
#> # A tibble: 23 × 3
#>    charge_category                         actions share_terminated
#>    <fct>                                     <int>            <dbl>
#>  1 Neglect of duty and performance             724             0.1 
#>  2 Attendance and leave                        670             0.07
#>  3 General misconduct (unspecified)            407             0.19
#>  4 Insubordination and orders                  256             0.11
#>  5 Untruthfulness and falsification            226             0.29
#>  6 Criminal conduct                            219             0.36
#>  7 Alcohol and drugs                           121             0.22
#>  8 Equipment and property                      117             0.11
#>  9 Vehicles and driving                        117             0.11
#> 10 Off-duty conduct and outside employment      88             0.13
#> # ℹ 13 more rows
```

## Notes

The cleaning is described step by step in the package vignette,
`vignette("data_cleaning_workbook", package = "njoagmd")`, which is also
the build script. Where `discipline` differs from the source:

- **One charge per row.** Some agencies reported one officer’s single
  action on several rows, one charge per row: in this release, six
  officers of Jersey City PD in 2021 (16 rows) and one of NJ DOC in 2024
  (2 rows). Each group is one row in `discipline`, with the charges
  joined by `"; "`, so it has 2,994 rows where the source has 3,005.
- **Exact duplicates** are kept and flagged `duplicate_row` (see above).
- **Fields not collected in the early years** are `NA`:
  `sustained_charges` for 2020, and `separated_ia_pending` and
  `other_sanction` for 2020 to 2022. Elsewhere, `NA` means the agency
  left the field blank. In `other_sanction`, the source’s text `"NA"` is
  `NA` too, and two spellings of “Training, coaching, or counseling” are
  merged. In `sustained_charges`, the placeholders `"Not provided"` and
  `"N/A"` are `NA`; `"None"` is kept.
- **As published:** `days_suspended` (some values look inconsistent with
  the other columns, and in 2020 and 2021 0 can mean “not reported”),
  `officer_rank` (not normalized: `Sergeant`, `Sgt`, `Sgt.`), and the
  officers’ names, with their case, middle initials and suffixes. The
  source has no officer ID, so one officer can be spelled differently
  across rows.
- **Text.** In `sustained_charges` and `description`, only whitespace
  and encoding are tidied (line breaks, tabs, runs of spaces, a
  mis-encoded apostrophe), and in four NJ DOC rows from 2020 a `--` that
  stood for every space is replaced. Words are never changed. Some
  descriptions read oddly because OAG replaced “you” with “the officer”
  mechanically (`The officerfailed`, `the officer r post`); they are
  left as published.
- **Charges** are kept as text in `sustained_charges`.
  `discipline_njac_cause` reads only the N.J.A.C. 4A:2-2.3 citations in
  them (and the numbered lists of two agencies that write the
  regulation’s list without citing it), not the wording alone, since
  agencies use the same words for their own rules.
  `discipline_charge_category` reads all of the charge text into this
  package’s own list of topics. Rules (keywords and patterns, in the
  vignette) propose the topics, and every agency’s distinct charge text
  was then reviewed: in 2026 the rules’ answers were compared with an
  independent reading by a language model, and each disagreement was
  settled by hand. The reviewed answers ship with the package, in
  `system.file("extdata", "charge_category_ledger.csv", package = "njoagmd")`.
  See the table’s help page for what each topic includes.
- **Agencies** are resolved to njlea’s `agency_id` from the source’s
  county and agency name. The source’s spellings are in
  `major_discipline_raw`, joined on `source_row`.

The source file names the officers, and so does this package, as OAG
publishes them.

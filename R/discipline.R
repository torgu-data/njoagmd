#' Major discipline of NJ law enforcement officers
#'
#' Every major disciplinary action reported to the NJ Office of the Attorney General (OAG):
#' terminations, reductions in rank, and suspensions of more than five days, imposed on or after
#' 2020-06-15. One row per disciplinary action, cleaned from \code{\link{major_discipline_raw}}
#' as described in \code{vignette("data_cleaning_workbook", package = "njoagmd")}.
#'
#' Agencies are identified by \code{agency_id} only. For names and other agency details, join
#' with \code{get_agencies(year)} on \code{agency_id}. The source's own agency spellings are in
#' \code{major_discipline_raw}, joined on \code{source_row}.
#'
#' Some fields weren't collected in the early years: \code{sustained_charges} is \code{NA} for
#' 2020, and \code{separated_ia_pending} and \code{other_sanction} are \code{NA} for 2020 to
#' 2022. Elsewhere \code{NA} means the agency left the field blank.
#'
#' The source has no officer ID, so the same officer can be spelled differently across rows (in
#' capitalization, or with a suffix on one row only). Names and descriptions are as published.
#'
#' Rows that differ from the source:
#' \itemize{
#'  \item One charge per row: some agencies reported one officer's single action on several
#'  rows, one charge per row (in this release, six officers of Jersey City PD in 2021 and one of
#'  NJ DOC in 2024). Each group is one row here, with the charges joined by \code{"; "} and its
#'  \code{source_row} the group's first row.
#'  \item Exact duplicates: where two source rows are identical, both are kept and the second is
#'  flagged \code{duplicate_row}.
#' }
#'
#' @format A dataframe with 15 columns, one row per disciplinary action
#' \describe{
#'  \item{source_row}{The row number in the source file (the first data row is 1); for a merged
#'  group, its first row. Joins to \code{major_discipline_raw}. Row numbers hold only within one
#'  package version, because OAG reorders rows between releases.}
#'
#'  \item{year}{The year of the report. Column \code{Year}.}
#'
#'  \item{agency_id}{The agency's \href{https://github.com/torgu-data/njlea}{njlea} ID, e.g.
#'  \code{"NJLEA0237"}. Use it with \code{\link[njlea:get_agencies]{get_agencies()}} and
#'  \code{\link[njlea:get_agency_municipalities]{get_agency_municipalities()}}, and to join with
#'  other NJ law enforcement datasets such as njoaguof and njoagleod. Derived from columns
#'  \code{County} and \code{Agency}.}
#'
#'  \item{officer_rank}{The officer's rank, as published (column \code{Rank}): not normalized,
#'  so one rank can have several spellings (\code{"Sergeant"}, \code{"Sgt"}, \code{"Sgt."}).}
#'
#'  \item{officer_first_name}{The officer's first name, as published (column \code{First
#'  Name}), sometimes with a middle initial.}
#'
#'  \item{officer_last_name}{The officer's last name, as published (column \code{Last Name}),
#'  sometimes with a suffix such as \code{"Jr."} or \code{"III"}.}
#'
#'  \item{terminated}{Whether the officer was terminated. Column \code{Terminated}.}
#'
#'  \item{demoted}{Whether the officer was reduced in rank. Column \code{Demoted}.}
#'
#'  \item{suspended}{Whether the officer was suspended. Column \code{Suspended}.}
#'
#'  \item{days_suspended}{The number of days suspended, as published (column \code{# Days
#'  Suspended}). Some combinations with the other columns look inconsistent and are kept: 0 days
#'  on a suspension (often with a termination), days where \code{suspended} is \code{FALSE}, and
#'  1 to 5 days (minor suspensions that add up to major discipline). Values over a year are
#'  usually suspensions pending a criminal case. In 2020 and 2021, 0 can mean "not reported".}
#'
#'  \item{separated_ia_pending}{Whether the officer resigned, retired, transferred, or was
#'  otherwise separated while an internal affairs investigation was pending. Column
#'  \code{Resigned, retired, transferred, or separated while IA Pending}. \code{NA} for 2020 to
#'  2022 (not collected).}
#'
#'  \item{other_sanction}{Another sanction imposed, if any: a factor with OAG's six labels.
#'  Column \code{Specify other sanction type, if applicable}, where both blanks and the text
#'  \code{"NA"} are \code{NA} here. \code{NA} for 2020 to 2022 (not collected).}
#'
#'  \item{sustained_charges}{The sustained charges, free text as the agency submitted them
#'  (column \code{Sustained charge(s) -- 2021 and later}). Line breaks, which usually separate
#'  charges, are kept; whitespace is tidied. The placeholders \code{"Not provided"} and
#'  \code{"N/A"} are \code{NA}; \code{"None"} means no administrative charge was sustained.
#'  \code{NA} for 2020 (not collected). The N.J.A.C. 4A:2-2.3 causes they cite are in
#'  \code{\link{discipline_njac_cause}}, and their topics in
#'  \code{\link{discipline_charge_category}}.}
#'
#'  \item{description}{OAG's description of the misconduct, as published, with whitespace tidied
#'  (column \code{Description}). Descriptions often name the officer. In some, OAG replaced
#'  "you" with "the officer" mechanically, leaving text such as \code{"The officerfailed"} or
#'  \code{"the officer r post"} ("your post"); these are left as published.}
#'
#'  \item{duplicate_row}{\code{TRUE} on the second of two source rows that are identical in
#'  every column, \code{FALSE} otherwise. Both rows are kept so that counts match OAG's; use
#'  \code{filter(!duplicate_row)} to drop the copies.}
#' }
#' @source \url{https://www.njoag.gov/majordiscipline/}
#' @seealso \code{\link{major_discipline_raw}}, \code{\link{discipline_njac_cause}},
#'   \code{\link{discipline_charge_category}}
"discipline"

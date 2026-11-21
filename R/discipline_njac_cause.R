#' N.J.A.C. causes cited in the charges
#'
#' Where a disciplinary action's charges cite N.J.A.C. 4A:2-2.3(a), the general causes for
#' discipline they cite: one row per action and cause. Most actions have none, and no rows: in
#' this release, 527 of 2,994 actions have at least one cause. Read from \code{discipline$sustained_charges} as
#' described in the section "N.J.A.C. causes" of
#' \code{vignette("data_cleaning_workbook", package = "njoagmd")}.
#'
#' A row means the agency's charges cite N.J.A.C. 4A:2-2.3 and name the cause in that citation,
#' by number, by name, or both (\code{"N.J.A.C. 4A:2-2.3(a)(7) Neglect of duty"},
#' \code{"4A:2-2.3(a)(1)(7)(12)"}). Two agencies, the NJ Juvenile Justice Commission and
#' Burlington County Department of Corrections, write the regulation's numbered list without
#' citing it (\code{"6. Conduct Unbecoming a Public Employee"}); their numbered causes count too.
#'
#' Wording alone doesn't make a row. Many charges use the words of a cause without citing the
#' regulation, often as the heading of an agency's own rule (\code{"Neglect of duty"},
#' \code{"Insubordination"}, \code{"Conduct unbecoming"}), and NJ DOC's charges name causes in
#' its own table of offenses (HRB 84-17), which isn't read here. In NJ DOC's charges the HRB code
#' often says more than the cited cause: an attendance violation is often cited as (12) "Other
#' sufficient cause" with the HRB code \code{"A1 - Unsatisfactory attendance"}.
#'
#' Actions whose charges cite no cause have no rows, so use a join, not a filter on this table, to
#' count actions without one. In this release no charge cites causes (5), (10) or (11).
#'
#' The regulation's 2012-03-05 amendment inserted residency as (11) and renumbered "Other
#' sufficient cause" from (11) to (12). Charges that still use the old number are read as (12).
#'
#' @format A dataframe with 2 columns, one row per disciplinary action and cause cited
#' \describe{
#'  \item{source_row}{The disciplinary action. Joins to \code{\link{discipline}}. Row numbers
#'  hold only within one package version.}
#'
#'  \item{njac_cause}{The cause: a factor whose 12 levels are the causes of N.J.A.C.
#'  4A:2-2.3(a), in the regulation's order, so \code{as.integer(njac_cause)} is the cause number.
#'  The labels are the regulation's wording; three are shortened, and read in full:
#'  (9) "Discrimination that affects equal employment opportunity (as defined in N.J.A.C.
#'  4A:7-1.1), including sexual harassment"; (10) "Violation of Federal regulations concerning
#'  drug and alcohol use by and testing of employees who perform functions related to the
#'  operation of commercial motor vehicles, and State and local policies issued thereunder";
#'  (11) "Violation of New Jersey residency requirements as set forth in P.L. 2011, c. 70".}
#' }
#' @source \url{https://www.njoag.gov/majordiscipline/}; the regulation's text:
#'   \url{https://www.law.cornell.edu/regulations/new-jersey/N-J-A-C-4A-2-2-3}
#' @seealso \code{\link{discipline}}
#' @examples
#' # Actions with a cited charge of neglect of duty
#' neglect <- discipline_njac_cause[
#'   discipline_njac_cause$njac_cause == "Neglect of duty", "source_row"
#' ]
#' nrow(merge(discipline, neglect))
"discipline_njac_cause"

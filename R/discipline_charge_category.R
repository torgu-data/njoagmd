#' Charge categories
#'
#' The topics a disciplinary action's charges are about, from a fixed list: one row per action
#' and topic. An action can have several topics. Read from \code{discipline$sustained_charges}
#' as described in the section "Charge categories" of
#' \code{vignette("data_cleaning_workbook", package = "njoagmd")}. In this release, 2,500 of the
#' 2,520 actions with charges have at least one row.
#'
#' The topics are this package's own, not OAG's or an agency's. They are read from the whole of
#' the charge text: the agency's own wording, the N.J.A.C. 4A:2-2.3(a) causes it cites (as in
#' \code{\link{discipline_njac_cause}}), the wording of NJ DOC's table of offenses (HRB 84-17),
#' and the New Jersey statutes it cites (a cited 2C section is criminal conduct, and some
#' sections also give a topic: 2C:14-3, criminal sexual contact, is sexual misconduct). The
#' reading is by keyword and pattern, checked by hand against the charges in this release, so a
#' topic says what the charge text is about, not what the officer did.
#'
#' Charges that are only general (\code{"Conduct unbecoming"}, \code{"Standards of conduct"},
#' \code{"Violation of rules and regulations"}, causes (3), (6) and (12) of N.J.A.C. 4A:2-2.3(a),
#' or an agency's rule numbers without wording) get the one row "General misconduct
#' (unspecified)". An action with any other topic never has that row.
#'
#' Actions without charges have no rows, and neither do the few whose charges are a placeholder
#' (\code{"Pending"}, \code{"None"}, \code{"See description"}). To find the actions with charges
#' but no row, use an anti-join (see the examples).
#'
#' Some topics need a note:
#' \itemize{
#'  \item Criminal conduct includes criminal charges and indictments, arrests, and citations of
#'  N.J.S.A. 2C or N.J.A.C. 4A:2-2.7. Drunk driving on its own is not criminal conduct (it is a
#'  Title 39 offense in New Jersey). "Harassment" alone is criminal conduct where the charge has a
#'  criminal context (domestic violence, an arrest), and harassment and discrimination otherwise.
#'  \item Domestic violence is domestic violence by the officer. Mishandling a domestic violence
#'  case is neglect of duty and performance. A policy heading such as "Domestic violence policy"
#'  counts as domestic violence.
#'  \item Improper contact with inmates includes residents of juvenile facilities and parolees.
#'  \item Neglect of duty and performance includes the general wording of N.J.A.C. causes (1)
#'  and (7) ("Neglect of duty", "Incompetency, inefficiency or failure to perform duties").
#'  \item Off-duty conduct and outside employment includes associations ("persons and places of
#'  bad reputation") and outside and extra-duty employment.
#'  \item Security and custody is about jails and prisoners: contraband, escapes, custody, post
#'  orders, transporting prisoners. NJ DOC's general "Violation of administrative procedures
#'  and/or regulations involving safety and security" (HRB D7) is not this topic.
#' }
#'
#' @format A dataframe with 2 columns, one row per disciplinary action and topic
#' \describe{
#'  \item{source_row}{The disciplinary action. Joins to \code{\link{discipline}}. Row numbers
#'  hold only within one package version.}
#'
#'  \item{charge_category}{The topic: a factor with 23 levels, the 22 topics in alphabetical
#'  order and then "General misconduct (unspecified)".}
#' }
#' @source \url{https://www.njoag.gov/majordiscipline/}
#' @seealso \code{\link{discipline}}, \code{\link{discipline_njac_cause}}
#' @examples
#' # Actions by topic
#' table(discipline_charge_category$charge_category)
#'
#' # Actions with charges but no topic
#' with_charges <- discipline[!is.na(discipline$sustained_charges), ]
#' with_charges[!with_charges$source_row %in% discipline_charge_category$source_row,
#'              "sustained_charges"]
"discipline_charge_category"

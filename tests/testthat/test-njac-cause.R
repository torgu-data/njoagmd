njac_labels <- c(
  "Incompetency, inefficiency or failure to perform duties",
  "Insubordination",
  "Inability to perform duties",
  "Chronic or excessive absenteeism or lateness",
  "Conviction of a crime",
  "Conduct unbecoming a public employee",
  "Neglect of duty",
  "Misuse of public property, including motor vehicles",
  "Discrimination that affects equal employment opportunity, including sexual harassment",
  "Violation of federal drug and alcohol rules for commercial motor vehicle operators",
  "Violation of New Jersey residency requirements",
  "Other sufficient cause"
)

test_that("discipline_njac_cause is source_row plus the cause factor", {
  x <- md_data("discipline_njac_cause")
  expect_identical(names(x), c("source_row", "njac_cause"))
  expect_type(x$source_row, "integer")
  expect_s3_class(x$njac_cause, "factor")
  expect_identical(levels(x$njac_cause), njac_labels)
  expect_false(anyNA(x))
})

test_that("each action has each cause at most once, and only actions with charges have rows", {
  x <- md_data("discipline_njac_cause")
  d <- md_data("discipline")
  expect_identical(anyDuplicated(x), 0L)
  expect_true(all(x$source_row %in% d$source_row[!is.na(d$sustained_charges)]))
})

test_that("uncited numbered lists count only at the two agencies that write the regulation's list", {
  x <- md_data("discipline_njac_cause")
  d <- md_data("discipline")
  ignored <- c("NJLEA0529", "NJLEA0275", "NJLEA0335", "NJLEA0453", "NJLEA0447", "NJLEA0163")
  cites <- grepl("4-?a ?:? ?2 ?[-.] ?2 ?\\. ?3", tolower(d$sustained_charges), perl = TRUE)
  uncited_ignored <- d$source_row[d$agency_id %in% ignored & !cites]
  expect_false(any(x$source_row %in% uncited_ignored))
})

# Causes for the cells of `agency` whose charges are `text` (or start with it, if `prefix`).
# Cells are found by agency and text, not by source_row, which changes between OAG files.
causes_of <- function(agency, text, prefix = FALSE) {
  d <- md_data("discipline")
  x <- md_data("discipline_njac_cause")
  hit <- d$agency_id == agency & !is.na(d$sustained_charges) &
    (if (prefix) startsWith(d$sustained_charges, text) else d$sustained_charges == text)
  rows <- d$source_row[hit]
  lapply(rows, function(r) sort(as.integer(x$njac_cause[x$source_row == r])))
}

expect_causes <- function(agency, text, expected, prefix = FALSE) {
  got <- causes_of(agency, text, prefix)
  expect_gt(length(got), 0)
  for (g in got) expect_identical(g, as.integer(expected))
}

test_that("citations are read by number, by name, or both", {
  # Numbers only (Monmouth County DOC)
  expect_causes("NJLEA0332", "NJAC 4A:2-2.3(a)(1)(7)(12)", c(1, 7, 12))
  # Names only
  expect_causes(
    "NJLEA0159",
    "4A:2-2.3a General Causes (Incompetency, Insubordination, Neglect of Duty, Other sufficient cause)",
    c(1, 2, 7, 12)
  )
  # The regulation's opening words quoted after the citation (Morris County DOC)
  expect_causes(
    "NJLEA0370",
    paste(
      "N.J.A.C. 4A2-2.3 (a) An employee may be subject to discipline for: 6. Conduct unbecoming",
      "an employee. 8. Misuse of public property, including motor vehicles. 12. Other sufficient cause"
    ),
    c(6, 8, 12)
  )
})

test_that("NJ DOC's HRB codes after the citation are not read as causes", {
  expect_causes(
    "NJLEA0529",
    paste(
      "N.J.A.C.4-A:2-2.3(a) General Causes (12) Other sufficient cause. HRB 84-17, as amended",
      "C9- Insubordination: Intentional disobedience or refusal to accept order, assaulting or",
      "resisting authority, disrespect or use of insulting or abusive language to supervisor"
    ),
    12
  )
  expect_causes(
    "NJLEA0529",
    "N.J.A.C. 4A:2-2.3 (a) General Causes (12) Other sufficient cause HRB 84-17, as amended A1-",
    12,
    prefix = TRUE
  )
})

test_that("agency exceptions apply", {
  # Bergen County Sheriff's Office: the pre-2012 "11 – Other sufficient cause" is (12)
  for (g in causes_of(
    "NJLEA0023",
    "4A:2-2.3(a)6 - Conduct unbecoming a public employee\n4A:2-2.3(a) 11 – Other Sufficient Cause",
    prefix = TRUE
  )) {
    expect_true(all(c(6L, 12L) %in% g))
    expect_false(11L %in% g)
  }
  # Cumberland County DOC: its own outline heading is skipped; its own outline alone is no cause
  expect_causes(
    "NJLEA0177",
    "N.J.A.C. 4A:2-2.3(a): III. Personal Conduct (6) Conduct unbecoming a public employee.",
    6
  )
  expect_causes(
    "NJLEA0177",
    "N.J.A.C. 4A:2-2.3(a): I. Attendance, B. Abandoment without permission for five consecutive days",
    integer(0)
  )
})

test_that("uncited wording doesn't count; the two agencies' numbered lists do", {
  # NJ Juvenile Justice Commission's numbered list
  expect_causes("NJLEA0539", "6. Conduct Unbecoming a Public Employee\n12. Other Sufficient Cause", c(6, 12))
  # Burlington County DOC's unnumbered wording
  expect_causes("NJLEA0094", "Incompetency, Ineffiency, or failure to perform duties", integer(0))
})

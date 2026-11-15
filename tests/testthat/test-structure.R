test_that("discipline has the documented columns and types", {
  d <- md_data("discipline")
  expect_identical(names(d), c(
    "source_row", "year", "agency_id", "officer_rank",
    "officer_first_name", "officer_last_name",
    "terminated", "demoted", "suspended", "days_suspended", "separated_ia_pending",
    "other_sanction", "sustained_charges", "description", "duplicate_row"
  ))
  types <- vapply(d, function(x) class(x)[1], character(1))
  expect_identical(unname(types), c(
    "integer", "integer", "character", "character", "character", "character",
    "logical", "logical", "logical", "integer", "logical",
    "factor", "character", "character", "logical"
  ))
})

test_that("major_discipline_raw is source_row plus 14 text columns", {
  raw <- md_data("major_discipline_raw")
  expect_identical(ncol(raw), 15L)
  expect_identical(names(raw)[1], "source_row")
  expect_identical(raw$source_row, seq_len(nrow(raw)))
  expect_true(all(vapply(raw[-1], is.character, logical(1))))
})

test_that("other_sanction has OAG's six labels", {
  expect_identical(levels(md_data("discipline")$other_sanction), c(
    "Job forfeiture pursuant to N.J.S.A. 2C:51-2(d).",
    "Loss of time",
    "Monetary fine or loss of pay",
    "Oral reprimand or performance notice",
    "Training, coaching, or counseling",
    "Written reprimand or written warning"
  ))
})

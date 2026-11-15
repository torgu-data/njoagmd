test_that("fields that are always filled in have no NA", {
  d <- md_data("discipline")
  for (col in c("year", "agency_id", "officer_rank", "officer_first_name",
                "officer_last_name", "description", "duplicate_row")) {
    expect_false(anyNA(d[[col]]), label = col)
  }
})

test_that("fields not collected in the early years are NA there", {
  d <- md_data("discipline")
  expect_true(all(is.na(d$sustained_charges[d$year == 2020])))
  expect_true(all(is.na(d$separated_ia_pending[d$year <= 2022])))
  expect_true(all(is.na(d$other_sanction[d$year <= 2022])))
})

test_that("days_suspended is non-negative", {
  expect_true(all(md_data("discipline")$days_suspended >= 0, na.rm = TRUE))
})

test_that("placeholders are gone from the charges", {
  charges <- md_data("discipline")$sustained_charges
  expect_false(any(charges %in% c("Not provided", "N/A", "")))
})

test_that("text has only tidied whitespace and no mis-encoded apostrophe", {
  d <- md_data("discipline")
  for (col in c("officer_rank", "officer_first_name", "officer_last_name",
                "sustained_charges", "description")) {
    x <- d[[col]][!is.na(d[[col]])]
    expect_false(any(grepl("[\r\t ]|  |€™", x)), label = col)
    expect_false(any(x != trimws(x)), label = col)
    expect_false(any(grepl("\n\n", x, fixed = TRUE)), label = col)
  }
})

test_that("duplicate_row marks exactly the repeated source rows", {
  d <- md_data("discipline")
  raw <- md_data("major_discipline_raw")
  repeated <- raw$source_row[duplicated(raw[-1])]
  expect_setequal(d$source_row[d$duplicate_row], repeated)
})

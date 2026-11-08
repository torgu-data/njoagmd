test_that("njlea helpers are re-exported", {
  expect_true(all(c("get_agencies", "get_agency_municipalities", "find_agency") %in%
    getNamespaceExports("njoagmd")))
  expect_identical(njoagmd::get_agencies, njlea::get_agencies)
})

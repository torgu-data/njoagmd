# njoagmd 0.1.0

* First release, built from the NJ OAG Major Discipline file covering 2020 to 2025
  (`Major Discipline Data 2020-2025.xlsx`, retrieved 2026-10-31).
* `discipline`: one row per disciplinary action (2,994 rows), with agencies resolved to njlea's
  `agency_id`. The cleaning is described in `vignette("data_cleaning_workbook")`, which is also
  the build script.
* `major_discipline_raw`: the source file exactly as published, as text (3,005 rows).
* Re-exports njlea's `get_agencies()`, `get_agency_municipalities()` and `find_agency()`.

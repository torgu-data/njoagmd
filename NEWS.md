# njoagmd (development version)

* New table `discipline_njac_cause`: where an action's charges cite N.J.A.C. 4A:2-2.3(a),
  the general causes for discipline they cite, one row per action and cause, as a factor of
  the regulation's 12 causes. Most actions have none, and no rows: 527 of 2,994 have at least
  one cause. Read from the citations in `discipline$sustained_charges`; see the vignette's
  section "N.J.A.C. causes".

# njoagmd 0.1.0

* First release, built from the NJ OAG Major Discipline file covering 2020 to 2025
  (`Major Discipline Data 2020-2025.xlsx`, retrieved 2026-10-31).
* `discipline`: one row per disciplinary action (2,994 rows), with agencies resolved to njlea's
  `agency_id`. The cleaning is described in `vignette("data_cleaning_workbook")`, which is also
  the build script.
* `major_discipline_raw`: the source file exactly as published, as text (3,005 rows).
* Re-exports njlea's `get_agencies()`, `get_agency_municipalities()` and `find_agency()`.

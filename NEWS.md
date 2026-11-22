# njoagmd (development version)

* New table `discipline_njac_cause`: where an action's charges cite N.J.A.C. 4A:2-2.3(a),
  the general causes for discipline they cite, one row per action and cause, as a factor of
  the regulation's 12 causes. Most actions have none, and no rows: 527 of 2,994 have at least
  one cause. Read from the citations in `discipline$sustained_charges`; see the vignette's
  section "N.J.A.C. causes".
* New table `discipline_charge_category`: the topics an action's charges are about, one row per
  action and topic, as a factor of 22 topics (abuse of authority, alcohol and drugs, attendance
  and leave, ..., use of force and physical abuse, vehicles and driving) and a fallback,
  "General misconduct (unspecified)", for charges that are only general. Read from all of
  `discipline$sustained_charges`, including the N.J.A.C. causes and New Jersey statutes cited;
  2,500 of the 2,520 actions with charges have at least one row. See the vignette's section
  "Charge categories".

# njoagmd 0.1.0

* First release, built from the NJ OAG Major Discipline file covering 2020 to 2025
  (`Major Discipline Data 2020-2025.xlsx`, retrieved 2026-10-31).
* `discipline`: one row per disciplinary action (2,994 rows), with agencies resolved to njlea's
  `agency_id`. The cleaning is described in `vignette("data_cleaning_workbook")`, which is also
  the build script.
* `major_discipline_raw`: the source file exactly as published, as text (3,005 rows).
* Re-exports njlea's `get_agencies()`, `get_agency_municipalities()` and `find_agency()`.

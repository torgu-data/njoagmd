# data-raw

## Source file

- Source: NJ OAG Major Discipline, https://www.njoag.gov/majordiscipline/
- Box folder: https://njoag.box.com/s/v93zq4oxauyb3bazpbph077fzmb2roje
- File: `Major Discipline Data 2020-2025.xlsx` (Box file id `f_2281726465952`), saved here as
  `Major_Discipline_Data_2020-2025.xlsx`
- Retrieved: 2026-10-31 (by njlea); re-checked unchanged 2026-11-08
- SHA-256: `07ddea20d4b16a246b330084da4e681fefe90753a73b53bcb28ea4acfe3c71f2`
- One sheet (`Major Discipline Data`), 3,005 rows, 14 columns, covering 2020-06-15 to 2025.

The xlsx is **not committed** (`.gitignore`). To get it, run from the package root:

```r
source("data-raw/download_source.R")
```

The Box folder also has per-year files. The combined file above is a corrected superset of
them, so the package uses only the combined file.

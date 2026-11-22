# Download the NJ OAG Major Discipline source file into data-raw/ and check it
# against the SHA-256 the package was last built from. Run from the package root.
#
# The file names individual officers and is gitignored (see data-raw/README.md).
# A checksum mismatch means OAG re-issued the file: compare it with the previous
# copy and record what changed before rebuilding.

url <- paste0(
  "https://njoag.box.com/index.php?rm=box_download_shared_file",
  "&shared_name=v93zq4oxauyb3bazpbph077fzmb2roje",
  "&file_id=f_2281726465952"
)
dest <- "data-raw/Major_Discipline_Data_2020-2025.xlsx"
expected_sha256 <- "07ddea20d4b16a246b330084da4e681fefe90753a73b53bcb28ea4acfe3c71f2"

utils::download.file(url, dest, mode = "wb")
# Hex string with no attributes (openssl >= 2.5 returns a classed raw vector).
actual_sha256 <- paste(as.character(unclass(openssl::sha256(file(dest)))), collapse = "")
if (identical(actual_sha256, expected_sha256)) {
  message("Source unchanged: SHA-256 matches.")
} else {
  warning(
    "Source changed: SHA-256 is ", actual_sha256, ", expected ", expected_sha256,
    ". OAG has re-issued the file; review the differences before rebuilding."
  )
}

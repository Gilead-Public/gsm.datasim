# Build the explorer-data branch contents for the Test Data Explorer.
#
# Usage: Rscript build-explorer-data.R <zips_dir> <out_dir> <releases_tsv> <repo>
#
# <releases_tsv> has one "<tag>\t<created>" line per data-* release. Each
# <zips_dir>/<tag>.zip is a test data bundle. Every object listed in the
# bundle's snapshot.json is read from its RDS (the same files gsm.core loads)
# and written as JSON. lSource is a list of tables, so each table is written
# separately.
#
# Output layout:
#   releases.json                 index of releases, newest first
#   <tag>/snapshot.json           copied from the bundle
#   <tag>/objects.json            object -> table metadata (rows, columns, column names, file)
#   <tag>/<object>.json           one data frame
#   <tag>/lSource/<table>.json    one lSource table
#
# Each table file is {"nrow": n, "columns": [{"name", "type", "values"}]}, where
# "type" is the R class of the column and "values" holds the column's values.

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 4)
zips_dir <- args[[1]]
out_dir <- args[[2]]
releases_tsv <- args[[3]]
repo <- args[[4]]

write_json <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  jsonlite::write_json(
    x,
    path,
    auto_unbox = TRUE,
    na = "null",
    null = "null",
    digits = NA,
    POSIXt = "ISO8601",
    Date = "ISO8601",
    factor = "string"
  )
}

table_json <- function(df) {
  df <- as.data.frame(df)
  list(
    nrow = nrow(df),
    columns = lapply(names(df), function(nm) {
      x <- df[[nm]]
      if (is.factor(x)) {
        x <- as.character(x)
      }
      list(name = nm, type = class(df[[nm]])[[1]], values = I(x))
    })
  )
}

table_meta <- function(df, file) {
  # Column names let the explorer compare releases without downloading tables.
  list(nrow = nrow(df), ncol = ncol(df), columns = I(names(df)), file = file)
}

releases <- utils::read.delim(
  releases_tsv,
  header = FALSE,
  col.names = c("tag", "created"),
  colClasses = "character"
)

index <- list()
for (i in seq_len(nrow(releases))) {
  tag <- releases$tag[[i]]
  zip <- file.path(zips_dir, paste0(tag, ".zip"))
  if (!file.exists(zip)) {
    message("::warning::", tag, " has no ", tag, ".zip; skipping.")
    next
  }
  tmp <- tempfile(tag)
  utils::unzip(zip, exdir = tmp)
  snapshot_file <- file.path(tmp, "snapshot.json")
  if (!file.exists(snapshot_file)) {
    message("::warning::", tag, " has no snapshot.json; skipping.")
    next
  }
  snapshot <- jsonlite::read_json(snapshot_file)
  rel_dir <- file.path(out_dir, tag)
  dir.create(rel_dir, recursive = TRUE, showWarnings = FALSE)
  file.copy(snapshot_file, file.path(rel_dir, "snapshot.json"))

  objects <- list()
  for (obj in names(snapshot$objects)) {
    file <- snapshot$objects[[obj]]$file
    # Format-1 snapshots also list the CSV copies; gsm.core objects are the RDS files.
    if (!grepl("[.]rds$", file)) {
      next
    }
    value <- readRDS(file.path(tmp, file))
    if (is.data.frame(value)) {
      file <- paste0(obj, ".json")
      write_json(table_json(value), file.path(rel_dir, file))
      objects[[obj]] <- c(list(type = "table"), table_meta(value, file))
    } else if (is.list(value) && all(vapply(value, is.data.frame, logical(1)))) {
      tables <- list()
      for (nm in names(value)) {
        file <- file.path(obj, paste0(nm, ".json"))
        write_json(table_json(value[[nm]]), file.path(rel_dir, file))
        tables[[nm]] <- table_meta(value[[nm]], file)
      }
      objects[[obj]] <- list(type = "list", tables = tables)
    } else {
      message("::warning::", tag, "/", obj, " is not a data frame or list of data frames; skipping.")
    }
  }
  write_json(list(objects = objects), file.path(rel_dir, "objects.json"))
  unlink(tmp, recursive = TRUE)

  index[[length(index) + 1]] <- list(
    tag = tag,
    created = releases$created[[i]],
    url = sprintf("https://github.com/%s/releases/tag/%s", repo, tag)
  )
  message(tag, ": ", length(objects), " objects")
}

index <- index[order(vapply(index, `[[`, "", "created"), decreasing = TRUE)]
write_json(list(repo = repo, releases = index), file.path(out_dir, "releases.json"))
message("Releases: ", length(index))

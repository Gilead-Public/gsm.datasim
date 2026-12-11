# explorer-data

Generated data for the gsm.datasim Test Data Explorer (pkgdown site, `testdata-explorer/`).

**Do not commit to or open PRs from this branch.** The explorer-data workflow
(.github/workflows/explorer-data.yaml) rebuilds it from scratch and force-pushes a
single orphan commit, so history is never kept.

- `releases.json`: index of `data-*` releases, newest first.
- `<tag>/snapshot.json`: the bundle's snapshot.json.
- `<tag>/objects.json`: each object's tables, with rows, columns and file.
- `<tag>/<object>.json`: one gsm.core object (for example `reportingResults_country`).
- `<tag>/lSource/<table>.json`: one table of `lSource` (for example `Raw_SUBJ`).

Table files are column-oriented: `{"nrow": n, "columns": [{"name", "type", "values"}]}`,
where `type` is the R class of the column. Built from the bundle's RDS files.

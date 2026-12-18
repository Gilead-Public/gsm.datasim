#' Build the shared gsm test data bundle
#'
#' Generate shared example data and write it to disk with a `snapshot.json`
#' describing the build.
#'
#' The pipeline is:
#'
#' 1. Simulate raw data at the configured snapshot dates using the config's
#'    seed and parameters, for config `domains` plus `raw_domains`.
#' 2. Set `Raw_SITE$site_status` to `"Active"` on every snapshot.
#' 3. Map each snapshot with `gsm.mapping::Ingest()` and the `gsm.mapping`
#'    mapping workflows (config `domains` plus `extra_mappings`).
#' 4. Run every `gsm.kri` metric workflow, including inactive ones (so the
#'    example reports show them), and the `gsm.qtl` metrics.
#' 5. Run the `gsm.reporting` workflows, giving each snapshot the results of
#'    the earlier ones so its change columns are filled, then stamp
#'    `SnapshotDate` from `snapshot_dates` onto `Reporting_Results` and
#'    `Reporting_Bounds`.
#' 6. Combine reporting tables across snapshots and split them by group level.
#' 7. Simulate `reportingActionLog` from the site-level reporting tables: one
#'    frozen [simulate_action_log_reviews()] extraction per snapshot date.
#' 8. Write CSVs of the `kri0001` and `cou0001` analytics (`Analysis_Input` and
#'    `Analysis_Summary`) from the final snapshot, of the 12 `reporting*`
#'    tables, and of `reportingActionLog`.
#' 9. Write RDS files of `lSource` (the final raw snapshot) and of 15 tables
#'    read back from those CSVs.
#'
#' Rows are sorted on explicit keys so identical inputs always produce
#' byte-identical files.
#'
#' @section Local test data builder:
#' This function is also gsm.core's local test data builder. When installed gsm
#' packages don't match a published build and at least one is local, gsm.core
#' calls `build_testdata_bundle(output_dir, overwrite = TRUE, allow_local =
#' TRUE)` via the `gsm.testdata_builder` option and caches the result. Run
#' [use_gsm_datasim()] to set that option in your `.Rprofile`.
#'
#' @section Layout:
#' ```
#' <output_dir>/
#'   snapshot.json
#'   analytics{Input,Summary}{,_country}.csv
#'   reporting{Results,Groups,Bounds,Metrics}{,_country,_study}.csv
#'   reportingActionLog.csv
#'   lSource.rds
#'   analytics{Input,Summary}.rds
#'   reporting{Results,Groups,Bounds,Metrics}{,_country,_study}.rds
#'   reportingActionLog.rds
#' ```
#'
#' @section Snapshot:
#' `snapshot.json` uses gsm.core's refresh snapshot format (version 2), written
#' by [gsm.core::write_snapshot_json()]: `refresh_snapshot`, `key`
#' (`"sha256:<fingerprint>"`), `created`, `objects` (each `.rds` file with the
#' [gsm.core::fresh_digest()] of its R object), and `packages` (installed
#' `version` and `remote_sha` of each pipeline package, including gsm.core).
#' gsm-specific details live under `metadata`: `fingerprint`, `inputs_hash`,
#' `simulation`, `r_version`, and `size`. CSVs are a convenience copy: they
#' stay in the bundle (always written with LF line endings) but are not in
#' `objects` or the fingerprint.
#'
#' The bundle records only what built it, not when or where it was built or
#' how it is published; release tags and run provenance belong to the release.
#'
#' * `fingerprint` is [gsm.core::fresh_fingerprint()] of the object digests, so
#'   two builds with identical data share a fingerprint (and `key`) regardless
#'   of build time, origin, R version, or RDS compression.
#' * `inputs_hash` is [gsm.core::fresh_inputs_hash()] of `packages`: the
#'   SHA-256 of the UTF-8 text formed by one `"<package> <version>
#'   <remote_sha>"` line per entry (a missing `remote_sha` written as `NA`),
#'   sorted by package name in C-locale order and joined with `"\n"` (no
#'   trailing newline). Consumers can compute it from their installed packages
#'   to look up the matching bundle.
#'
#' @param output_dir Directory to write the bundle into. Created if needed.
#' @param config A config list or path to a YAML file; see
#'   [read_testdata_config()]. Defaults to the checked-in config.
#' @param overwrite If `FALSE` (default), error when `output_dir` exists and is
#'   not empty. If `TRUE`, replace the contents of `output_dir`. The bundle is
#'   built in a [tempdir()] subdirectory and copied into `output_dir` only once
#'   complete, so a failed build leaves the existing bundle untouched. If
#'   `output_dir` is `tempdir()` itself, the bundle is written to
#'   `file.path(tempdir(), "testdata-bundle")` instead; ancestors of
#'   `tempdir()` are rejected.
#' @param allow_local If `FALSE` (default), error when any pipeline package
#'   lacks a `RemoteSha` (a local or uncommitted install). Set `TRUE` only for
#'   local builds that won't be published.
#'
#' @returns The snapshot description (a list), invisibly.
#'
#' @examples
#' \dontrun{
#' build_testdata_bundle("bundle")
#' }
#' @export
build_testdata_bundle <- function(
  output_dir,
  config = read_testdata_config(),
  overwrite = FALSE,
  allow_local = FALSE
) {
  if (
    missing(output_dir) || !is.character(output_dir) || length(output_dir) != 1
  ) {
    cli::cli_abort("{.arg output_dir} must be a single directory path.")
  }
  if (!isTRUE(overwrite) && !isFALSE(overwrite)) {
    cli::cli_abort("{.arg overwrite} must be {.code TRUE} or {.code FALSE}.")
  }
  if (!isTRUE(allow_local) && !isFALSE(allow_local)) {
    cli::cli_abort("{.arg allow_local} must be {.code TRUE} or {.code FALSE}.")
  }
  rlang::check_installed(
    pkg = setdiff(.bundle_packages, "gsm.datasim"),
    reason = "to build the test data bundle."
  )
  config <- read_testdata_config(config)
  packages <- .check_package_versions(allow_local)
  target <- .resolve_output_dir(output_dir)
  .check_output_dir(target, overwrite)
  # Build in a private tempdir() subdirectory and only replace target's
  # contents once the bundle is complete, so failures keep the old bundle.
  workspace <- .bundle_workspace()
  on.exit(.cleanup_workspace(workspace), add = TRUE)
  output_dir <- file.path(workspace, "staging")

  snapshots <- .simulate_bundle_snapshots(config)
  workflows <- .bundle_workflows(config)

  pipeline <- list()
  previous <- NULL
  for (i in seq_along(snapshots)) {
    pipeline[[i]] <- .run_bundle_pipeline(
      snapshots[[i]],
      workflows,
      config$snapshot_dates[[i]],
      previous
    )
    previous <- dplyr::bind_rows(
      previous,
      pipeline[[i]]$reporting$Reporting_Results
    )
  }
  final <- length(pipeline)

  analyzed <- pipeline[[final]]$analyzed
  analytics <- list(
    analyticsSummary = analyzed$Analysis_kri0001$Analysis_Summary,
    analyticsInput = analyzed$Analysis_kri0001$Analysis_Input,
    analyticsSummary_country = analyzed$Analysis_cou0001$Analysis_Summary,
    analyticsInput_country = analyzed$Analysis_cou0001$Analysis_Input
  )
  combined <- .combine_reporting(lapply(pipeline, `[[`, "reporting"))
  reporting <- .split_reporting(combined)
  .write_csvs(
    c(
      lapply(analytics, .sort_reporting, name = "analytics"),
      reporting,
      list(
        reportingActionLog = .sort_reporting(
          .bundle_action_log(reporting),
          "reportingActionLog"
        )
      )
    ),
    output_dir
  )

  data_objects <- c(
    list(lSource = snapshots[[final]]),
    lapply(
      stats::setNames(nm = .bundle_data_names),
      .read_bundle_csv,
      dir = output_dir
    )
  )
  .write_rds(data_objects, output_dir)

  args <- .build_snapshot_args(
    output_dir,
    config,
    allow_local,
    packages,
    objects = data_objects
  )
  snapshot <- do.call(gsm.core::write_snapshot_json, args)
  .publish_bundle(output_dir, target, workspace)
  invisible(snapshot)
}

#' Check the bundle output directory
#'
#' @param output_dir Directory to write the bundle into.
#' @param overwrite If `FALSE`, error when `output_dir` is not empty.
#' @returns `output_dir`, invisibly.
#' @keywords internal
.check_output_dir <- function(output_dir, overwrite) {
  contents <- list.files(output_dir, all.files = TRUE, no.. = TRUE)
  if (length(contents) > 0 && !overwrite) {
    cli::cli_abort(c(
      "{.arg output_dir} is not empty: {.path {output_dir}}.",
      i = "Use {.code overwrite = TRUE} to replace its contents."
    ))
  }
  invisible(output_dir)
}

#' Resolve the bundle output directory
#'
#' Paths are compared after canonicalization so case, short names, symlinks,
#' and separators don't hide a match. `tempdir()` itself is redirected to a
#' `testdata-bundle` subdirectory, since it holds unrelated files that
#' overwriting must not touch. Ancestors of `tempdir()` are rejected because
#' replacing their contents would delete the session's temporary files
#' (including the build workspace).
#'
#' @param output_dir Requested output directory.
#' @returns The directory to publish into.
#' @keywords internal
.resolve_output_dir <- function(output_dir) {
  out <- .canonical_path(output_dir)
  tmp <- .canonical_path(tempdir())
  if (identical(out, tmp)) {
    output_dir <- file.path(tempdir(), "testdata-bundle")
    cli::cli_inform(
      "Writing the bundle to {.path {output_dir}} to keep {.fn tempdir} clean."
    )
    return(output_dir)
  }
  if (fs::path_has_parent(tmp, out)) {
    cli::cli_abort(c(
      "{.arg output_dir} must not contain {.fn tempdir}: {.path {output_dir}}.",
      i = "Use {.code tempdir()} or a subdirectory of it instead."
    ))
  }
  output_dir
}

#' Canonicalize a path for comparison
#'
#' Resolves the deepest existing ancestor with [fs::path_real()] and appends
#' the remaining components; case-folded on Windows.
#'
#' @param path A path, which need not exist.
#' @returns A single normalized path string.
#' @keywords internal
.canonical_path <- function(path) {
  path <- fs::path_norm(fs::path_abs(path))
  rest <- character()
  while (!fs::dir_exists(path) && !identical(fs::path_dir(path), path)) {
    rest <- c(fs::path_file(path), rest)
    path <- fs::path_dir(path)
  }
  out <- as.character(fs::path_norm(
    do.call(fs::path, as.list(c(fs::path_real(path), rest)))
  ))
  if (.Platform$OS.type == "windows") tolower(out) else out
}

#' Create the private build workspace
#'
#' A single `tempdir()` subdirectory holding `staging/` (the new bundle) and
#' `backup/` (the previous bundle while publishing), so nothing is written
#' loose in the `tempdir()` root.
#'
#' @returns Path to the workspace.
#' @keywords internal
.bundle_workspace <- function() {
  workspace <- tempfile("gsm.datasim-bundle-")
  dir.create(file.path(workspace, "staging"), recursive = TRUE)
  dir.create(file.path(workspace, "backup"))
  workspace
}

#' Remove the build workspace unless it holds an unrestored backup
#'
#' @param workspace Path from [.bundle_workspace()].
#' @returns `NULL`, invisibly.
#' @keywords internal
.cleanup_workspace <- function(workspace) {
  if (!file.exists(file.path(workspace, "KEEP"))) {
    unlink(workspace, recursive = TRUE)
  }
  invisible(NULL)
}

#' List a directory's contents
#'
#' @param dir A directory.
#' @returns Full paths of its files and subdirectories (including hidden).
#' @keywords internal
.dir_contents <- function(dir) {
  list.files(dir, all.files = TRUE, no.. = TRUE, full.names = TRUE)
}

#' Copy files and directories into a directory
#'
#' @param from Paths to copy.
#' @param to Destination directory.
#' @returns `TRUE` if every copy succeeded.
#' @keywords internal
.copy_into <- function(from, to) {
  all(file.copy(from, to, recursive = TRUE, copy.date = TRUE))
}

#' Replace the bundle output directory's contents
#'
#' Copies (rather than renames, since `tempdir()` may be on another volume)
#' the staged files into `output_dir`, replacing its contents but not the
#' directory itself. Existing contents are backed up to the workspace first
#' and restored if the copy fails. If restoring also fails, the workspace is
#' kept and the error reports where the backup is.
#'
#' @param staging Completed staging directory.
#' @param output_dir Final bundle directory.
#' @param workspace Workspace from [.bundle_workspace()].
#' @returns `output_dir`, invisibly.
#' @keywords internal
.publish_bundle <- function(staging, output_dir, workspace) {
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  backup <- file.path(workspace, "backup")
  old <- .dir_contents(output_dir)
  if (length(old) && !.copy_into(old, backup)) {
    cli::cli_abort(
      "Could not back up the existing bundle at {.path {output_dir}}."
    )
  }
  # Retain the backup until publishing or restoring succeeds, so errors or
  # interrupts after the originals are deleted never lose the only copy.
  keep <- file.path(workspace, "KEEP")
  file.create(keep)
  unlink(old, recursive = TRUE)
  copied <- .try_copy_into(.dir_contents(staging), output_dir)
  if (copied) {
    unlink(keep)
    return(invisible(output_dir))
  }
  unlink(.dir_contents(output_dir), recursive = TRUE)
  if (!.try_copy_into(.dir_contents(backup), output_dir)) {
    cli::cli_abort(c(
      "Could not write the new bundle or restore the old one to {.path {output_dir}}.",
      i = "The previous bundle is backed up in {.path {backup}}."
    ))
  }
  unlink(keep)
  cli::cli_abort(c(
    "Could not write the new bundle to {.path {output_dir}}.",
    i = "The previous bundle was restored."
  ))
}

#' Copy into a directory, treating errors and interrupts as failure
#'
#' @inheritParams .copy_into
#' @returns `TRUE` if every copy succeeded, otherwise `FALSE`.
#' @keywords internal
.try_copy_into <- function(from, to) {
  tryCatch(
    isTRUE(.copy_into(from, to)),
    error = function(e) FALSE,
    interrupt = function(e) FALSE
  )
}

#' Read a test data bundle snapshot description
#'
#' Reads the `snapshot.json` written by [build_testdata_bundle()].
#'
#' @param path A bundle directory (`output_dir`) or a path to
#'   `snapshot.json`.
#' @returns The parsed snapshot list.
#' @export
read_testdata_snapshot <- function(path) {
  if (dir.exists(path)) {
    path <- file.path(path, "snapshot.json")
  }
  jsonlite::read_json(path, simplifyVector = TRUE)
}

#' Read one object from a test data bundle
#'
#' Looks `name` up in the bundle's `snapshot.json`, reads it with [readRDS()],
#' and verifies the object against its [gsm.core::fresh_digest()]. CSV copies
#' (e.g. `"reportingResults.csv"`) are not in `objects`; they are read with the
#' bundle's standard column types (`GroupID` character, `SnapshotDate` Date)
#' without verification.
#'
#' @param path A bundle directory.
#' @param name An object name such as `"reportingResults"`, or a CSV file name
#'   such as `"reportingResults.csv"`.
#' @returns The object.
#' @export
read_testdata_object <- function(path, name) {
  if (grepl("[.]csv$", name)) {
    file <- file.path(path, name)
    if (!file.exists(file)) {
      cli::cli_abort("{.path {file}} does not exist.")
    }
    return(.read_bundle_csv(sub("[.]csv$", "", basename(name)), dirname(file)))
  }
  snapshot <- read_testdata_snapshot(path)
  entry <- snapshot$objects[[name]]
  if (is.null(entry)) {
    cli::cli_abort("{.val {name}} is not in the snapshot at {.path {path}}.")
  }
  file <- file.path(path, entry$file)
  value <- readRDS(file)
  actual <- gsm.core::fresh_digest(value)
  if (!identical(tolower(actual), tolower(entry$digest %||% ""))) {
    cli::cli_abort(c(
      "Digest mismatch for {.path {file}}.",
      i = "Expected {.val {entry$digest}}, got {.val {actual}}."
    ))
  }
  value
}

# ---- pipeline ---------------------------------------------------------------

.bundle_packages <- c(
  "gsm.datasim",
  "gsm.core",
  "gsm.mapping",
  "gsm.kri",
  "gsm.qtl",
  "gsm.reporting",
  "workr"
)

#' Simulate raw snapshots for the bundle
#'
#' Simulates raw data under the config seed without changing the caller's RNG
#' state, then marks every site Active.
#'
#' @param config A validated config from [read_testdata_config()].
#' @returns Unnamed list of raw-data snapshots.
#' @keywords internal
.simulate_bundle_snapshots <- function(config) {
  rlang::check_installed("withr", reason = "to simulate the test data bundle.")
  # Pin RNG kinds so the bundle doesn't depend on the caller's RNGkind().
  withr::local_seed(
    config$seed,
    .rng_kind = "Mersenne-Twister",
    .rng_normal_kind = "Inversion",
    .rng_sample_kind = "Rejection"
  )
  domains <- c(config$domains, config$raw_domains)
  validate_study_inputs(config$participants, config$sites, config$snapshots, domains)
  snapshots <- .generate_study_snapshots_at_dates(
    study_id = config$study_id,
    participants = config$participants,
    sites = config$sites,
    start_dates = config$snapshot_dates - 28,
    snapshot_width = parse_interval_to_snapshot_width(config$interval),
    mappings = ensure_core_mappings(domains)
  )
  snapshots <- unname(snapshots)
  # mark every site Active so all sites appear in reports.
  lapply(snapshots, function(snap) {
    snap$Raw_SITE$site_status <- "Active"
    snap
  })
}

#' Assemble the bundle workflows
#'
#' Loads mapping, metric (including inactive gsm.kri metrics), and reporting
#' workflows, with step names namespace-qualified.
#'
#' @param config A validated config from [read_testdata_config()].
#' @returns List with `mappings`, `spec`, `metrics`, and `reporting`.
#' @keywords internal
.bundle_workflows <- function(config) {
  mappings <- workr::MakeWorkflowList(
    strNames = c(config$domains, config$extra_mappings),
    strPath = "workflow/1_mappings",
    strPackage = "gsm.mapping"
  )
  # Inactive metrics (e.g. kri0007 / cou0007) are included so the example
  # reports show them.
  metrics <- c(
    workr::MakeWorkflowList(
      strPath = "workflow/2_metrics",
      strPackage = "gsm.kri",
      bActiveOnly = FALSE
    ),
    workr::MakeWorkflowList(
      strPath = "workflow/2_metrics",
      strPackage = "gsm.qtl"
    )
  )
  list(
    mappings = .qualify_workflow_steps(mappings, "gsm.mapping"),
    spec = CombineSpecs(mappings),
    metrics = .qualify_workflow_steps(metrics, c("gsm.kri", "gsm.qtl")),
    reporting = .qualify_workflow_steps(
      workr::MakeWorkflowList(
        strPath = "workflow/3_reporting",
        strPackage = "gsm.reporting"
      ),
      "gsm.reporting"
    )
  )
}

#' Namespace-qualify workflow step names
#'
#' Workflow YAML may reference step functions without a namespace (e.g.
#' `Analyze_NormalApprox`), which workr resolves from the search path. Rather
#' than attaching packages, each bare name is resolved through the namespaces
#' of `packages` and rewritten as `owner::fn`.
#'
#' @param workflows List of workflows.
#' @param packages Packages whose namespaces are searched for step functions.
#' @returns `workflows` with qualified step names.
#' @keywords internal
.qualify_workflow_steps <- function(workflows, packages) {
  qualify <- function(name) {
    if (grepl("::", name, fixed = TRUE)) {
      return(name)
    }
    for (pkg in packages) {
      ns <- asNamespace(pkg)
      if (!exists(name, envir = ns, mode = "function")) {
        next
      }
      fn_env <- environment(get(name, envir = ns, mode = "function"))
      owner <- if (is.null(fn_env)) "base" else environmentName(fn_env)
      if (owner %in% c("base", "R_GlobalEnv", "")) {
        return(name)
      }
      return(paste0(owner, "::", name))
    }
    name
  }
  lapply(workflows, function(wf) {
    wf$steps <- lapply(wf$steps, function(step) {
      step$name <- qualify(step$name)
      step
    })
    wf
  })
}

#' Metric workflows the simulated data can run
#'
#' Drops metric workflows whose spec declares an input that no mapping
#' produces and that isn't a `Mapped_*` domain, such as gsm.kri's `srs0002`,
#' which scores a persisted `Analysis_Summary` against a `Reporting_ActionLog`.
#' A missing `Mapped_*` input is kept so the run still fails loudly on a
#' simulation gap.
#'
#' @param metrics Named list of metric workflows.
#' @param mapped Named list of mapped domains.
#' @returns `metrics` without the workflows that can't run.
#' @keywords internal
.runnable_metric_workflows <- function(metrics, mapped) {
  runnable <- vapply(metrics, function(wf) {
    spec <- if (is.list(wf)) wf$spec else NULL
    missing <- setdiff(names(spec), names(mapped))
    length(missing) == 0L || any(startsWith(missing, "Mapped_"))
  }, logical(1))
  if (!all(runnable)) {
    skipped <- names(metrics)[!runnable]
    cli::cli_inform(
      "Skipping metric workflow{?s} with inputs the simulated data doesn't provide: {.val {skipped}}."
    )
  }
  metrics[runnable]
}

#' Run the bundle pipeline for one snapshot
#'
#' Ingests raw data, then runs mapping, metric, and reporting workflows and
#' stamps `SnapshotDate` on reporting Results and Bounds.
#'
#' @param raw A raw-data snapshot.
#' @param workflows Output of `.bundle_workflows()`.
#' @param snapshot_date Snapshot `Date`.
#' @param previous `Reporting_Results` of the earlier snapshots, or `NULL` for
#'   the first one. The reporting workflows calculate each row's change from
#'   the previous snapshot against these.
#' @returns List with `mapped`, `analyzed`, and `reporting`.
#' @keywords internal
.run_bundle_pipeline <- function(raw, workflows, snapshot_date, previous = NULL) {
  lRaw <- gsm.mapping::Ingest(raw, workflows$spec)
  mapped <- workr::RunWorkflows(workflows$mappings, lRaw)
  metrics <- .runnable_metric_workflows(workflows$metrics, mapped)
  analyzed <- workr::RunWorkflows(
    metrics,
    c(mapped, list(lWorkflows = metrics))
  )
  reporting <- workr::RunWorkflows(
    workflows$reporting,
    c(
      mapped,
      list(
        lAnalyzed = analyzed,
        lWorkflows = metrics,
        # The change is taken from the snapshot dated just before this one.
        dSnapshotDate = snapshot_date,
        Reporting_Results_Longitudinal = previous
      )
    )
  )
  reporting$Reporting_Results$SnapshotDate <- snapshot_date
  reporting$Reporting_Bounds$SnapshotDate <- snapshot_date
  list(mapped = mapped, analyzed = analyzed, reporting = reporting)
}

#' Combine reporting tables across snapshots
#'
#' Results and Bounds accumulate across snapshots; Groups and Metrics describe
#' the final snapshot.
#'
#' @param reporting List of per-snapshot reporting outputs.
#' @returns List with the four combined `Reporting_*` tables.
#' @keywords internal
.combine_reporting <- function(reporting) {
  final <- reporting[[length(reporting)]]
  list(
    Reporting_Results = dplyr::bind_rows(lapply(
      reporting,
      `[[`,
      "Reporting_Results"
    )),
    Reporting_Groups = final$Reporting_Groups,
    Reporting_Bounds = dplyr::bind_rows(lapply(
      reporting,
      `[[`,
      "Reporting_Bounds"
    )),
    Reporting_Metrics = final$Reporting_Metrics
  )
}

#' Split combined reporting tables by group level
#'
#' Results and Metrics split by `GroupLevel`; Groups keep Study rows plus the
#' rows for each level; Bounds split by `MetricID` prefix (`Analysis_kri`,
#' `Analysis_cou`, `Analysis_qtl`). Type rules are applied (`GroupID` character,
#' `SnapshotDate` Date) and each table is sorted with `.sort_reporting()`.
#'
#' @param combined List with `Reporting_Results`, `Reporting_Groups`,
#'   `Reporting_Bounds`, and `Reporting_Metrics`.
#' @returns Named list of the 12 `reporting*` objects.
#' @keywords internal
.split_reporting <- function(combined) {
  levels <- list(
    list(suffix = "", level = "Site", prefix = "Analysis_kri"),
    list(suffix = "_country", level = "Country", prefix = "Analysis_cou"),
    list(suffix = "_study", level = "Study", prefix = "Analysis_qtl")
  )
  out <- list()
  for (lv in levels) {
    tables <- list(
      reportingResults = combined$Reporting_Results[
        combined$Reporting_Results$GroupLevel == lv$level,
        ,
        drop = FALSE
      ],
      reportingGroups = combined$Reporting_Groups[
        combined$Reporting_Groups$GroupLevel %in% unique(c("Study", lv$level)),
        ,
        drop = FALSE
      ],
      reportingBounds = combined$Reporting_Bounds[
        startsWith(combined$Reporting_Bounds$MetricID, lv$prefix),
        ,
        drop = FALSE
      ],
      reportingMetrics = combined$Reporting_Metrics[
        combined$Reporting_Metrics$GroupLevel == lv$level,
        ,
        drop = FALSE
      ]
    )
    names(tables) <- paste0(names(tables), lv$suffix)
    for (nm in names(tables)) {
      out[[nm]] <- .sort_reporting(.apply_reporting_types(tables[[nm]]), nm)
    }
  }
  out
}

#' Apply reporting column types
#'
#' Coerces `GroupID` to character and `SnapshotDate` to `Date` when present.
#'
#' @param x A data frame.
#' @returns `x` with coerced types and reset row names.
#' @keywords internal
.apply_reporting_types <- function(x) {
  if ("GroupID" %in% names(x)) {
    x$GroupID <- as.character(x$GroupID)
  }
  if ("SnapshotDate" %in% names(x)) {
    x$SnapshotDate <- as.Date(x$SnapshotDate)
  }
  rownames(x) <- NULL
  x
}

#' Simulate the bundle's ActionLog
#'
#' Builds `reportingActionLog` from the build's own site-level KRI results, so
#' it always describes the reporting data it ships with. Each snapshot date is
#' a frozen extraction: [simulate_action_log_reviews()] sees only results up to
#' that date. Extractions are stacked, their action IDs made consistent with
#' [.stabilize_action_ids()], and their lifecycle dates frozen with
#' [.freeze_action_log_lifecycle()]. Metric labels come from `reportingMetrics`;
#' site labels (`InvestigatorLastName`) and countries from `reportingGroups`.
#'
#' RNG kinds are pinned (the simulator seeds itself with [set.seed()]) and the
#' caller's RNG state is restored.
#'
#' @param reporting Output of [.split_reporting()]; uses `reportingResults`,
#'   `reportingMetrics`, and `reportingGroups`.
#' @returns An ActionLog data frame (zero rows when nothing is flagged).
#' @keywords internal
.bundle_action_log <- function(reporting) {
  rlang::check_installed("withr", reason = "to simulate the bundle ActionLog.")
  results <- reporting$reportingResults
  metrics <- reporting$reportingMetrics
  groups <- reporting$reportingGroups

  eligible <- results[
    results$GroupLevel == "Site" & startsWith(results$MetricID, "Analysis_kri"),
    c("StudyID", "SnapshotDate", "GroupLevel", "GroupID", "MetricID", "Flag"),
    drop = FALSE
  ]
  eligible$SnapshotDate <- as.Date(eligible$SnapshotDate)
  eligible$GroupID <- as.character(eligible$GroupID)
  eligible <- eligible[
    order(
      eligible$SnapshotDate,
      eligible$GroupID,
      eligible$MetricID,
      method = "radix"
    ),
    ,
    drop = FALSE
  ]
  rownames(eligible) <- NULL

  metric <- match(eligible$MetricID, metrics$MetricID)
  eligible$MetricLabel <- as.character(.bundle_col(metrics, "Metric")[metric])
  eligible$MetricAbbreviation <- as.character(
    .bundle_col(metrics, "Abbreviation")[metric]
  )
  site_param <- function(param) {
    rows <- groups[
      groups$GroupLevel == "Site" & groups$Param == param,
      ,
      drop = FALSE
    ]
    as.character(.bundle_col(rows, "Value")[
      match(eligible$GroupID, as.character(rows$GroupID))
    ])
  }
  eligible$GroupLabel <- site_param("InvestigatorLastName")
  eligible$Country <- site_param("Country")

  extraction_dates <- sort(unique(eligible$SnapshotDate))
  if (!length(extraction_dates)) {
    return(.empty_action_log_data(.action_log_types))
  }
  # The simulator calls set.seed(); pin the kinds it draws with and restore
  # the caller's RNG state afterwards. The seed itself is overridden.
  withr::local_seed(
    134,
    .rng_kind = "Mersenne-Twister",
    .rng_normal_kind = "Inversion",
    .rng_sample_kind = "Rejection"
  )
  extractions <- lapply(extraction_dates, function(extraction_date) {
    simulate_action_log_reviews(
      df_results = eligible[eligible$SnapshotDate <= extraction_date, ,
        drop = FALSE
      ],
      extraction_date = extraction_date,
      work_item_id_start = 900001L
    )
  })
  action_log <- .freeze_action_log_lifecycle(
    .stabilize_action_ids(do.call(rbind, extractions))
  )

  labels <- unique(eligible[c("GroupID", "GroupLabel")])
  action_log$GroupLabel <- labels$GroupLabel[
    match(action_log$GroupID, labels$GroupID)
  ]
  rownames(action_log) <- NULL
  action_log
}

#' Get a column, or `NA`s when it's absent
#'
#' @param x A data frame.
#' @param name Column name.
#' @returns `x[[name]]`, or `NA` repeated `nrow(x)` times.
#' @keywords internal
.bundle_col <- function(x, name) {
  if (name %in% names(x)) x[[name]] else rep(NA, nrow(x))
}

# ---- sorting ---------------

.study_param_order <- c(
  "studyid",
  "nickname",
  "protocol_title",
  "status",
  "num_plan_site",
  "num_plan_subj",
  "act_fpfv",
  "est_fpfv",
  "est_lplv",
  "est_lpfv",
  "db_lock_dt",
  "therapeutic_area",
  "protocol_indication",
  "phase",
  "product",
  "SiteTarget",
  "ParticipantTarget",
  "ParticipantCount",
  "SiteCount",
  "PercentSitesActivated",
  "SiteActivation",
  "PercentParticipantsEnrolled",
  "ParticipantEnrollment"
)

#' Rank MetricIDs naturally
#'
#' Orders e.g. kri0001 < kri0007 < kri0007-2 < kri0020a, with srs metrics last.
#'
#' @param id Character vector of MetricIDs.
#' @returns Integer rank for each element of `id`.
#' @keywords internal
.metric_rank <- function(id) {
  ids <- unique(id)
  core <- sub("^.*_", "", ids)
  prefix <- sub("[0-9].*$", "", core)
  num <- suppressWarnings(as.numeric(sub("^[^0-9]*([0-9]+).*$", "\\1", core)))
  suffix <- sub("^[^0-9]*[0-9]+", "", core)
  ord <- order(prefix == "srs", prefix, num, suffix, ids, method = "radix")
  match(id, ids[ord])
}

#' Sort a bundle table on explicit keys
#'
#' Sort a table so reruns never produce row-order-only diffs. Reporting
#' Metrics/Results/Bounds/Groups use curated keys (natural `MetricID` rank with
#' `srs` last, `SnapshotDate` descending, curated Study `Param` order); the
#' ActionLog is sorted by extraction, snapshot, group, metric, signal, and
#' action, then every column; anything else is sorted on every column.
#'
#' @param x A data frame.
#' @param name Table name, e.g. `"reportingResults_country"` or
#'   `"Reporting_Results"`.
#' @returns `x`, reordered.
#' @keywords internal
.sort_reporting <- function(x, name) {
  # "Reporting_Results" and "reportingResults_country" both map to "results".
  kind <- sub("^reporting_?([a-z]+).*$", "\\1", tolower(name))
  ord <- switch(
    kind,
    metrics = order(.metric_rank(x$MetricID), method = "radix"),
    results = order(
      .metric_rank(x$MetricID),
      -as.numeric(as.Date(x$SnapshotDate)),
      x$GroupLevel,
      x$GroupID,
      method = "radix"
    ),
    bounds = order(
      .metric_rank(x$MetricID),
      -as.numeric(as.Date(x$SnapshotDate)),
      x$Threshold,
      x$Denominator,
      method = "radix"
    ),
    groups = order(
      x$GroupLevel,
      x$GroupID,
      ifelse(
        x$GroupLevel == "Study",
        match(x$Param, .study_param_order),
        NA_integer_
      ),
      tolower(x$Param),
      x$Param,
      method = "radix"
    ),
    actionlog = do.call(
      order,
      c(
        unname(as.list(x[intersect(
          c(
            "ExtractionDate",
            "StudyID",
            "SnapshotDate",
            "GroupLevel",
            "GroupID",
            "MetricID",
            "RiskSignalID",
            "ActionID"
          ),
          names(x)
        )])),
        unname(as.list(x)),
        method = "radix"
      )
    ),
    if (ncol(x) > 0) {
      do.call(order, c(unname(as.list(x)), method = "radix"))
    } else {
      seq_len(nrow(x))
    }
  )
  out <- x[ord, , drop = FALSE]
  rownames(out) <- NULL
  out
}

# ---- writing ----------------------------------------------------------------

# Tables read back from CSV and written as RDS.
.bundle_data_names <- c(
  "analyticsInput",
  "analyticsSummary",
  paste0(
    rep(
      c(
        "reportingResults",
        "reportingGroups",
        "reportingBounds",
        "reportingMetrics"
      ),
      3
    ),
    rep(c("", "_country", "_study"), each = 4)
  ),
  "reportingActionLog"
)

# Column types for tables the default CSV reader would mangle (e.g. IDs read
# as integers, dates as character). Unlisted columns keep read.csv() types.
.bundle_col_types <- list(
  reportingActionLog = .action_log_types
)

#' Write tables as CSV
#'
#' @param tables Named list of data frames.
#' @param output_dir Output directory.
#' @returns `output_dir`, invisibly.
#' @keywords internal
.write_csvs <- function(tables, output_dir) {
  # Pin number formatting so checksums don't depend on the caller's scipen.
  old <- options(scipen = 0)
  on.exit(options(old), add = TRUE)
  for (nm in names(tables)) {
    df <- as.data.frame(tables[[nm]])
    rownames(df) <- NULL
    lines <- utils::capture.output(utils::write.csv(df, row.names = FALSE))
    # Write bytes directly: text-mode connections use CRLF on Windows, which
    # would make checksums depend on the build platform (#187).
    writeBin(
      charToRaw(paste0(paste(enc2utf8(lines), collapse = "\n"), "\n")),
      file.path(output_dir, paste0(nm, ".csv"))
    )
  }
  invisible(output_dir)
}

#' Write objects as RDS
#'
#' @param objects Named list of R objects.
#' @param output_dir Output directory.
#' @returns `output_dir`, invisibly.
#' @keywords internal
.write_rds <- function(objects, output_dir) {
  for (nm in names(objects)) {
    saveRDS(
      objects[[nm]],
      file.path(output_dir, paste0(nm, ".rds")),
      version = 3
    )
  }
  invisible(output_dir)
}

#' Read a bundle CSV back with standard column types
#'
#' `GroupID` is read as character wherever present, so IDs such as `"001"`
#' keep leading zeros; `SnapshotDate` is converted to `Date`. Tables listed in
#' `.bundle_col_types` get those column types. Other columns keep
#' [utils::read.csv()] types.
#'
#' @param name Table name, e.g. `"reportingResults_country"`.
#' @param dir Directory containing `<name>.csv`.
#' @returns A data frame.
#' @keywords internal
.read_bundle_csv <- function(name, dir) {
  path <- file.path(dir, paste0(name, ".csv"))
  # .write_csvs() always writes UTF-8, whatever the session locale.
  header <- names(utils::read.csv(
    path,
    nrows = 0,
    check.names = FALSE,
    encoding = "UTF-8",
    fileEncoding = "UTF-8"
  ))
  types <- .bundle_col_types[[name]]
  types <- types[intersect(names(types), header)]
  col_classes <- c(
    GroupID = "character",
    stats::setNames(rep("character", length(types)), names(types))
  )
  col_classes <- col_classes[!duplicated(names(col_classes))]
  col_classes <- col_classes[intersect(names(col_classes), header)]
  x <- utils::read.csv(
    path,
    colClasses = if (length(col_classes)) col_classes else NA,
    encoding = "UTF-8",
    fileEncoding = "UTF-8"
  )
  for (col in names(types)) {
    x[[col]] <- .as_bundle_type(x[[col]], types[[col]])
  }
  if ("SnapshotDate" %in% names(x)) {
    x$SnapshotDate <- as.Date(x$SnapshotDate)
  }
  x
}

#' Coerce a column read as character to a bundle column type
#'
#' @param x A character vector.
#' @param type One of `"character"`, `"Date"`, `"logical"`, `"numeric"`, or
#'   `"integer"`.
#' @returns `x` as `type`.
#' @keywords internal
.as_bundle_type <- function(x, type) {
  switch(
    type,
    Date = as.Date(x, format = "%Y-%m-%d"),
    logical = as.logical(x),
    numeric = as.numeric(x),
    integer = as.integer(x),
    as.character(x)
  )
}

# ---- snapshot ---------------------------------------------------------------

#' Build the snapshot.json contents
#'
#' Collects the objects, package versions, and gsm-specific metadata for
#' [gsm.core::write_snapshot_json()]. The fingerprint is
#' [gsm.core::fresh_fingerprint()] of the RDS objects' digests, so identical
#' data yields an identical fingerprint (and `key`) regardless of build
#' metadata, R version, or CSV contents.
#'
#' @param output_dir Bundle directory.
#' @param config A validated config from [read_testdata_config()].
#' @param allow_local Allow packages without a `RemoteSha`.
#' @param packages Package versions from [.check_package_versions()].
#' @param objects Named list of the bundle's R objects. Read from the RDS
#'   files in `output_dir` when `NULL`.
#' @returns List of arguments for [gsm.core::write_snapshot_json()].
#' @keywords internal
.build_snapshot_args <- function(
  output_dir,
  config,
  allow_local,
  packages = .check_package_versions(allow_local),
  objects = NULL
) {
  rds <- c("lSource", .bundle_data_names)
  objects <- objects %||%
    lapply(stats::setNames(nm = rds), function(nm) {
      readRDS(file.path(output_dir, paste0(nm, ".rds")))
    })
  fingerprint <- gsm.core::fresh_fingerprint(
    lapply(objects[rds], gsm.core::fresh_digest)
  )
  sim <- config
  sim$snapshot_dates <- format(sim$snapshot_dates)
  files <- setdiff(list.files(output_dir, recursive = TRUE), "snapshot.json")

  list(
    dir = output_dir,
    objects = stats::setNames(paste0(rds, ".rds"), rds),
    key = paste0("sha256:", fingerprint),
    packages = packages,
    metadata = list(
      fingerprint = fingerprint,
      inputs_hash = gsm.core::fresh_inputs_hash(packages),
      simulation = sim,
      r_version = paste(R.version$major, R.version$minor, sep = "."),
      size = list(
        files = length(files),
        bytes = sum(file.size(file.path(output_dir, files)))
      )
    )
  )
}

#' Read an installed package's DESCRIPTION
#'
#' Thin wrapper around [utils::packageDescription()] so installed metadata can
#' be mocked in tests.
#'
#' @param pkg Package name.
#' @returns A `packageDescription` object.
#' @keywords internal
.pkg_description <- function(pkg) utils::packageDescription(pkg)

#' Record pipeline package versions, rejecting local installs
#'
#' @param allow_local Allow packages without a `RemoteSha`.
#' @returns Named list from [.installed_package_versions()].
#' @keywords internal
.check_package_versions <- function(allow_local) {
  packages <- .installed_package_versions(.bundle_packages)
  local <- names(packages)[vapply(
    packages,
    function(p) is.null(p$remote_sha),
    logical(1)
  )]
  if (length(local) && !allow_local) {
    cli::cli_abort(c(
      "No {.field RemoteSha} for {.pkg {local}}.",
      i = "Install from GitHub to publish, or use {.code allow_local = TRUE}."
    ))
  }
  packages
}

#' Record installed package versions
#'
#' @param packages Package names.
#' @returns Named list of `version` and `remote_sha` (`NULL` when unknown) per
#'   package.
#' @keywords internal
.installed_package_versions <- function(packages) {
  out <- lapply(packages, function(pkg) {
    desc <- .pkg_description(pkg)
    list(version = desc$Version, remote_sha = desc$RemoteSha %||% NULL)
  })
  names(out) <- packages
  out
}

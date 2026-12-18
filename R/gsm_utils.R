#' Generate raw data for endpoints study (multi-package)
#'
#' @param config Study configuration object with enabled datasets
#' @param domain_package_df Data frame mapping domains to packages
#' @return List of raw data for enabled datasets
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' domain_pkg_df <- data.frame(
#'   domain  = c("AE", "LB"),
#'   package = c("gsm.mapping", "gsm.mapping"),
#'   stringsAsFactors = FALSE
#' )
#' raw <- generate_raw_data_for_endpoints(config, domain_pkg_df)
#' }
#' @export
generate_raw_data_for_endpoints <- function(config, domain_package_df) {
  generate_snapshots_from_config(
    config = config,
    domain_package_df = domain_package_df,
    default_package = "gsm.mapping",
    workflow_path = "workflow/1_mappings",
    verbose = FALSE
  )
}

# Thin wrapper so package availability can be mocked in tests.
pkg_available <- function(pkg) requireNamespace(pkg, quietly = TRUE)

# WP1 core helper: resolve enabled mapping names from study config
get_enabled_mapping_names <- function(config) {
  enabled_datasets <- names(config$dataset_configs)[
    sapply(config$dataset_configs, function(x) x$enabled)
  ]
  gsub("^Raw_", "", enabled_datasets)
}

# WP1 core helper: resolve domain->package data frame for enabled mappings
resolve_domain_package_df <- function(
  config,
  domain_package_df = NULL,
  default_package = "gsm.mapping"
) {
  mapping_names <- get_enabled_mapping_names(config)

  if (is.null(domain_package_df)) {
    return(data.frame(
      domain = mapping_names,
      package = rep(default_package, length(mapping_names)),
      stringsAsFactors = FALSE
    ))
  }

  resolved <- domain_package_df[
    match(mapping_names, domain_package_df$domain),
    ,
    drop = FALSE
  ]
  if (nrow(resolved) == 0) {
    resolved <- data.frame(
      domain = character(0),
      package = character(0),
      stringsAsFactors = FALSE
    )
  }

  missing_idx <- is.na(resolved$package)
  if (any(missing_idx)) {
    resolved$domain[missing_idx] <- mapping_names[missing_idx]
    resolved$package[missing_idx] <- default_package
  }

  resolved <- resolved[!duplicated(resolved$domain), , drop = FALSE]
  resolved
}

# Private helper: look up the record count for a domain at a given snapshot index.
resolve_domain_count <- function(data_type, counts, snapshot_idx) {
  dplyr::case_when(
    data_type == "Raw_AE" ~ counts$ae_count[snapshot_idx],
    data_type == "Raw_ENROLL" ~ unlist(counts$enrollment_count[snapshot_idx]),
    data_type == "Raw_SITE" ~ counts$site_count[snapshot_idx],
    data_type == "Raw_PD" ~ counts$pd_count[snapshot_idx],
    data_type == "Raw_SUBJ" ~ counts$subject_count[snapshot_idx],
    data_type == "Raw_SDRGCOMP" ~ counts$sdrgcomp_count[snapshot_idx],
    data_type == "Raw_STUDCOMP" ~ counts$studcomp_count[snapshot_idx],
    data_type == "Raw_Consents" ~ counts$consents_count[snapshot_idx],
    data_type == "Raw_Death" ~ counts$death_count[snapshot_idx],
    data_type == "Raw_AntiCancer" ~ counts$anticancer_count[snapshot_idx],
    data_type == "Raw_IE" ~ unlist(counts$enrollment_count[snapshot_idx]),
    TRUE ~ counts$subject_count[snapshot_idx]
  )
}

# Private helper: config-native generation loop.
# Drives iteration from names(combined_specs) but derives all study/temporal
# parameters from the config object directly, without delegating to the legacy
# generate_snapshots_from_combined_specs() function.
#
# @param combined_specs Prepared (Mapped_*-stripped, core-ordered) spec list from
#   load_specs() + prepare_combined_specs_for_generation().
# @param config Study configuration object (temporal_config + study_params).
# @param source_domains Character vector of unprefixed domain/mapping names as
#   supplied by the caller (used for the gilda_STUDY opt-in check).
# @return Named list of snapshot data lists, named by snapshot end date.
run_domain_generation_loop <- function(combined_specs, config, source_domains) {
  tc <- config$temporal_config
  sp <- config$study_params

  snapshot_count <- tc$snapshot_count
  snapshot_width <- tc$snapshot_width
  study_id <- sp$study_id
  participant_count <- sp$participant_count
  site_count_param <- sp$site_count

  # Callers may supply explicit per-snapshot start dates (e.g. month-end aligned
  # dates from generate_study_snapshots()); otherwise derive them from start_date.
  start_dates <- if (!is.null(tc$snapshot_dates)) {
    as.Date(tc$snapshot_dates)[seq_len(snapshot_count)]
  } else {
    seq(
      as.Date(tc$start_date),
      length.out = snapshot_count,
      by = snapshot_width
    )
  }
  end_dates <- start_dates + 28
  global_max_date <- max(end_dates)

  subject_count <- count_gen(participant_count, snapshot_count)
  site_count_vec <- count_gen(site_count_param, snapshot_count)
  if (snapshot_count > 1) {
    enrollment_count <- enrollment_count_gen(subject_count)
  }
  enrollment_count <- subject_count

  counts <- list(
    subject_count = subject_count,
    site_count = site_count_vec,
    enrollment_count = enrollment_count,
    ae_count = subject_count * 3,
    pd_count = subject_count * 3,
    sdrgcomp_count = ceiling(subject_count / 10),
    studcomp_count = ceiling(subject_count / 10),
    consents_count = ceiling(subject_count / 75),
    death_count = .death_count(subject_count, sp$death_rate),
    anticancer_count = ceiling(subject_count / 75)
  )

  snapshots <- list()

  for (snapshot_idx in seq_len(snapshot_count)) {
    logger::log_info(glue::glue(" -- Adding snapshot {snapshot_idx}..."))
    data <- list()

    # --- Pre-loop: Raw_STUDY (special-cased; not yet in domain registry) ---
    if (snapshot_idx == 1) {
      previous_data <- list()
      data$Raw_STUDY <- as.data.frame(Raw_STUDY(
        data,
        previous_data,
        combined_specs,
        StudyID = study_id,
        SiteCount = site_count_param,
        ParticipantCount = participant_count,
        MinDate = start_dates[snapshot_idx],
        MaxDate = end_dates[snapshot_idx],
        GlobalMaxDate = global_max_date
      ))
      if ("gilda_STUDY" %in% source_domains) {
        data$raw_gilda_study_data <- as.data.frame(raw_gilda_study_data(
          data,
          previous_data,
          combined_specs,
          StudyID = study_id,
          SiteCount = site_count_param,
          ParticipantCount = participant_count,
          MinDate = start_dates[snapshot_idx],
          MaxDate = end_dates[snapshot_idx],
          GlobalMaxDate = global_max_date
        ))
      }
    } else {
      data$Raw_STUDY <- snapshots[[1]]$Raw_STUDY
      data$Raw_STUDY$act_fpfv <- act_fpfv(
        start_dates[snapshot_idx],
        end_dates[snapshot_idx],
        data$Raw_STUDY$act_fpfv
      )
      if ("gilda_STUDY" %in% source_domains) {
        data$raw_gilda_study_data <- snapshots[[1]]$raw_gilda_study_data
      }
      previous_data <- snapshots[[snapshot_idx - 1]]
    }

    # --- Per-domain loop (driven by combined_specs key order) ---
    for (data_type in names(combined_specs)) {
      if (data_type %in% c("Raw_STUDY", "raw_gilda_study_data")) {
        next
      }

      logger::log_info(glue::glue(" ---- Adding dataset {data_type}..."))

      n <- resolve_domain_count(data_type, counts, snapshot_idx)

      registry_context <- list(
        data = data,
        previous_data = previous_data,
        combined_specs = combined_specs,
        n = n,
        start_date = start_dates[snapshot_idx],
        end_date = end_dates[snapshot_idx],
        snapshot_idx = snapshot_idx,
        snapshot_count = snapshot_count,
        snapshot_width = snapshot_width,
        study_id = study_id,
        risk_profile = config$study_params$risk_profile,
        total_site_count = max(site_count_vec)
      )

      migrated_data <- generate_domain_from_registry(
        data_type,
        registry_context
      )

      if (!is.null(migrated_data)) {
        data[[data_type]] <- migrated_data
        logger::log_info(glue::glue(
          " ---- Dataset {data_type} added successfully"
        ))
        next
      }

      data[[data_type]] <- dispatch_legacy_domain_generator(
        data_type = data_type,
        data = data,
        previous_data = previous_data,
        combined_specs = combined_specs,
        n = n,
        start_date = start_dates[snapshot_idx],
        end_date = end_dates[snapshot_idx],
        SnapshotCount = snapshot_count,
        SnapshotWidth = snapshot_width
      )
      logger::log_info(glue::glue(
        " ---- Dataset {data_type} added successfully"
      ))
    }

    # --- Post-processing ---
    if (!is.null(data$Raw_ENROLL) && nrow(data$Raw_ENROLL) > 0) {
      to_subj <- data$Raw_ENROLL %>%
        dplyr::select(subjid, enrollyn)
      data$Raw_SUBJ <- data$Raw_SUBJ %>%
        dplyr::rows_upsert(to_subj, by = "subjid") %>%
        dplyr::mutate(
          enrolldt = dplyr::if_else(enrollyn == "N", as.Date(NA), enrolldt),
          timeonstudy = dplyr::if_else(enrollyn == "N", NA, timeonstudy)
        )
    }
    if (!is.null(data$Raw_SUBJ)) {
      data$Raw_SUBJ <- apply_ipns_derivations(
        data$Raw_SUBJ,
        endDate = end_dates[[snapshot_idx]]
      )
      data$Raw_SUBJ <- apply_ptd_derivations(
        data$Raw_SUBJ,
        endDate = end_dates[[snapshot_idx]]
      )
      data$Raw_STUDCOMP <- apply_ipns_studcomp(
        data$Raw_STUDCOMP,
        data$Raw_SUBJ,
        endDate = end_dates[[snapshot_idx]],
        allow_death = !isTRUE(sp$death_rate == 0)
      )
    }
    if ("Raw_IE" %in% names(data)) {
      unenrolled <- data$Raw_SUBJ %>%
        dplyr::filter(enrollyn == "N") %>%
        dplyr::pull(subjid)
      data$Raw_IE <- data$Raw_IE %>%
        dplyr::slice_sample(n = round(participant_count / 3)) %>%
        dplyr::filter(!(subjid %in% unenrolled))
      data$Raw_IE <- apply_ie_screen_failures(data$Raw_IE, data$Raw_ENROLL)
    }
    if ("Raw_Randomization" %in% names(data)) {
      data$Raw_Randomization <- data$Raw_Randomization %>%
        dplyr::group_by(subjid) %>%
        dplyr::filter(rgmn_dt == min(rgmn_dt, na.rm = TRUE)) %>%
        dplyr::ungroup()
    }
    if (!is.null(data$Raw_Death)) {
      aligned <- .reconcile_death_records(
        data$Raw_Death, data$Raw_STUDCOMP, data$Raw_SUBJ,
        n_previous = NROW(previous_data$Raw_Death)
      )
      data$Raw_Death <- aligned$death
      data$Raw_STUDCOMP <- aligned$studcomp
      data$Raw_Death <- apply_death_timing(
        data$Raw_Death,
        data$Raw_SUBJ,
        endDate = end_dates[[snapshot_idx]],
        n_previous = NROW(previous_data$Raw_Death),
        studcomp = data$Raw_STUDCOMP
      )
    }
    if (!is.null(data$Raw_Consents)) {
      data$Raw_Consents <- apply_consent_withdrawals(
        data$Raw_Consents,
        data$Raw_SUBJ,
        data$Raw_STUDCOMP,
        endDate = end_dates[[snapshot_idx]],
        n_previous = NROW(.consent_withdrawal_rows(previous_data$Raw_Consents))
      )
      data$Raw_Consents <- apply_main_study_consents(
        data$Raw_Consents,
        data$Raw_SUBJ,
        endDate = end_dates[[snapshot_idx]]
      )
    }
    if (all(c("Raw_AE", "Raw_Death") %in% names(data))) {
      data$Raw_AE <- apply_fatal_ae_scenarios(data$Raw_AE, data$Raw_Death)
    }
    if (!is.null(data$Raw_AE)) {
      data$Raw_AE <- apply_sae_late_flags(
        data$Raw_AE,
        data$Raw_SUBJ,
        endDate = end_dates[[snapshot_idx]]
      )
    }
    if (!is.null(data$Raw_SUBJ)) {
      data$Raw_SUBJ <- apply_premature_death_derivations(
        data$Raw_SUBJ,
        Raw_Death = data$Raw_Death,
        Raw_AE = data$Raw_AE,
        Raw_STUDCOMP = data$Raw_STUDCOMP,
        endDate = end_dates[[snapshot_idx]]
      )
    }

    data$Raw_SUBJ <- apply_disposition_derivations(
      data,
      endDate = end_dates[[snapshot_idx]]
    )
    data$Raw_SUBJ <- apply_ae_denominator_derivations(
      data$Raw_SUBJ,
      endDate = end_dates[[snapshot_idx]]
    )
    snapshots[[snapshot_idx]] <- data
    logger::log_info(glue::glue(
      " -- Snapshot {snapshot_idx} added successfully"
    ))
  }

  names(snapshots) <- as.character(end_dates)
  snapshots
}

# WP1 core helper: generate snapshots from config (single- and multi-package)
generate_snapshots_from_config <- function(
  config,
  domain_package_df = NULL,
  default_package = "gsm.mapping",
  workflow_path = "workflow/1_mappings",
  verbose = FALSE
) {
  outlier_intensity <- if (!is.null(config$study_params$outlier_intensity)) {
    config$study_params$outlier_intensity
  } else {
    1
  }
  old_outlier_intensity <- getOption("gsm.datasim.outlier_intensity")
  options(gsm.datasim.outlier_intensity = outlier_intensity)
  on.exit(
    options(gsm.datasim.outlier_intensity = old_outlier_intensity),
    add = TRUE
  )

  domain_pkgs <- resolve_domain_package_df(
    config,
    domain_package_df,
    default_package
  )
  if (nrow(domain_pkgs) == 0) {
    return(list())
  }

  pkgs <- unique(domain_pkgs$package)
  raw_by_package <- list()

  for (pkg in pkgs) {
    domains_in_pkg <- domain_pkgs$domain[domain_pkgs$package == pkg]
    if (isTRUE(verbose)) {
      cat(
        "Generating raw data for package",
        pkg,
        "with",
        length(domains_in_pkg),
        "domains...\n"
      )
    }

    combined_specs <- load_specs(
      workflow_path = workflow_path,
      mappings = domains_in_pkg,
      package = pkg
    )
    prepared_specs <- prepare_combined_specs_for_generation(combined_specs)

    raw_by_package[[pkg]] <- run_domain_generation_loop(
      combined_specs = prepared_specs,
      config = config,
      source_domains = domains_in_pkg
    )
  }

  if (length(raw_by_package) == 1) {
    return(raw_by_package[[1]])
  }

  first_pkg <- names(raw_by_package)[1]
  n_snapshots <- length(raw_by_package[[first_pkg]])
  all_raw_data <- vector("list", n_snapshots)

  for (i in seq_len(n_snapshots)) {
    merged_snapshot <- list()
    for (pkg in names(raw_by_package)) {
      snapshot_i <- raw_by_package[[pkg]][[i]]
      merged_snapshot <- c(merged_snapshot, snapshot_i)
    }
    all_raw_data[[i]] <- merged_snapshot
  }

  names(all_raw_data) <- names(raw_by_package[[first_pkg]])
  all_raw_data
}
#' Study Utility Functions
#'
#' This file contains utility functions for study validation, data generation,
#' and analytics pipeline execution.

#' Validate study input parameters
#'
#' @param participants Number of participants
#' @param sites Number of sites
#' @param snapshots Number of snapshots
#' @param domains Domains to include
#' @examples
#' validate_study_inputs(participants = 100, sites = 10, snapshots = 5, domains = c("AE", "LB"))
#' @export
validate_study_inputs <- function(participants, sites, snapshots, domains) {
  if (participants <= 0) {
    stop("Participants must be positive")
  }
  if (sites <= 0) {
    stop("Sites must be positive")
  }
  if (snapshots <= 0) {
    stop("Snapshots must be positive")
  }
  if (length(domains) == 0) stop("At least one domain must be specified")
}

#' Ensure core mappings are included
#'
#' @param domains Vector of domain names
#' @return Vector with required core mappings added
#' @examples
#' ensure_core_mappings(c("AE", "LB", "VISIT"))
#' @export
ensure_core_mappings <- function(domains) {
  # Required core mappings for any study
  required_mappings <- c("STUDY", "SITE", "SUBJ", "ENROLL")

  # Convert domains to mapping names (add Raw_ prefix)
  mapping_names <- paste0("Raw_", domains)

  # Add required mappings
  all_mappings <- unique(c(paste0("Raw_", required_mappings), mapping_names))

  return(all_mappings)
}

#' Generate study data across multiple snapshots
#'
#' @param study_id Study identifier
#' @param participants Number of participants
#' @param sites Number of sites
#' @param snapshots Number of snapshots
#' @param interval Time interval between snapshots
#' @param mappings Vector of mapping names to use
#' @param base_date Base date for snapshot generation (defaults to "2012-01-31" if NULL)
#' @param outlier_intensity Global multiplier for outlier-like values in domain generators.
#' @param verbose Whether to print progress/output messages
#' @inheritParams create_study_config
#' @return List of raw data for each snapshot
#' @examples
#' \dontrun{
#' mappings <- ensure_core_mappings(c("AE", "LB"))
#' snapshots <- generate_study_snapshots(
#'   study_id = "STUDY-001",
#'   participants = 100, sites = 10, snapshots = 3,
#'   interval = "1 month", mappings = mappings
#' )
#' length(snapshots)
#' }
#' @export
generate_study_snapshots <- function(
  study_id,
  participants,
  sites,
  snapshots,
  interval,
  mappings,
  base_date = NULL,
  outlier_intensity = 1,
  risk_profile = NULL,
  verbose = FALSE,
  death_rate = 1 / 85
) {
  snapshot_width <- parse_interval_to_snapshot_width(interval)

  # Calculate start dates for each snapshot
  if (is.null(base_date)) {
    base_date <- as.Date("2012-01-31")
  } else {
    base_date <- as.Date(base_date)
  }
  if (snapshot_width == "months") {
    base_month_start <- as.Date(format(base_date, "%Y-%m-01"))
    month_starts <- seq(base_month_start, length.out = snapshots, by = "month")
    start_dates <- lubridate::ceiling_date(month_starts, "month") - 1
  } else {
    start_dates <- seq(base_date, length.out = snapshots, by = snapshot_width)
  }

  .generate_study_snapshots_at_dates(
    study_id, participants, sites, start_dates, snapshot_width, mappings,
    outlier_intensity, risk_profile, verbose, death_rate
  )
}

.generate_study_snapshots_at_dates <- function(
  study_id, participants, sites, start_dates, snapshot_width, mappings,
  outlier_intensity = 1, risk_profile = NULL, verbose = FALSE,
  death_rate = 1 / 85
) {
  snapshots <- length(start_dates)
  # Ramp up participants and sites gradually across snapshots, mimicking real
  # enrollment patterns (the same approach used in generate_rawdata_for_single_study).
  # NOTE: the ramp is applied inside the generation loop via count_gen(); a single
  # config spanning all snapshots is required so that each snapshot receives the
  # previous one as `previous_data` and longitudinal continuity is preserved (#165).
  config <- create_study_config(
    study_id = study_id,
    participant_count = participants,
    site_count = sites,
    outlier_intensity = outlier_intensity,
    risk_profile = risk_profile,
    death_rate = death_rate
  )

  config <- set_temporal_config(
    config,
    start_date = start_dates[1],
    snapshot_count = snapshots,
    snapshot_width = snapshot_width
  )
  config$temporal_config$snapshot_dates <- start_dates

  # Add enabled datasets based on mappings
  for (mapping in mappings) {
    config <- add_dataset_config(config, mapping, enabled = TRUE)
  }
  config$verbose <- verbose

  if (isTRUE(verbose)) {
    cat("Generating", snapshots, "longitudinal snapshots for", study_id, "\n")
  }

  raw_data_list <- generate_study_data(config, verbose = verbose)

  # Add the calculated dates as names to the list
  names(raw_data_list) <- as.character(start_dates)

  return(raw_data_list)
}

#' Parse interval string to snapshot width
#'
#' @param interval Interval string (e.g., "1 month", "2 weeks")
#' @return Snapshot width for temporal configuration
#' @examples
#' parse_interval_to_snapshot_width("1 month")
#' parse_interval_to_snapshot_width("2 weeks")
#' parse_interval_to_snapshot_width("30 days")
#' @export
parse_interval_to_snapshot_width <- function(interval) {
  if (grepl("month", interval, ignore.case = TRUE)) {
    return("months")
  } else if (grepl("week", interval, ignore.case = TRUE)) {
    return("weeks")
  } else if (grepl("day", interval, ignore.case = TRUE)) {
    return("days")
  } else {
    return("months") # default
  }
}

#' Execute analytics pipeline
#'
#' @param raw_data Raw study data
#' @param config Study configuration object
#' @return Analytics pipeline results
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' config <- set_temporal_config(config, snapshot_count = 1)
#' raw_data <- generate_study_data(config)
#' results <- execute_analytics_pipeline(raw_data, config)
#' }
#' @export
execute_analytics_pipeline <- function(raw_data, config) {
  verbose <- if (!is.null(config$verbose)) isTRUE(config$verbose) else FALSE
  vcat <- function(...) {
    if (isTRUE(verbose)) cat(...)
  }

  tryCatch(
    {
      # Check if workr is available
      if (!pkg_available("workr")) {
        if (isTRUE(verbose)) {
          message("workr package not available. Skipping analytics pipeline.")
        }
        return(NULL)
      }
      if (!pkg_available("gsm.mapping")) {
        if (isTRUE(verbose)) {
          message(
            "gsm.mapping package not available. Skipping analytics pipeline."
          )
        }
        return(NULL)
      }

      vcat("Running analytics pipeline on", length(raw_data), "snapshots...\n")

      # Resolve analytics package and workflows from either config format:
      # - study configs (create_study_config) store these under config$study_params
      # - longitudinal configs (create_longitudinal_study) store them at the top level
      analytics_pkg <- config$study_params$analytics_package %||%
        config$analytics_package %||%
        "gsm.kri"
      analytics_wf <- config$study_params$analytics_workflows %||%
        config$analytics_workflows

      # Verify the workflow directory is accessible before calling MakeWorkflowList.
      # system.file() returns "" for packages that are loaded but not installed
      # (e.g. via devtools::load_all()), which would produce the cryptic
      # "[ strPath ] must exist." error from MakeWorkflowList.
      pkg_wf_path <- system.file("workflow", package = analytics_pkg)
      if (!nzchar(pkg_wf_path)) {
        warning(
          "Analytics pipeline skipped: workflow directory not found in package '",
          analytics_pkg,
          "'. ",
          "Ensure the package is installed (e.g. remotes::install_github()), ",
          "not just loaded with devtools::load_all()."
        )
        vcat("Analytics pipeline skipped: package workflows not accessible.\n")
        return(NULL)
      }

      # Determine workflow configuration once
      if (!is.null(analytics_wf)) {
        lWorkflow <- workr::MakeWorkflowList(
          strPackage = analytics_pkg,
          strNames = analytics_wf
        )
      } else {
        lWorkflow <- workr::MakeWorkflowList(
          strPackage = analytics_pkg,
          strPath = "workflow/2_metrics"
        )
      }

      snapshot_names <- names(raw_data)
      if (is.null(snapshot_names) || any(snapshot_names == "")) {
        snapshot_names <- paste0("snapshot_", seq_along(raw_data))
      }
      snapshot_results <- stats::setNames(
        vector("list", length(raw_data)),
        snapshot_names
      )

      for (i in seq_along(raw_data)) {
        snapshot_name <- snapshot_names[[i]]
        snapshot_data <- raw_data[[i]]

        vcat(
          "\nProcessing snapshot ",
          i,
          "/",
          length(raw_data),
          " (",
          snapshot_name,
          ")...\n",
          sep = ""
        )
        vcat(
          "Available datasets:",
          paste(names(snapshot_data), collapse = ", "),
          "\n"
        )

        required_datasets <- c("Raw_SITE", "Raw_SUBJ")
        available_datasets <- intersect(required_datasets, names(snapshot_data))
        if (length(available_datasets) < length(required_datasets)) {
          warning(
            "Skipping snapshot ",
            snapshot_name,
            ": missing required datasets (",
            paste(required_datasets, collapse = ", "),
            ")"
          )
          snapshot_results[[snapshot_name]] <- NULL
          next
        }

        # Load all mapping workflows from gsm.mapping (no strNames filter, matching the
        # run_gsm_workflows.R pattern). Run each individually so that a workflow whose
        # source data is absent fails silently rather than blocking the rest.

        # Workflows backed by a Raw_* dataset in this snapshot
        available_raw_names <- stringr::str_replace(
          names(snapshot_data),
          "^Raw_",
          ""
        )

        # Derived mappings that have no Raw_* source but depend on prior mapped outputs
        derived_mapping_names <- c("COUNTRY")

        # Add EXCLUSION if IE, ENROLL, and PD are all included in the raw data
        if (all(c("IE", "ENROLL", "PD") %in% available_raw_names)) {
          derived_mapping_names <- c(derived_mapping_names, "EXCLUSION")
        }

        workflows_to_run <- unique(c(
          available_raw_names,
          derived_mapping_names
        ))

        all_mappings_wf <- workr::MakeWorkflowList(
          strNames = workflows_to_run,
          strPath = "workflow/1_mappings",
          strPackage = "gsm.mapping"
        )

        # Ingest only from raw-data-backed workflows (derived ones have no Raw_* spec)
        raw_backed_names <- intersect(
          names(all_mappings_wf),
          available_raw_names
        )
        raw_mappings_wf <- all_mappings_wf[raw_backed_names]
        mappings_spec <- CombineSpecs(raw_mappings_wf)
        lRaw <- gsm.mapping::Ingest(snapshot_data, mappings_spec)

        # Run each workflow in order, accumulating results so derived mappings
        # (e.g. COUNTRY) can see the output of earlier ones (e.g. Mapped_SITE)
        mapped_data <- list()
        for (mwf_name in names(all_mappings_wf)) {
          single_mwf <- all_mappings_wf[mwf_name]
          result <- tryCatch(
            workr::RunWorkflows(
              lWorkflows = single_mwf,
              lData = c(lRaw, mapped_data)
            ),
            error = function(e) NULL
          )
          if (!is.null(result)) {
            mapped_data <- c(mapped_data, result)
          }
        }

        lResults <- list()
        for (wf_name in names(lWorkflow)) {
          single_wf <- lWorkflow[wf_name]
          wf_result <- tryCatch(
            workr::RunWorkflows(
              lWorkflows = single_wf,
              lData = mapped_data
            ),
            error = function(e) {
              warning(
                "Skipping workflow ",
                wf_name,
                " for snapshot ",
                snapshot_name,
                ": ",
                e$message
              )
              return(NULL)
            }
          )
          if (!is.null(wf_result)) {
            lResults <- c(lResults, wf_result)
          }
        }

        analytics_summary <- list(
          snapshot = snapshot_name,
          total_participants = nrow(snapshot_data$Raw_SUBJ %||% data.frame()),
          total_sites = nrow(snapshot_data$Raw_SITE %||% data.frame()),
          domains_available = names(snapshot_data),
          snapshots_processed = 1,
          workflows_executed = names(lResults),
          kri_results = length(lResults)
        )

        snapshot_results[[snapshot_name]] <- list(
          summary = analytics_summary,
          results = lResults,
          mapped = mapped_data,
          lWorkflow = lWorkflow,
          data = snapshot_data
        )
      }

      processed_count <- sum(!vapply(snapshot_results, is.null, logical(1)))
      vcat(
        "\nAnalytics pipeline completed for ",
        processed_count,
        " of ",
        length(snapshot_results),
        " snapshots.\n",
        sep = ""
      )

      if (processed_count == 0) {
        return(NULL)
      }

      return(snapshot_results)
    },
    error = function(e) {
      warning("GSM analytics pipeline failed: ", e$message)
      vcat("Analytics pipeline skipped due to error.\n")
      return(NULL)
    }
  )
}

organize_analytics_results <- function(pipeline_results, verbose = FALSE) {
  vcat <- function(...) if (isTRUE(verbose)) cat(...)

  organize_metric <- function(metric_name, metric_payload) {
    metric_id <- sub("^Analysis_", "", metric_name)

    data_frames <- lapply(metric_payload, function(tbl) {
      if (!is.data.frame(tbl)) {
        return(tbl)
      }
      if (!("Metric_ID" %in% names(tbl))) {
        tbl$Metric_ID <- metric_id
      }
      tbl
    })

    list(
      metric_id = metric_id,
      data_frames = data_frames
    )
  }

  organize_snapshot <- function(snapshot_results) {
    if (
      is.null(snapshot_results$results) || !is.list(snapshot_results$results)
    ) {
      return(list())
    }

    metric_names <- names(snapshot_results$results)
    analysis_metric_names <- metric_names[startsWith(metric_names, "Analysis_")]

    out <- list()
    for (metric_name in analysis_metric_names) {
      metric_payload <- snapshot_results$results[[metric_name]]
      if (!is.list(metric_payload)) {
        next
      }
      metric_id <- sub("^Analysis_", "", metric_name)
      out[[metric_id]] <- organize_metric(metric_name, metric_payload)
    }

    out
  }

  if (is.null(pipeline_results) || !is.list(pipeline_results)) {
    return(list())
  }

  if ("results" %in% names(pipeline_results)) {
    vcat("Organizing analytics for single snapshot...\n")
    return(organize_snapshot(pipeline_results))
  }

  snapshot_names <- names(pipeline_results)
  if (is.null(snapshot_names) || any(snapshot_names == "")) {
    snapshot_names <- as.character(seq_along(pipeline_results))
  }

  vcat(
    "Organizing analytics for ",
    length(snapshot_names),
    " snapshots...\n",
    sep = ""
  )

  stats::setNames(
    lapply(snapshot_names, function(snapshot_name) {
      organize_snapshot(pipeline_results[[snapshot_name]])
    }),
    snapshot_names
  )
}

#' Generate analytics layers from raw data
#'
#' Convenience wrapper that executes the analytics pipeline and returns
#' the raw analytics results.
#'
#' @param raw_data Raw study data (single or multi-snapshot list)
#' @param config Study configuration object
#' @param verbose Whether to print progress/output messages
#' @return Raw analytics pipeline results
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' config <- set_temporal_config(config, snapshot_count = 1)
#' raw_data <- generate_study_data(config)
#' analytics <- generate_analytics_layers(raw_data, config, verbose = TRUE)
#' }
#' @export
generate_analytics_layers <- function(raw_data, config, verbose = FALSE) {
  config$verbose <- verbose
  execute_analytics_pipeline(raw_data, config)
}

#' Execute the reporting pipeline using gsm.reporting workflows
#'
#' Runs the gsm.reporting workflow layer (workflow/3_reporting) for each snapshot
#' using the mapped data, analytics results, and workflow list from the analytics
#' pipeline output. Returns a named list of reporting results per snapshot.
#'
#' @param analytics_results Output from \code{execute_analytics_pipeline}
#' @param config Study configuration object
#' @return Named list of reporting results per snapshot
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' config <- set_temporal_config(config, snapshot_count = 1)
#' raw_data <- generate_study_data(config)
#' analytics <- generate_analytics_layers(raw_data, config)
#' reporting <- execute_reporting_pipeline(analytics, config)
#' }
#' @export
execute_reporting_pipeline <- function(analytics_results, config) {
  verbose <- if (!is.null(config$verbose)) isTRUE(config$verbose) else FALSE
  vcat <- function(...) if (isTRUE(verbose)) cat(...)

  tryCatch(
    {
      if (!pkg_available("gsm.reporting")) {
        if (isTRUE(verbose)) {
          message(
            "gsm.reporting package not available. Skipping reporting pipeline."
          )
        }
        return(NULL)
      }
      if (!pkg_available("workr")) {
        if (isTRUE(verbose)) {
          message("workr package not available. Skipping reporting pipeline.")
        }
        return(NULL)
      }
      if (is.null(analytics_results)) {
        if (isTRUE(verbose)) {
          message("No analytics results provided. Skipping reporting pipeline.")
        }
        return(NULL)
      }

      reporting_package <- config$study_params$reporting_package %||%
        "gsm.reporting"
      reporting_workflows <- config$study_params$reporting_workflows

      if (!is.null(reporting_workflows)) {
        reporting_wf <- workr::MakeWorkflowList(
          strPackage = reporting_package,
          strNames = reporting_workflows,
          strPath = "workflow/3_reporting"
        )
      } else {
        reporting_wf <- workr::MakeWorkflowList(
          strPackage = reporting_package,
          strPath = "workflow/3_reporting"
        )
      }

      snapshot_names <- names(analytics_results)
      snapshot_results <- stats::setNames(
        vector("list", length(analytics_results)),
        snapshot_names
      )

      for (snapshot_name in snapshot_names) {
        snap <- analytics_results[[snapshot_name]]
        if (is.null(snap)) {
          snapshot_results[[snapshot_name]] <- NULL
          next
        }

        mapped <- snap$mapped
        lAnalyzed <- snap$results
        lWorkflow <- snap$lWorkflow

        if (is.null(mapped) || is.null(lAnalyzed) || is.null(lWorkflow)) {
          warning(
            "Skipping reporting for snapshot ",
            snapshot_name,
            ": analytics pipeline output is missing mapped data, results, or workflow list."
          )
          snapshot_results[[snapshot_name]] <- NULL
          next
        }

        vcat(
          "Running reporting pipeline for snapshot: ",
          snapshot_name,
          "\n",
          sep = ""
        )

        lReporting <- tryCatch(
          workr::RunWorkflows(
            lWorkflows = reporting_wf,
            lData = c(
              mapped,
              list(lAnalyzed = lAnalyzed, lWorkflows = lWorkflow)
            )
          ),
          error = function(e) {
            warning(
              "Reporting pipeline failed for snapshot ",
              snapshot_name,
              ": ",
              e$message
            )
            NULL
          }
        )

        snapshot_results[[snapshot_name]] <- lReporting
      }

      processed_count <- sum(!vapply(snapshot_results, is.null, logical(1)))
      vcat(
        "Reporting pipeline completed for ",
        processed_count,
        " of ",
        length(snapshot_results),
        " snapshots.\n",
        sep = ""
      )

      if (processed_count == 0) {
        return(NULL)
      }
      return(snapshot_results)
    },
    error = function(e) {
      warning("GSM reporting pipeline failed: ", e$message)
      return(NULL)
    }
  )
}

#' Generate reporting layers from analytics results
#'
#' Convenience wrapper that runs the gsm.reporting pipeline and returns
#' the raw reporting results per snapshot.
#'
#' @param analytics_results Output from \code{execute_analytics_pipeline} or
#'   \code{generate_analytics_layers}
#' @param config Study configuration object
#' @param verbose Whether to print progress/output messages
#' @return Named list of reporting results per snapshot
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' config <- set_temporal_config(config, snapshot_count = 1)
#' raw_data <- generate_study_data(config)
#' analytics <- generate_analytics_layers(raw_data, config)
#' reporting <- generate_reporting_layers(analytics, config, verbose = TRUE)
#' }
#' @export
generate_reporting_layers <- function(
  analytics_results,
  config,
  verbose = FALSE
) {
  config$verbose <- verbose
  execute_reporting_pipeline(analytics_results, config)
}

#' Generate raw data from a study config
#'
#' Convenience wrapper for generating snapshot raw data directly from a
#' configured study object.
#'
#' @param config Study configuration object with enabled datasets.
#' @param verbose Whether to print progress/output messages.
#' @return List of raw data for enabled datasets.
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' config <- set_temporal_config(config, snapshot_count = 2)
#' raw <- generate_raw_data_from_config(config)
#' names(raw)  # snapshot date keys
#' }
#' @export
generate_raw_data_from_config <- function(config, verbose = FALSE) {
  generate_snapshots_from_config(
    config = config,
    domain_package_df = NULL,
    default_package = "gsm.mapping",
    workflow_path = "workflow/1_mappings",
    verbose = verbose
  )
}

#' Generate study data with configuration
#'
#' @param config Study configuration object
#' @param workflow_path Path to workflow mappings (not used in new approach)
#' @param mappings Optional mappings list (not used in new approach)
#' @param package Package containing workflows (not used in new approach)
#' @param verbose Whether to print progress/output messages
#' @return List of generated study data
#' @examples
#' \dontrun{
#' config <- create_standard_study_config("STUDY001", participant_count = 50, site_count = 5)
#' config <- set_temporal_config(config, snapshot_count = 1)
#' data <- generate_study_data(config)
#' names(data[[1]])  # domain names in first snapshot
#' }
#' @export
generate_study_data <- function(
  config,
  workflow_path = "workflow/1_mappings",
  mappings = NULL,
  package = "gsm.mapping",
  verbose = FALSE
) {
  # Use the new helper function instead of the old generate_rawdata_for_single_study
  raw_data <- generate_raw_data_from_config(config, verbose = verbose)

  return(raw_data)
}

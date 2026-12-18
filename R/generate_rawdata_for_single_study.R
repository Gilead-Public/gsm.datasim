#' Prepare combined specs for generation
#'
#' Removes mapped outputs from `combined_specs`, ensures required core raw
#' datasets are ordered first, and optionally filters to `desired_specs`.
#'
#' @param combined_specs A named list of dataset specifications.
#' @param desired_specs Optional character vector of dataset names to keep.
#'
#' @return A reordered (and optionally filtered) named list of dataset specs.
#' @export
#'
#' @examples
#' specs <- list(
#'   Raw_AE = list(aest_dt = list(required = TRUE)),
#'   Mapped_AE = list(),
#'   Raw_SUBJ = list(subjid = list(required = TRUE))
#' )
#'
#' prepared <- prepare_combined_specs_for_generation(specs)
#' names(prepared)
#'
prepare_combined_specs_for_generation <- function(
  combined_specs,
  desired_specs = NULL
) {
  combined_specs <- purrr::list_modify(
    combined_specs,
    !!!rlang::set_names(
      rep(
        list(rlang::zap()),
        sum(startsWith(names(combined_specs), "Mapped_"))
      ),
      names(combined_specs)[startsWith(names(combined_specs), "Mapped_")]
    )
  )

  # Specify the desired first few elements in order
  desired_order <- c(
    "Raw_STUDY",
    "Raw_SITE",
    "Raw_SUBJ",
    "Raw_ENROLL",
    "Raw_VISIT",
    "Raw_STUDCOMP"
  )
  if (!("Raw_VISIT" %in% names(combined_specs))) {
    combined_specs$Raw_VISIT <- list(
      subjid = list(required = TRUE),
      foldername = list(required = TRUE),
      instancename = list(required = TRUE),
      visit_dt = list(required = TRUE)
    )
  }
  desired_order <- desired_order[desired_order %in% names(combined_specs)]

  # Rearrange the elements
  combined_specs <- combined_specs[c(
    desired_order,
    setdiff(names(combined_specs), desired_order)
  )]

  if (!is.null(desired_specs)) {
    # Keep core prerequisites in dependency order regardless of caller order,
    # so registry generators (e.g. Raw_VS) see their upstream domains first.
    core_first <- desired_order[desired_order %in% desired_specs]
    combined_specs <- combined_specs[c(
      core_first,
      setdiff(desired_specs, core_first)
    )]
  }

  combined_specs
}

# Private helper: route a single domain to its legacy generator function.
# Used by both generate_snapshots_from_combined_specs() (deprecated path) and
# run_domain_generation_loop() (new config-native path).
dispatch_legacy_domain_generator <- function(
  data_type,
  data,
  previous_data,
  combined_specs,
  n,
  start_date,
  end_date,
  SnapshotCount,
  SnapshotWidth
) {
  generator_func <- data_type
  args <- switch(
    data_type,
    Raw_SITE = list(
      data,
      previous_data,
      combined_specs,
      n_sites = n,
      startDate = start_date,
      split_vars = list("Country_State_City")
    ),
    Raw_SUBJ = list(
      data,
      previous_data,
      combined_specs,
      n_subj = n,
      startDate = start_date,
      endDate = end_date,
      split_vars = list(
        "subject_site_synq",
        "subjid_subject_nsv",
        "enrollyn_enrolldt_timeonstudy_firstparticipantdate_firstdosedate_timeontreatment"
      )
    ),
    Raw_ENROLL = list(
      data,
      previous_data,
      combined_specs,
      n_enroll = n,
      startDate = start_date,
      split_vars = list("subject_to_enrollment")
    ),
    Raw_IE = list(
      data,
      previous_data,
      combined_specs,
      n_IE = n,
      split_vars = list("subject_to_ie", "tiver_ietestcd_ietest_ieorres_iecat")
    ),
    Raw_VISIT = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subjid_repeated", "invid_repeated"),
      SnapshotWidth = SnapshotWidth
    ),
    Raw_STUDCOMP = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subjid_invid_unique")
    ),
    Raw_LB = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subj_visit_repeated")
    ),
    Raw_DATACHG = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subject_nsv_visit_repeated")
    ),
    Raw_DATAENT = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subject_nsv_visit_repeated")
    ),
    Raw_QUERY = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subject_nsv_visit_repeated")
    ),
    Raw_AE = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      endDate = end_date,
      split_vars = list("aest_dt_aeen_dt")
    ),
    Raw_AntiCancer = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date
    ),
    Raw_Baseline = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date
    ),
    Raw_Consents = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date
    ),
    Raw_Death = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date
    ),
    Raw_Randomization = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subjid_invid_country")
    ),
    Raw_OverallResponse = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      split_vars = list("subjid_rs_dt")
    ),
    Raw_PK = list(
      data,
      previous_data,
      combined_specs,
      n = n,
      startDate = start_date,
      split_vars = list("subjid_visit_pkdat")
    ),
    list(data, previous_data, combined_specs, n = n, startDate = start_date) # Default case
  )
  as.data.frame(do.call(generator_func, args))
}

generate_snapshots_from_combined_specs <- function(
  SnapshotCount,
  SnapshotWidth,
  ParticipantCount,
  SiteCount,
  StudyID,
  combined_specs,
  mappings,
  strStartDate = "2012-01-01",
  risk_profile = NULL,
  death_rate = 1 / 85
) {
  # Resolve up front so a bad profile fails before any snapshot work.
  .validate_risk_profile(risk_profile)
  .validate_death_rate(death_rate)

  # Generate start and end dates for snapshots
  start_dates <- seq(
    as.Date(strStartDate),
    length.out = SnapshotCount,
    by = SnapshotWidth
  )
  end_dates <- start_dates + 28

  subject_count <- count_gen(ParticipantCount, SnapshotCount)
  site_count <- count_gen(SiteCount, SnapshotCount)
  if (SnapshotCount > 1) {
    enrollment_count <- enrollment_count_gen(subject_count)
  }
  enrollment_count <- subject_count

  ae_count <- subject_count * 3
  pd_count <- subject_count * 3
  sdrgcomp_count <- ceiling(subject_count / 10)
  studcomp_count <- ceiling(subject_count / 10)
  consents_count <- ceiling(subject_count / 75)
  death_count <- .death_count(subject_count, death_rate)
  anticancer_count <- ceiling(subject_count / 75)

  snapshots <- list()

  # Generate snapshots using lapply
  for (snapshot_idx in seq_len(SnapshotCount)) {
    # Initialize list to store data types
    logger::log_info(glue::glue(" -- Adding snapshot {snapshot_idx}..."))
    data <- list()

    if (snapshot_idx == 1) {
      previous_data <- list()
      data$Raw_STUDY <- as.data.frame(Raw_STUDY(
        data,
        previous_data,
        combined_specs,
        StudyID = StudyID,
        SiteCount = SiteCount,
        ParticipantCount = ParticipantCount,
        MinDate = start_dates[snapshot_idx],
        MaxDate = end_dates[snapshot_idx],
        GlobalMaxDate = max(end_dates)
      ))
      data$raw_gilda_study_data <- as.data.frame(raw_gilda_study_data(
        data,
        previous_data,
        combined_specs,
        StudyID = StudyID,
        SiteCount = SiteCount,
        ParticipantCount = ParticipantCount,
        MinDate = start_dates[snapshot_idx],
        MaxDate = end_dates[snapshot_idx],
        GlobalMaxDate = max(end_dates)
      ))
    } else {
      data$Raw_STUDY <- snapshots[[1]]$Raw_STUDY
      data$Raw_STUDY$act_fpfv <- act_fpfv(
        start_dates[snapshot_idx],
        end_dates[snapshot_idx],
        data$Raw_STUDY$act_fpfv
      )
      data$raw_gilda_study_data <- snapshots[[1]]$raw_gilda_study_data
      previous_data <- snapshots[[snapshot_idx - 1]]
    }

    # Loop over each raw data type specified in combined_specs
    for (data_type in names(combined_specs)) {
      if (data_type %in% c("Raw_STUDY", "raw_gilda_study_data")) {
        next
      }

      logger::log_info(glue::glue(" ---- Adding dataset {data_type}..."))

      # Determine the number of records 'n' based on data_type
      n <- dplyr::case_when(
        data_type == "Raw_AE" ~ ae_count[snapshot_idx],
        data_type == "Raw_ENROLL" ~ unlist(enrollment_count[snapshot_idx]),
        data_type == "Raw_SITE" ~ site_count[snapshot_idx],
        data_type == "Raw_PD" ~ pd_count[snapshot_idx],
        data_type == "Raw_SUBJ" ~ subject_count[snapshot_idx],
        data_type == "Raw_SDRGCOMP" ~ sdrgcomp_count[snapshot_idx],
        data_type == "Raw_STUDCOMP" ~ studcomp_count[snapshot_idx],
        data_type == "Raw_Consents" ~ consents_count[snapshot_idx],
        data_type == "Raw_Death" ~ death_count[snapshot_idx],
        data_type == "Raw_AntiCancer" ~ anticancer_count[snapshot_idx],
        data_type == "Raw_IE" ~ unlist(enrollment_count[snapshot_idx]),
        TRUE ~ subject_count[snapshot_idx]
      )

      registry_context <- list(
        data = data,
        previous_data = previous_data,
        combined_specs = combined_specs,
        n = n,
        start_date = start_dates[snapshot_idx],
        end_date = end_dates[snapshot_idx],
        snapshot_idx = snapshot_idx,
        snapshot_count = SnapshotCount,
        snapshot_width = SnapshotWidth,
        study_id = StudyID,
        risk_profile = risk_profile,
        total_site_count = max(site_count)
      )

      migrated_data <- generate_domain_from_registry(
        data_type = data_type,
        context = registry_context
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
        SnapshotCount = SnapshotCount,
        SnapshotWidth = SnapshotWidth
      )
      logger::log_info(glue::glue(
        " ---- Dataset {data_type} added successfully"
      ))
    }

    if (nrow(data$Raw_ENROLL) > 0) {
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
        allow_death = !isTRUE(death_rate == 0)
      )
    }
    if (!("gilda_STUDY" %in% mappings)) {
      data$raw_gilda_study_data <- NULL
    }
    if ("Raw_IE" %in% names(data)) {
      unenrolled <- data$Raw_SUBJ %>%
        filter(enrollyn == "N") %>%
        pull(subjid)
      data$Raw_IE <- data$Raw_IE %>%
        slice_sample(n = round(ParticipantCount / 3)) %>%
        filter(!(subjid %in% unenrolled))
      data$Raw_IE <- apply_ie_screen_failures(data$Raw_IE, data$Raw_ENROLL)
    }
    if ("Raw_Randomization" %in% names(data)) {
      data$Raw_Randomization <- data$Raw_Randomization %>%
        group_by(subjid) %>%
        filter(rgmn_dt == min(rgmn_dt, na.rm = TRUE)) %>%
        ungroup()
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

  # Assign snapshot end dates as names
  names(snapshots) <- as.character(end_dates)
  snapshots
}

#' Generate raw data for a single study (Deprecated)
#'
#' @description
#' `r lifecycle::badge("deprecated")`
#'
#' This function is deprecated. Please use the study configuration approach
#' instead: [create_study_config()], [add_dataset_config()], and
#' [generate_study_data()]. See `vignette("gsm.datasim", package = "gsm.datasim")`
#' for a full walkthrough.
#'
#' @param SnapshotCount Number of snapshots to generate.
#' @param SnapshotWidth Width of each snapshot interval (in days).
#' @param ParticipantCount Number of participants.
#' @param SiteCount Number of sites.
#' @param StudyID Study identifier string.
#' @param workflow_path Path to the workflow YAML files.
#' @param mappings Named list of column mappings.
#' @param package Package name used to locate specs.
#' @param strStartDate Study start date as a string (default `"2012-01-01"`).
#' @param desired_specs Optional character vector of dataset names to keep.
#' @inheritParams create_study_config
#'
#' @return A named list of snapshot data frames, named by snapshot end date.
#'
#' @keywords internal
#' @export
#' @seealso [create_study_config()], [add_dataset_config()], [generate_study_data()]
generate_rawdata_for_single_study <- function(
  SnapshotCount,
  SnapshotWidth,
  ParticipantCount,
  SiteCount,
  StudyID,
  workflow_path,
  mappings,
  package,
  strStartDate = "2012-01-01",
  desired_specs = NULL,
  risk_profile = NULL,
  death_rate = 1 / 85
) {
  lifecycle::deprecate_warn(
    when = "1.1.3",
    what = "generate_rawdata_for_single_study()",
    details = paste0(
      "Please use create_study_config(), add_dataset_config(), and generate_study_data() instead. ",
      "See vignette(\"gsm.datasim\", package = \"gsm.datasim\") for a full walkthrough."
    )
  )
  combined_specs <- load_specs(workflow_path, mappings, package)
  prepared_specs <- prepare_combined_specs_for_generation(
    combined_specs = combined_specs,
    desired_specs = desired_specs
  )

  generate_snapshots_from_combined_specs(
    SnapshotCount = SnapshotCount,
    SnapshotWidth = SnapshotWidth,
    ParticipantCount = ParticipantCount,
    SiteCount = SiteCount,
    StudyID = StudyID,
    combined_specs = prepared_specs,
    mappings = mappings,
    strStartDate = strStartDate,
    risk_profile = risk_profile,
    death_rate = death_rate
  )
}

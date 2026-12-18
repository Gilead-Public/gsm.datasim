.action_log_states <- c(
  "Awaiting Triage",
  "No Action",
  "Open Action",
  "Closed Action"
)

.validate_probability <- function(value, name) {
  if (!is.numeric(value) || length(value) != 1L || is.na(value) ||
      value < 0 || value > 1) {
    stop(name, " must be a single probability between 0 and 1.", call. = FALSE)
  }
}

.normalize_state_probabilities <- function(probabilities) {
  if (!is.numeric(probabilities) ||
      !setequal(names(probabilities), .action_log_states) ||
      anyNA(probabilities) || any(probabilities < 0) ||
      sum(probabilities) <= 0) {
    stop(
      "state_probabilities must be a non-negative named vector containing all supported states.",
      call. = FALSE
    )
  }

  probabilities <- probabilities[.action_log_states]
  probabilities / sum(probabilities)
}

.normalize_transition_matrix <- function(transition_matrix) {
  if (is.null(transition_matrix)) {
    return(NULL)
  }

  if (!is.matrix(transition_matrix) || !is.numeric(transition_matrix) ||
      !setequal(rownames(transition_matrix), .action_log_states) ||
      !setequal(colnames(transition_matrix), .action_log_states) ||
      anyNA(transition_matrix) || any(transition_matrix < 0)) {
    stop(
      "transition_matrix must be a non-negative named matrix containing all supported states.",
      call. = FALSE
    )
  }

  transition_matrix <- transition_matrix[
    .action_log_states,
    .action_log_states,
    drop = FALSE
  ]
  row_totals <- rowSums(transition_matrix)
  if (any(row_totals <= 0)) {
    stop("Each transition_matrix row must have positive probability mass.", call. = FALSE)
  }

  transition_matrix / row_totals
}

.with_simulation_seed <- function(seed, code) {
  if (is.null(seed)) {
    return(code())
  }
  if (!is.numeric(seed) || length(seed) != 1L || is.na(seed)) {
    stop("seed must be NULL or a single numeric value.", call. = FALSE)
  }

  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) {
    previous_seed <- get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  }
  on.exit({
    if (had_seed) {
      assign(".Random.seed", previous_seed, envir = .GlobalEnv)
    } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)

  set.seed(seed)
  code()
}

.action_log_value <- function(data, name, default) {
  if (name %in% names(data)) {
    return(data[[name]])
  }
  if (length(default) == 1L) {
    return(rep(default, nrow(data)))
  }
  default
}

.action_log_datetime <- function(date) {
  paste0(format(as.Date(date), "%Y-%m-%d"), "T00:00:00Z")
}

.synthetic_identity <- function() {
  list(
    displayName = "Synthetic Monitor",
    uniqueName = "synthetic.monitor@example.invalid"
  )
}

.sample_action_log_states <- function(data, state_probabilities, transition_matrix) {
  states <- rep(NA_character_, nrow(data))
  supplied_states <- if ("State" %in% names(data)) as.character(data$State) else states
  history_key <- paste(data$GroupLevel, data$GroupID, data$MetricID, sep = "\r")

  for (key in unique(history_key)) {
    indexes <- which(history_key == key)
    indexes <- indexes[order(data$SnapshotDate[indexes])]
    previous_state <- NULL

    for (index in indexes) {
      if (!is.na(supplied_states[index])) {
        state <- supplied_states[index]
      } else {
        probabilities <- if (is.null(previous_state) || is.null(transition_matrix)) {
          state_probabilities
        } else {
          transition_matrix[previous_state, ]
        }
        state <- sample(names(probabilities), size = 1L, prob = probabilities)
      }
      states[index] <- state
      previous_state <- state
    }
  }

  states
}

.make_risk_signal_work_item <- function(row, work_item_id, organization, extraction_date) {
  project <- row$StudyID
  state <- row$State
  identity <- .synthetic_identity()
  resolved <- state %in% c("No Action", "Closed Action")
  assigned <- state %in% c("Open Action", "Closed Action")
  state_change_date <- min(as.Date(row$SnapshotDate) + 7, extraction_date)
  browser_url <- paste0(
    "https://dev.azure.com/", organization, "/", project,
    "/_workitems/edit/", work_item_id
  )

  fields <- list(
    "System.AreaPath" = paste0(project, "\\Triage"),
    "System.TeamProject" = project,
    "System.IterationPath" = project,
    "System.WorkItemType" = "Risk Signal",
    "System.State" = state,
    "System.Reason" = "Synthetic risk signal",
    "System.CreatedDate" = .action_log_datetime(min(as.Date(row$SnapshotDate) + 1, extraction_date)),
    "System.CreatedBy" = identity,
    "System.ChangedDate" = .action_log_datetime(state_change_date),
    "System.ChangedBy" = identity,
    "System.CommentCount" = 0L,
    "System.Title" = paste(row$MetricLabel, "at", row$GroupLabel),
    "System.BoardColumn" = state,
    "System.BoardColumnDone" = resolved,
    "System.AssignedTo" = if (assigned) identity else NULL,
    "Microsoft.VSTS.Common.StateChangeDate" = .action_log_datetime(state_change_date),
    "Microsoft.VSTS.Common.ActivatedBy" = if (assigned) identity else NULL,
    "Microsoft.VSTS.Common.ClosedBy" = if (state == "Closed Action") identity else NULL,
    "Microsoft.VSTS.Common.ResolvedBy" = if (resolved) identity else NULL,
    "Microsoft.VSTS.Common.ResolvedDate" = if (resolved) {
      .action_log_datetime(state_change_date)
    } else {
      NA_character_
    },
    "Custom.SnapshotDate" = as.Date(row$SnapshotDate),
    "Custom.GroupLevel" = row$GroupLevel,
    "Custom.GroupID" = row$GroupID,
    "Custom.GroupLabel" = row$GroupLabel,
    "Custom.GroupInfo" = row$GroupInfo,
    "Custom.Country" = row$Country,
    "Custom.GroupStatus" = row$GroupStatus,
    "Custom.Enrollment" = as.integer(row$Enrollment),
    "Custom.MetricType" = row$MetricType,
    "Custom.MetricID" = row$MetricID,
    "Custom.MetricLabel" = row$MetricLabel,
    "Custom.MetricAbbreviation" = row$MetricAbbreviation,
    "Custom.Flag" = as.integer(row$Flag),
    "Custom.FlagLabel" = row$FlagLabel,
    "Custom.SignalDescription" = row$SignalDescription,
    "Custom.FunctionalArea" = row$FunctionalArea,
    "Custom.RecommendedAction" = row$RecommendedAction,
    "Custom.ActionTaken" = row$ActionTaken,
    "Custom.CTMSID" = as.character(row$CTMSID),
    "Custom.Analytics" = row$Analytics,
    "Custom.Source" = "gsm.datasim",
    "Custom.Protocol" = project
  )
  fields <- fields[!vapply(fields, is.null, logical(1))]

  list(
    id = as.integer(work_item_id),
    rev = 1L,
    fields = fields,
    multilineFieldsFormat = list(
      "Custom.GroupInfo" = "html",
      "Custom.SignalDescription" = "html",
      "Custom.RecommendedAction" = "html",
      "Custom.ActionTaken" = "html"
    ),
    url = paste0(
      "https://dev.azure.com/", organization, "/", project,
      "/_apis/wit/workItems/", work_item_id
    ),
    browser_url = browser_url
  )
}

#' Simulate Azure DevOps risk signal work items
#'
#' Creates synthetic records with the list structure returned by
#' `grail.ado::GetWorkItems()`. Input rows represent candidate KRI findings;
#' rows with a missing or zero `Flag` are excluded.
#'
#' @param df_results Data frame containing `StudyID`, `SnapshotDate`,
#'   `GroupLevel`, `GroupID`, `MetricID`, and `Flag`. Optional display and action
#'   columns override generated defaults.
#' @param state_probabilities Named probabilities for the four ActionLog states.
#' @param transition_matrix Optional state-by-state transition probability
#'   matrix used for repeated group/metric findings across snapshots.
#' @param missing_probability Probability that an eligible finding has no ADO
#'   work item.
#' @param duplicate_probability Probability that an eligible work item is
#'   duplicated within its snapshot.
#' @param seed Optional random seed. The caller's random-number state is
#'   restored after generation.
#' @param extraction_date Date represented by the synthetic extraction. Defaults
#'   to seven days after the latest snapshot.
#' @param work_item_id_start First synthetic ADO work item ID.
#' @param organization Azure DevOps organization used only to construct URLs.
#'
#' @return A list of synthetic ADO work items.
#' @export
simulate_risk_signal_work_items <- function(
    df_results,
    state_probabilities = c(
      "Awaiting Triage" = 0.2,
      "No Action" = 0.4,
      "Open Action" = 0.2,
      "Closed Action" = 0.2
    ),
    transition_matrix = NULL,
    missing_probability = 0,
    duplicate_probability = 0,
    seed = NULL,
    extraction_date = NULL,
    work_item_id_start = 900000L,
    organization = "example-org") {
  required_columns <- c(
    "StudyID", "SnapshotDate", "GroupLevel", "GroupID", "MetricID", "Flag"
  )
  missing_columns <- setdiff(required_columns, names(df_results))

  if (!is.data.frame(df_results)) {
    stop("df_results must be a data frame.", call. = FALSE)
  }
  if (length(missing_columns) > 0L) {
    stop(
      "df_results is missing required columns: ",
      paste(missing_columns, collapse = ", "),
      call. = FALSE
    )
  }
  if (length(unique(df_results$StudyID)) != 1L || anyNA(df_results$StudyID)) {
    stop("df_results must contain exactly one non-missing StudyID.", call. = FALSE)
  }
  if (!is.character(organization) || length(organization) != 1L || is.na(organization)) {
    stop("organization must be a single character value.", call. = FALSE)
  }
  if (!is.numeric(work_item_id_start) || length(work_item_id_start) != 1L ||
      is.na(work_item_id_start) || work_item_id_start < 1) {
    stop("work_item_id_start must be a positive number.", call. = FALSE)
  }

  state_probabilities <- .normalize_state_probabilities(state_probabilities)
  transition_matrix <- .normalize_transition_matrix(transition_matrix)
  .validate_probability(missing_probability, "missing_probability")
  .validate_probability(duplicate_probability, "duplicate_probability")

  data <- df_results
  data$SnapshotDate <- as.Date(data$SnapshotDate)
  if (anyNA(data$SnapshotDate) || anyNA(data$GroupLevel) ||
      anyNA(data$GroupID) || anyNA(data$MetricID)) {
    stop("ActionLog key columns must not contain missing values.", call. = FALSE)
  }
  if ("State" %in% names(data)) {
    invalid_states <- setdiff(stats::na.omit(unique(data$State)), .action_log_states)
    if (length(invalid_states) > 0L) {
      stop("State contains unsupported values.", call. = FALSE)
    }
  }

  data <- data[!is.na(data$Flag) & data$Flag != 0, , drop = FALSE]
  if (nrow(data) == 0L) {
    return(list())
  }
  data <- data[order(
    data$SnapshotDate,
    data$GroupLevel,
    data$GroupID,
    data$MetricID
  ), , drop = FALSE]

  if (is.null(extraction_date)) {
    extraction_date <- max(data$SnapshotDate) + 7
  }
  extraction_date <- as.Date(extraction_date)
  if (length(extraction_date) != 1L || is.na(extraction_date)) {
    stop("extraction_date must be a single date.", call. = FALSE)
  }
  data <- data[data$SnapshotDate <= extraction_date, , drop = FALSE]
  if (nrow(data) == 0L) {
    return(list())
  }

  .with_simulation_seed(seed, function() {
    data$State <- .sample_action_log_states(
      data,
      state_probabilities,
      transition_matrix
    )

    if (missing_probability > 0) {
      data <- data[stats::runif(nrow(data)) >= missing_probability, , drop = FALSE]
    }
    if (nrow(data) == 0L) {
      return(list())
    }

    data$GroupLabel <- .action_log_value(data, "GroupLabel", data$GroupID)
    country <- as.character(.action_log_value(data, "Country", "UNKNOWN"))
    country[is.na(country) | country == ""] <- "UNKNOWN"
    data$Country <- country
    data$GroupInfo <- .action_log_value(
      data,
      "GroupInfo",
      paste0("Country: ", country)
    )
    data$GroupStatus <- .action_log_value(data, "GroupStatus", "Active")
    data$Enrollment <- .action_log_value(data, "Enrollment", NA_integer_)
    data$MetricType <- .action_log_value(data, "MetricType", "KRI")
    data$MetricLabel <- .action_log_value(data, "MetricLabel", data$MetricID)
    data$MetricAbbreviation <- .action_log_value(
      data,
      "MetricAbbreviation",
      data$MetricID
    )
    data$FlagLabel <- .action_log_value(data, "FlagLabel", as.character(data$Flag))
    data$SignalDescription <- .action_log_value(
      data,
      "SignalDescription",
      paste("Synthetic risk signal for", data$MetricID, "at", data$GroupID)
    )
    data$FunctionalArea <- .action_log_value(
      data,
      "FunctionalArea",
      "Central Monitoring"
    )
    data$RecommendedAction <- .action_log_value(
      data,
      "RecommendedAction",
      "Review the synthetic risk signal."
    )
    default_action_taken <- ifelse(
      data$State == "Closed Action",
      "Synthetic action completed.",
      ifelse(
        data$State == "No Action",
        "Synthetic triage found no action required.",
        NA_character_
      )
    )
    data$ActionTaken <- .action_log_value(data, "ActionTaken", default_action_taken)
    data$CTMSID <- .action_log_value(data, "CTMSID", NA_integer_)
    data$Analytics <- .action_log_value(data, "Analytics", "")

    if (duplicate_probability > 0) {
      duplicate_rows <- data[
        stats::runif(nrow(data)) < duplicate_probability,
        ,
        drop = FALSE
      ]
      data <- rbind(data, duplicate_rows)
      data <- data[order(
        data$SnapshotDate,
        data$GroupLevel,
        data$GroupID,
        data$MetricID
      ), , drop = FALSE]
    }

    work_item_ids <- seq.int(
      from = as.integer(work_item_id_start),
      length.out = nrow(data)
    )
    Map(
      function(index, work_item_id) {
        .make_risk_signal_work_item(
          data[index, , drop = FALSE],
          work_item_id,
          organization,
          extraction_date
        )
      },
      seq_len(nrow(data)),
      work_item_ids
    )
  })
}

.action_log_domain_types <- list(
  all_risk_signals = c(
    RiskSignalID = "character", RiskSignalURL = "character",
    StudyID = "character", SnapshotDate = "character",
    GroupLevel = "character", GroupID = "character", GroupLabel = "character",
    Country = "character",
    MetricID = "character", MetricLabel = "character",
    MetricAbbreviation = "character", MetricType = "character",
    SignalDescription = "character", RiskSignalState = "character",
    RiskSignalCreatedDate = "character", RiskSignalResolvedDate = "character"
  ),
  actions = c(
    ActionID = "character", ActionURL = "character", RiskSignalID = "character",
    ActionState = "character", AssignedTo = "character",
    RecommendedAction = "character", ActionTaken = "character",
    FunctionalArea = "character", CTMSID = "character",
    ActionCreatedDate = "character", ActionResolvedDate = "character",
    ActionCriticality = "logical"
  )
)

.action_log_types <- c(
  StudyID = "character", SnapshotDate = "Date", GroupLevel = "character",
  GroupID = "character", MetricID = "character", State = "character",
  AssignedTo = "character", RiskSignalID = "character",
  RiskSignalURL = "character", SignalDescription = "character",
  RecommendedAction = "character", ActionTaken = "character",
  CTMSID = "character", CreatedDate = "Date", ResolvedDate = "Date",
  ExtractionDate = "Date", RiskSignalDuplicateFlag = "logical",
  RelevantSnapshotDate = "Date", RelevantSnapshotFlag = "logical",
  RiskSignalAge = "numeric", FunctionalArea = "character",
  GroupLabel = "character", MetricLabel = "character",
  MetricAbbreviation = "character", Country = "character",
  ActionID = "character", ActionURL = "character", ActionState = "character",
  RiskSignalState = "character", ActionCreatedDate = "Date",
  ActionResolvedDate = "Date", ActionCriticality = "logical", MetricType = "character"
)

.empty_action_log_data <- function(types) {
  as.data.frame(
    lapply(types, function(type) {
      switch(
        type,
        integer = integer(),
        numeric = numeric(),
        logical = logical(),
        Date = as.Date(character()),
        character()
      )
    }),
    stringsAsFactors = FALSE,
    check.names = FALSE
  )
}

.work_item_field <- function(work_item, name) {
  value <- work_item$fields[[name]]
  if (is.null(value) || length(value) == 0L) NA else value
}

.work_item_character <- function(work_item, name) {
  value <- .work_item_field(work_item, name)
  if (is.list(value)) {
    value <- value$displayName
  }
  if (is.null(value) || length(value) == 0L || is.na(value[1])) {
    return(NA_character_)
  }
  as.character(value[1])
}

.project_action_log_work_item <- function(work_item, organization) {
  if (!is.list(work_item) || !is.list(work_item$fields)) {
    return(NULL)
  }
  metric_type <- .work_item_character(work_item, "Custom.MetricType")
  if (!is.na(metric_type) && toupper(trimws(metric_type)) == "QTL") {
    return(NULL)
  }
  work_item_id <- as.character(work_item$id)
  project <- .work_item_character(work_item, "System.TeamProject")
  browser_url <- work_item$browser_url
  if (is.null(browser_url) || length(browser_url) == 0L || is.na(browser_url)) {
    browser_url <- paste0(
      "https://dev.azure.com/", organization, "/", project,
      "/_workitems/edit/", work_item_id
    )
  }
  resolved_date <- .work_item_character(
    work_item,
    "Microsoft.VSTS.Common.ResolvedDate"
  )
  if (is.na(resolved_date)) {
    resolved_date <- .work_item_character(
      work_item,
      "Microsoft.VSTS.Common.ClosedDate"
    )
  }

  list(
    all_risk_signals = data.frame(
      RiskSignalID = work_item_id,
      RiskSignalURL = as.character(browser_url),
      StudyID = project,
      SnapshotDate = .work_item_character(work_item, "Custom.SnapshotDate"),
      GroupLevel = .work_item_character(work_item, "Custom.GroupLevel"),
      GroupID = .work_item_character(work_item, "Custom.GroupID"),
      GroupLabel = .work_item_character(work_item, "Custom.GroupLabel"),
      Country = .work_item_character(work_item, "Custom.Country"),
      MetricID = .work_item_character(work_item, "Custom.MetricID"),
      MetricLabel = .work_item_character(work_item, "Custom.MetricLabel"),
      MetricAbbreviation = .work_item_character(
        work_item,
        "Custom.MetricAbbreviation"
      ),
      MetricType = metric_type,
      SignalDescription = .work_item_character(
        work_item,
        "Custom.SignalDescription"
      ),
      RiskSignalState = .work_item_character(work_item, "System.State"),
      RiskSignalCreatedDate = .work_item_character(
        work_item,
        "System.CreatedDate"
      ),
      RiskSignalResolvedDate = resolved_date,
      stringsAsFactors = FALSE
    ),
    actions = data.frame(
      ActionID = work_item_id,
      ActionURL = as.character(browser_url),
      RiskSignalID = work_item_id,
      ActionState = .work_item_character(work_item, "System.State"),
      AssignedTo = .work_item_character(work_item, "System.AssignedTo"),
      RecommendedAction = .work_item_character(
        work_item,
        "Custom.RecommendedAction"
      ),
      ActionTaken = .work_item_character(work_item, "Custom.ActionTaken"),
      FunctionalArea = .work_item_character(
        work_item,
        "Custom.FunctionalArea"
      ),
      CTMSID = .work_item_character(work_item, "Custom.CTMSID"),
      ActionCreatedDate = .work_item_character(work_item, "System.CreatedDate"),
      ActionResolvedDate = resolved_date,
      ActionCriticality = NA,
      stringsAsFactors = FALSE
    )
  )
}

#' Project synthetic ADO work items into source-neutral Action Log domains
#'
#' Projects non-QTL synthetic Risk Signal work items into the source-neutral
#' `AllRiskSignals` and `Actions` field contracts used by Action Log consumers.
#'
#' @param work_items A list of ADO-compatible Risk Signal work items, typically
#'   returned by [simulate_risk_signal_work_items()].
#' @param organization Azure DevOps organization used to construct fallback
#'   work-item URLs.
#'
#' @return A named list containing `all_risk_signals` and `actions` data frames.
#' @export
project_action_log_domains <- function(
    work_items,
    organization = "example-org") {
  if (!is.list(work_items)) {
    stop("work_items must be a list.", call. = FALSE)
  }
  if (!is.character(organization) || length(organization) != 1L ||
      is.na(organization)) {
    stop("organization must be a single character value.", call. = FALSE)
  }
  rows <- Filter(
    Negate(is.null),
    lapply(work_items, .project_action_log_work_item, organization = organization)
  )
  if (length(rows) == 0L) {
    return(lapply(.action_log_domain_types, .empty_action_log_data))
  }

  list(
    all_risk_signals = do.call(
      rbind,
      lapply(rows, `[[`, "all_risk_signals")
    )[names(.action_log_domain_types$all_risk_signals)],
    actions = do.call(rbind, lapply(rows, `[[`, "actions"))[
      names(.action_log_domain_types$actions)
    ]
  )
}

.configure_action_log_domains <- function(domains, actions_per_signal, action_states) {
  signal_count <- nrow(domains$all_risk_signals)
  if (!is.numeric(actions_per_signal) || anyNA(actions_per_signal) ||
      any(!is.finite(actions_per_signal)) || any(actions_per_signal < 0) ||
      any(actions_per_signal != floor(actions_per_signal)) ||
      !length(actions_per_signal) %in% c(1L, signal_count)) {
    stop("actions_per_signal must contain non-negative integer counts per signal.", call. = FALSE)
  }
  counts <- rep(actions_per_signal, length.out = signal_count)
  indexes <- rep(seq_len(signal_count), times = counts)
  domains$actions <- domains$actions[indexes, , drop = FALSE]
  if (any(counts > 1L)) {
    domains$actions$ActionID <- paste0(
      "ACT-", domains$actions$RiskSignalID, "-", sequence(counts)
    )
    domains$actions$ActionURL <- paste0(
      "https://example.invalid/actions/", domains$actions$ActionID
    )
  }
  if (!is.null(action_states)) {
    if (!is.character(action_states) || anyNA(action_states) ||
        any(!action_states %in% .action_log_states) ||
        !length(action_states) %in% c(1L, nrow(domains$actions))) {
      stop("action_states must contain supported states for each generated action.", call. = FALSE)
    }
    domains$actions$ActionState <- rep(action_states, length.out = nrow(domains$actions))
    domains$actions$ActionResolvedDate[
      !domains$actions$ActionState %in% c("No Action", "Closed Action")
    ] <- NA_character_
    resolved <- domains$actions$ActionState %in% c("No Action", "Closed Action") &
      is.na(domains$actions$ActionResolvedDate)
    domains$actions$ActionResolvedDate[resolved] <-
      domains$actions$ActionCreatedDate[resolved]
  }
  row.names(domains$actions) <- NULL
  domains
}

.build_synthetic_action_log <- function(domains, extraction_date) {
  risk_signals <- domains$all_risk_signals
  actions <- domains$actions
  if (nrow(risk_signals) == 0L) {
    return(.empty_action_log_data(.action_log_types))
  }

  risk_signals$SnapshotDate <- as.Date(substr(risk_signals$SnapshotDate, 1, 10))
  order_index <- order(
    risk_signals$StudyID,
    risk_signals$SnapshotDate,
    risk_signals$GroupLevel,
    risk_signals$GroupID,
    risk_signals$MetricID,
    factor(risk_signals$RiskSignalState, levels = c(
      "Open Action", "Closed Action", "Awaiting Triage", "No Action"
    ))
  )
  risk_signals <- risk_signals[order_index, , drop = FALSE]
  duplicate_key <- with(
    risk_signals,
    paste(StudyID, SnapshotDate, GroupLevel, GroupID, MetricID, sep = "\r")
  )
  duplicate_flag <- stats::ave(
    seq_along(duplicate_key),
    duplicate_key,
    FUN = seq_along
  ) > 1L
  action_indexes <- lapply(risk_signals$RiskSignalID, function(signal_id) {
    matches <- which(actions$RiskSignalID == signal_id)
    if (length(matches) == 0L) NA_integer_ else matches
  })
  signal_index <- rep(seq_len(nrow(risk_signals)), lengths(action_indexes))
  risk_signals <- risk_signals[signal_index, , drop = FALSE]
  actions <- actions[unlist(action_indexes), , drop = FALSE]
  duplicate_flag <- duplicate_flag[signal_index]
  state <- ifelse(
    is.na(actions$ActionID),
    risk_signals$RiskSignalState,
    actions$ActionState
  )
  resolved_date <- as.Date(substr(
    ifelse(
      is.na(actions$ActionID),
      risk_signals$RiskSignalResolvedDate,
      actions$ActionResolvedDate
    ),
    1,
    10
  ))
  relevant_date <- as.Date(rep(NA_character_, nrow(risk_signals)))
  history_key <- with(
    risk_signals,
    paste(StudyID, GroupLevel, GroupID, MetricID, sep = "\r")
  )
  for (key in unique(history_key)) {
    indexes <- which(history_key == key)
    history_state <- state[indexes]
    history_date <- risk_signals$SnapshotDate[indexes]
    selected <- if (any(history_state == "Open Action")) {
      min(history_date[history_state == "Open Action"])
    } else if (any(history_state == "Closed Action")) {
      max(history_date[history_state == "Closed Action"])
    } else if (any(history_state == "Awaiting Triage")) {
      min(history_date[history_state == "Awaiting Triage"])
    } else {
      min(history_date)
    }
    relevant_date[indexes] <- selected
  }
  age_end <- ifelse(
    state %in% c("No Action", "Closed Action"),
    as.character(resolved_date),
    as.character(extraction_date)
  )

  action_log <- data.frame(
    StudyID = risk_signals$StudyID,
    SnapshotDate = risk_signals$SnapshotDate,
    GroupLevel = risk_signals$GroupLevel,
    GroupID = risk_signals$GroupID,
    MetricID = risk_signals$MetricID,
    State = state,
    AssignedTo = actions$AssignedTo,
    RiskSignalID = risk_signals$RiskSignalID,
    RiskSignalURL = risk_signals$RiskSignalURL,
    SignalDescription = risk_signals$SignalDescription,
    RecommendedAction = actions$RecommendedAction,
    ActionTaken = actions$ActionTaken,
    CTMSID = actions$CTMSID,
    CreatedDate = as.Date(substr(risk_signals$RiskSignalCreatedDate, 1, 10)),
    ResolvedDate = resolved_date,
    ExtractionDate = rep(as.Date(extraction_date), nrow(risk_signals)),
    RiskSignalDuplicateFlag = as.logical(duplicate_flag),
    RelevantSnapshotDate = relevant_date,
    RelevantSnapshotFlag = relevant_date == risk_signals$SnapshotDate,
    RiskSignalAge = as.numeric(
      as.Date(age_end) - risk_signals$SnapshotDate
    ) + 1,
    FunctionalArea = actions$FunctionalArea,
    GroupLabel = risk_signals$GroupLabel,
    MetricLabel = risk_signals$MetricLabel,
    MetricAbbreviation = risk_signals$MetricAbbreviation,
    Country = risk_signals$Country,
    ActionID = actions$ActionID,
    ActionURL = actions$ActionURL,
    ActionState = actions$ActionState,
    RiskSignalState = risk_signals$RiskSignalState,
    ActionCreatedDate = as.Date(substr(actions$ActionCreatedDate, 1, 10)),
    ActionResolvedDate = as.Date(substr(actions$ActionResolvedDate, 1, 10)),
    ActionCriticality = actions$ActionCriticality,
    MetricType = risk_signals$MetricType,
    stringsAsFactors = FALSE
  )
  action_log <- action_log[order(
    action_log$StudyID, action_log$SnapshotDate, action_log$GroupLevel,
    action_log$GroupID, action_log$MetricID,
    factor(action_log$State, levels = c(
      "Open Action", "Closed Action", "Awaiting Triage", "No Action"
    )), action_log$ActionID
  ), names(.action_log_types), drop = FALSE]
  row.names(action_log) <- NULL
  action_log
}

#' Simulate source-neutral Action Log input domains
#'
#' Generates deterministic ADO-compatible Risk Signal work items and projects
#' them into the source-neutral `AllRiskSignals` and `Actions` domains defined
#' by the current `{grail}` Action Log contract.
#'
#' @inheritParams simulate_risk_signal_work_items
#' @param actions_per_signal Non-negative action count, or one count per
#'   generated signal. Zero retains an unactioned signal; counts above one
#'   generate distinct character action identifiers.
#' @param action_states Optional supported action state, or one state per
#'   generated action, independent of the risk-signal state.
#'
#' @return A named list containing the raw `work_items`, projected
#'   `all_risk_signals`, and projected `actions`.
#' @export
simulate_action_log_domains <- function(
    df_results,
    state_probabilities = c(
      "Awaiting Triage" = 0.2,
      "No Action" = 0.4,
      "Open Action" = 0.2,
      "Closed Action" = 0.2
    ),
    transition_matrix = NULL,
    missing_probability = 0,
    duplicate_probability = 0,
    seed = NULL,
    extraction_date = NULL,
    work_item_id_start = 900000L,
    organization = "example-org",
    actions_per_signal = 1L,
    action_states = NULL) {
  work_items <- simulate_risk_signal_work_items(
    df_results = df_results,
    state_probabilities = state_probabilities,
    transition_matrix = transition_matrix,
    missing_probability = missing_probability,
    duplicate_probability = duplicate_probability,
    seed = seed,
    extraction_date = extraction_date,
    work_item_id_start = work_item_id_start,
    organization = organization
  )
  domains <- project_action_log_domains(
    work_items,
    organization = organization
  )

  domains <- .configure_action_log_domains(domains, actions_per_signal, action_states)
  c(list(work_items = work_items), domains)
}

#' Simulate a frozen ActionLog extraction
#'
#' Creates raw ADO-compatible work items, projects them to source-neutral
#' domains, and builds a deterministic final ActionLog without network access.
#' Multiple signal snapshots describe the current extracted states of those
#' signals, not a state-change history. Generate and retain separate extractions
#' to represent what was known at different scoring runs.
#'
#' @inheritParams simulate_action_log_domains
#' @param include_intermediates If `TRUE`, return raw work items,
#'   `all_risk_signals`, `actions`, and the final `action_log` in a named list.
#'
#' @return An ActionLog data frame, or a named list of all three schema layers.
#' @export
simulate_action_log <- function(
    df_results,
    state_probabilities = c(
      "Awaiting Triage" = 0.2,
      "No Action" = 0.4,
      "Open Action" = 0.2,
      "Closed Action" = 0.2
    ),
    transition_matrix = NULL,
    missing_probability = 0,
    duplicate_probability = 0,
    seed = NULL,
    extraction_date = NULL,
    work_item_id_start = 900000L,
    organization = "example-org",
    include_intermediates = FALSE,
    actions_per_signal = 1L,
    action_states = NULL) {
  if (is.null(extraction_date)) {
    snapshot_dates <- as.Date(df_results$SnapshotDate)
    if (length(snapshot_dates) == 0L || all(is.na(snapshot_dates))) {
      stop("df_results must contain at least one valid SnapshotDate.", call. = FALSE)
    }
    extraction_date <- max(snapshot_dates, na.rm = TRUE) + 7
  }
  extraction_date <- as.Date(extraction_date)

  work_items <- simulate_risk_signal_work_items(
    df_results = df_results,
    state_probabilities = state_probabilities,
    transition_matrix = transition_matrix,
    missing_probability = missing_probability,
    duplicate_probability = duplicate_probability,
    seed = seed,
    extraction_date = extraction_date,
    work_item_id_start = work_item_id_start,
    organization = organization
  )
  domains <- project_action_log_domains(
    work_items,
    organization = organization
  )
  domains <- .configure_action_log_domains(domains, actions_per_signal, action_states)
  action_log <- .build_synthetic_action_log(domains, extraction_date)

  if (isTRUE(include_intermediates)) {
    return(c(
      list(work_items = work_items),
      domains,
      list(action_log = action_log)
    ))
  }
  action_log
}

#' Simulate source-aligned review scenarios
#'
#' Assigns reproducible Open, Closed, No Action and Awaiting Triage states to
#' actual flagged site/KRI snapshots. Previously flagged, currently green
#' findings receive Closed states, with the first subsequent green snapshot as
#' the resolution-date proxy. Snapshot dates remain proxies: no verified
#' decision dates or coverage are manufactured. Row order does not affect output.
#'
#' @param df_results Reporting results with StudyID, Date SnapshotDate,
#'   GroupLevel, GroupID, MetricID and numeric Flag columns.
#' @param extraction_date Frozen extraction date; defaults to the latest result.
#' @param work_item_id_start First synthetic work item identifier.
#' @return A canonical ActionLog data frame.
#' @export
simulate_action_log_reviews <- function(
    df_results, extraction_date = NULL,
    work_item_id_start = 900001L) {
  keys <- c("StudyID", "SnapshotDate", "GroupLevel", "GroupID", "MetricID")
  if (!is.data.frame(df_results) || !all(c(keys, "Flag") %in% names(df_results)) ||
      !inherits(df_results$SnapshotDate, "Date") || !is.numeric(df_results$Flag) ||
      anyNA(df_results[keys])) {
    stop("df_results requires complete reporting keys, Date SnapshotDate and numeric Flag.", call. = FALSE)
  }
  empty <- .empty_action_log_data(.action_log_types)
  if (!nrow(df_results)) return(empty)
  if (is.null(extraction_date)) extraction_date <- max(df_results$SnapshotDate)
  extraction_date <- as.Date(extraction_date)
  if (length(extraction_date) != 1L || is.na(extraction_date)) {
    stop("extraction_date must be a single valid date.", call. = FALSE)
  }
  results <- df_results[df_results$GroupLevel == "Site" &
    grepl("^Analysis_kri", df_results$MetricID) & df_results$SnapshotDate <= extraction_date, , drop = FALSE]
  if (!nrow(results)) return(empty)
  results <- results[order(results$StudyID, results$MetricID, results$GroupID, results$SnapshotDate), , drop = FALSE]
  pair_key <- function(data) paste(data$StudyID, data$GroupLevel, data$GroupID, data$MetricID, sep = "\r")
  latest <- results[!duplicated(pair_key(results), fromLast = TRUE), , drop = FALSE]
  latest$State <- NA_character_
  for (metric in unique(paste(latest$StudyID, latest$MetricID, sep = "\r"))) {
    indexes <- which(paste(latest$StudyID, latest$MetricID, sep = "\r") == metric)
    latest$State[indexes] <- rep(c("Open Action", "Closed Action", "Awaiting Triage", "No Action", "Open Action", "No Action"), length.out = length(indexes))
  }
  latest$State[!is.na(latest$Flag) & latest$Flag == 0] <- "Closed Action"
  flagged <- results[!is.na(results$Flag) & results$Flag != 0, , drop = FALSE]
  if (!nrow(flagged)) return(empty)
  flagged$State <- latest$State[match(pair_key(flagged), pair_key(latest))]
  flagged <- flagged[order(flagged$SnapshotDate, flagged$GroupLevel, flagged$GroupID, flagged$MetricID), , drop = FALSE]
  counts <- ifelse(flagged$State == "Closed Action", 2L, ifelse(flagged$State == "Open Action", 1L, 0L))
  action_log <- simulate_action_log(flagged, seed = 134, extraction_date = extraction_date,
    work_item_id_start = work_item_id_start, actions_per_signal = counts)
  green <- results[!is.na(results$Flag) & results$Flag == 0, , drop = FALSE]
  for (i in seq_len(nrow(action_log))) {
    if (action_log$State[[i]] != "Closed Action") next
    dates <- green$SnapshotDate[
      pair_key(green) == pair_key(action_log[i, , drop = FALSE]) &
        green$SnapshotDate > action_log$SnapshotDate[[i]]
    ]
    if (length(dates)) {
      action_log$ResolvedDate[[i]] <- min(dates)
      action_log$ActionResolvedDate[[i]] <- min(dates)
    }
  }
  action_log
}

#' Simulate deterministic Action Log lookback scenarios
#'
#' Builds three-snapshot histories that exercise action-window boundaries for
#' downstream scoring tests. The scenarios cover an older open action, a recent
#' closed action, a current open action, no action, and awaiting triage.
#'
#' @param study_id Study identifier for the synthetic histories.
#' @param snapshot_dates Exactly three ordered snapshot dates.
#' @param work_item_id_start First synthetic ADO work item ID.
#' @param organization Azure DevOps organization used only to construct URLs.
#'
#' @return A named list containing `reporting_results`, scenario `expectations`,
#'   raw `work_items`, source-neutral `all_risk_signals` and `actions`, and the
#'   final `action_log`.
#' @export
simulate_action_log_lookback_scenarios <- function(
    study_id = "SYNTHETIC-STUDY",
    snapshot_dates = as.Date(c("2026-01-31", "2026-02-28", "2026-03-31")),
    work_item_id_start = 910000L,
    organization = "example-org") {
  snapshot_dates <- as.Date(snapshot_dates)
  if (length(snapshot_dates) != 3L || anyNA(snapshot_dates) ||
      is.unsorted(snapshot_dates, strictly = TRUE)) {
    stop("snapshot_dates must contain exactly three increasing dates.", call. = FALSE)
  }
  if (!is.character(study_id) || length(study_id) != 1L ||
      is.na(study_id) || study_id == "") {
    stop("study_id must be a single non-empty character value.", call. = FALSE)
  }

  scenarios <- data.frame(
    Scenario = c(
      "older-open", "recent-closed", "current-open", "no-action",
      "awaiting-triage"
    ),
    GroupID = as.character(1001:1005),
    stringsAsFactors = FALSE
  )
  states <- list(
    c("Open Action", "No Action", "No Action"),
    c("No Action", "Closed Action", "No Action"),
    c("No Action", "No Action", "Open Action"),
    rep("No Action", 3),
    c("No Action", "No Action", "Awaiting Triage")
  )
  reporting_results <- do.call(rbind, lapply(seq_len(nrow(scenarios)), function(index) {
    data.frame(
      StudyID = study_id,
      SnapshotDate = snapshot_dates,
      GroupLevel = "Site",
      GroupID = scenarios$GroupID[index],
      MetricID = paste0("Analysis_kri", sprintf("%04d", index)),
      Flag = 1L,
      State = states[[index]],
      Country = "US",
      Scenario = scenarios$Scenario[index],
      stringsAsFactors = FALSE
    )
  }))
  expectations <- data.frame(
    scenarios,
    Lookback1 = c(FALSE, FALSE, TRUE, FALSE, FALSE),
    Lookback2 = c(FALSE, TRUE, TRUE, FALSE, FALSE),
    Lookback3 = c(TRUE, TRUE, TRUE, FALSE, FALSE),
    stringsAsFactors = FALSE
  )
  simulated <- simulate_action_log(
    reporting_results,
    extraction_date = max(snapshot_dates) + 7,
    work_item_id_start = work_item_id_start,
    organization = organization,
    include_intermediates = TRUE
  )

  c(
    list(reporting_results = reporting_results, expectations = expectations),
    simulated
  )
}
#' Freeze ActionLog lifecycle dates across extractions
#'
#' When an ActionLog is stacked from one [simulate_action_log_reviews()]
#' extraction per snapshot, each extraction stamps its own creation and
#' resolution dates. This keeps the first-observed `CreatedDate` per risk
#' signal and `ResolvedDate`, `ActionCreatedDate`, and `ActionResolvedDate` per
#' action (or per signal when it has no action), then recomputes
#' `RiskSignalAge` from those dates.
#'
#' @param action_log A stacked ActionLog data frame.
#' @returns `action_log` with frozen lifecycle dates.
#' @keywords internal
.freeze_action_log_lifecycle <- function(action_log) {
  extraction_order <- order(action_log$ExtractionDate, method = "radix")
  fields <- c(
    "CreatedDate",
    "ResolvedDate",
    "ActionCreatedDate",
    "ActionResolvedDate"
  )
  for (field in fields) {
    identifiers <- switch(
      field,
      CreatedDate = action_log$RiskSignalID,
      ResolvedDate = ifelse(
        is.na(action_log$ActionID),
        action_log$RiskSignalID,
        action_log$ActionID
      ),
      action_log$ActionID
    )
    keys <- paste(action_log$StudyID, identifiers, sep = "\r")
    present <- !is.na(identifiers) & !is.na(action_log[[field]])
    observed <- extraction_order[present[extraction_order]]
    first <- observed[!duplicated(keys[observed])]
    action_log[[field]][present] <- action_log[[field]][first][
      match(keys[present], keys[first])
    ]
  }
  end_date <- action_log$ExtractionDate
  resolved <- action_log$State %in% c("No Action", "Closed Action")
  end_date[resolved] <- action_log$ResolvedDate[resolved]
  action_log$RiskSignalAge <- as.numeric(end_date - action_log$SnapshotDate) + 1
  action_log
}

#' Use one action ID scheme across stacked extractions
#'
#' The simulator reuses the work item ID as `ActionID` when no signal in an
#' extraction has more than one action, and uses `ACT-<signal>-<index>`
#' otherwise. Stacked extractions can mix the schemes, so the same action
#' changes identity. This rewrites single-action IDs (and their URLs) to
#' `ACT-<signal>-1`, so [.freeze_action_log_lifecycle()] can match them.
#'
#' @param action_log A stacked ActionLog data frame.
#' @returns `action_log` with consistent `ActionID` and `ActionURL` values.
#' @keywords internal
.stabilize_action_ids <- function(action_log) {
  single <- !is.na(action_log$ActionID) &
    action_log$ActionID == action_log$RiskSignalID
  action_log$ActionID[single] <- paste0(
    "ACT-", action_log$RiskSignalID[single], "-1"
  )
  action_log$ActionURL[single] <- paste0(
    "https://example.invalid/actions/", action_log$ActionID[single]
  )
  action_log
}

#' Use an AI skill to add data to the test data bundles
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Install an AI skill into a package repository to guide adding data to the
#' gsm test data bundles. The skill covers three changes:
#'
#' * A new raw domain: a gsm.mapping workflow, then a gsm.datasim generator,
#'   domain registry entry, and bundle config entry.
#' * A new KRI: a gsm.kri (or gsm.qtl) workflow, which the next bundle runs.
#' * A new object: built in gsm.datasim, published in a test data bundle,
#'   served and documented in gsm.core, and used in downstream packages.
#'
#' @param strTargetDir (`length-1 character`) Path to the directory, relative
#'   to the package root, where the skill should be added. The skill is
#'   installed as `<strTargetDir>/<skill-name>/SKILL.md`.
#' @param lglOverwrite (`length-1 logical`) Whether to overwrite the skill file
#'   if it already exists.
#' @param strPkgRoot (`length-1 character`) The path to a directory in the
#'   package. Will be expanded to the package root using [pkgload::pkg_path()].
#' @returns The path to the created skill file (invisibly).
#' @export
#' @examplesIf interactive()
#'
#'   Skill_AddDataset()
Skill_AddDataset <- function(
  strTargetDir = ".agent/skills",
  lglOverwrite = TRUE,
  strPkgRoot = "."
) {
  InstallSkill(
    "add dataset",
    strTargetDir = strTargetDir,
    lglOverwrite = lglOverwrite,
    strPkgRoot = strPkgRoot
  )
}

#' Install a skill from gsm.datasim into a package repo
#'
#' @param strSkillName (`length-1 character`) The name of the skill. Converted
#'   to lowercase, with whitespace replaced by hyphens, to find the skill in
#'   gsm.datasim's `skills`.
#' @param envCall (`environment`) The environment to use for error reporting.
#' @inheritParams Skill_AddDataset
#' @returns The path to the created skill file (invisibly).
#' @keywords internal
InstallSkill <- function(
  strSkillName,
  strTargetDir = ".agent/skills",
  lglOverwrite = TRUE,
  strPkgRoot = ".",
  envCall = rlang::caller_env()
) {
  strSkillName <- stringr::str_replace_all(tolower(strSkillName), "\\s+", "-")
  strPkgRoot <- GetPkgRoot(strPkgRoot, envCall = envCall)
  strTargetPath <- fs::path(strPkgRoot, strTargetDir, strSkillName, "SKILL.md")
  fs::dir_create(fs::path_dir(strTargetPath))
  strSourcePath <- fs::path_package(
    "gsm.datasim",
    "skills",
    strSkillName,
    "SKILL.md"
  )
  strCreatedPath <- fs::file_copy(
    strSourcePath,
    strTargetPath,
    overwrite = lglOverwrite
  )
  cli::cli_inform("File installed. Edit at {.path {strCreatedPath}}.")
  return(invisible(strCreatedPath))
}

#' Find the root of the package repo
#'
#' @inheritParams InstallSkill
#' @returns The path to the root of the package.
#' @keywords internal
GetPkgRoot <- function(strPkgRoot, envCall = rlang::caller_env()) {
  rlang::check_installed("pkgload", "to find the package root.", call = envCall)
  tryCatch(
    pkgload::pkg_path(strPkgRoot),
    pkgload_no_desc = function(cnd) {
      cli::cli_abort(
        c(
          "{.arg strPkgRoot} must be a path within an R package.",
          i = "No package DESCRIPTION file could be found at {.path {fs::path_abs(strPkgRoot)}}."
        ),
        call = envCall,
        class = "gsm.datasim-error-not_package"
      )
    }
  )
}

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
#'   if it already exists and differs from the bundled skill. If `FALSE` (the
#'   default), a differing file throws an error, so local edits are never
#'   replaced silently. A file that already matches the bundled skill (ignoring
#'   line endings) is left as is.
#' @param strPkgRoot (`length-1 character`) The path to a directory in the
#'   package. Will be expanded to the package root using [pkgload::pkg_path()].
#' @returns The path to the installed skill file (invisibly).
#' @export
#' @examplesIf interactive()
#'
#'   Skill_AddDataset()
Skill_AddDataset <- function(
  strTargetDir = ".agent/skills",
  lglOverwrite = FALSE,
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
#' @returns The path to the installed skill file (invisibly).
#' @keywords internal
InstallSkill <- function(
  strSkillName,
  strTargetDir = ".agent/skills",
  lglOverwrite = FALSE,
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
  if (fs::file_exists(strTargetPath)) {
    if (IsSameText(strSourcePath, strTargetPath)) {
      cli::cli_inform("Skill is already up to date at {.path {strTargetPath}}.")
      return(invisible(strTargetPath))
    }
    if (!lglOverwrite) {
      cli::cli_abort(
        c(
          "A different skill file already exists at {.path {strTargetPath}}.",
          i = "Use {.code lglOverwrite = TRUE} to replace it with the bundled skill."
        ),
        call = envCall,
        class = "gsm.datasim-error-file_exists"
      )
    }
  }
  strCreatedPath <- fs::file_copy(
    strSourcePath,
    strTargetPath,
    overwrite = lglOverwrite
  )
  cli::cli_inform("File installed. Edit at {.path {strCreatedPath}}.")
  return(invisible(strCreatedPath))
}

#' Compare two text files, ignoring line endings
#'
#' @param strPathA,strPathB (`length-1 character`) Paths to the files.
#' @returns `TRUE` if the files have the same text after converting CRLF line
#'   endings to LF, otherwise `FALSE`.
#' @keywords internal
IsSameText <- function(strPathA, strPathB) {
  ReadText <- function(strPath) {
    strText <- readChar(strPath, fs::file_size(strPath), useBytes = TRUE)
    gsub("\r\n", "\n", paste0(strText, collapse = ""), fixed = TRUE)
  }
  identical(ReadText(strPathA), ReadText(strPathB))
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

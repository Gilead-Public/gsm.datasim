local_skill_pkg <- function(env = parent.frame()) {
  strPkgRoot <- withr::local_tempdir(.local_envir = env)
  writeLines("Package: skilltest", fs::path(strPkgRoot, "DESCRIPTION"))
  fs::path_real(strPkgRoot)
}

local_existing_skill <- function(
  strPkgRoot,
  chrLines,
  strSkillName = "add-dataset",
  strEol = "\n"
) {
  strTarget <- fs::dir_create(
    fs::path(strPkgRoot, ".agent", "skills", strSkillName)
  )
  strPath <- fs::path(strTarget, "SKILL.md")
  con <- file(strPath, open = "wb")
  on.exit(close(con))
  writeLines(chrLines, con, sep = strEol, useBytes = TRUE)
  strPath
}

read_skill_source <- function(strSkillName) {
  readLines(fs::path_package("gsm.datasim", "skills", strSkillName, "SKILL.md"))
}

read_frontmatter <- function(chrLines) {
  intFences <- which(chrLines == "---")
  yaml::yaml.load(chrLines[(intFences[[1]] + 1):(intFences[[2]] - 1)])
}

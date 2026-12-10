local_skill_pkg <- function(env = parent.frame()) {
  strPkgRoot <- withr::local_tempdir(.local_envir = env)
  writeLines("Package: skilltest", fs::path(strPkgRoot, "DESCRIPTION"))
  fs::path_real(strPkgRoot)
}

read_skill_source <- function(strSkillName) {
  readLines(fs::path_package("gsm.datasim", "skills", strSkillName, "SKILL.md"))
}

read_frontmatter <- function(chrLines) {
  intFences <- which(chrLines == "---")
  yaml::yaml.load(chrLines[(intFences[[1]] + 1):(intFences[[2]] - 1)])
}

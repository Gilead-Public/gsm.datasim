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

test_that("the add-dataset skill has valid frontmatter (#181)", {
  chrLines <- read_skill_source("add-dataset")
  expect_identical(chrLines[[1]], "---")
  lFrontmatter <- read_frontmatter(chrLines)
  expect_identical(lFrontmatter$name, "add-dataset")
  expect_type(lFrontmatter$description, "character")
  expect_gt(nchar(lFrontmatter$description), 0)
  expect_lte(nchar(lFrontmatter$description), 1024)
})

test_that("Skill_AddDataset() installs the skill into .agent/skills (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  expect_message(
    strPath <- Skill_AddDataset(strPkgRoot = strPkgRoot),
    "installed"
  )
  expect_equal(
    fs::path_real(strPath),
    fs::path(strPkgRoot, ".agent", "skills", "add-dataset", "SKILL.md")
  )
  expect_identical(readLines(strPath), read_skill_source("add-dataset"))
})

test_that("Skill_AddDataset() returns the path invisibly (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  expect_invisible(
    suppressMessages(Skill_AddDataset(strPkgRoot = strPkgRoot))
  )
})

test_that("Skill_AddDataset() overwrites an existing skill by default (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strTarget <- fs::path(strPkgRoot, ".agent", "skills", "add-dataset")
  fs::dir_create(strTarget)
  writeLines("old skill", fs::path(strTarget, "SKILL.md"))
  strPath <- suppressMessages(Skill_AddDataset(strPkgRoot = strPkgRoot))
  expect_identical(readLines(strPath), read_skill_source("add-dataset"))
})

test_that("Skill_AddDataset() keeps an existing skill when lglOverwrite is FALSE (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strTarget <- fs::path(strPkgRoot, ".agent", "skills", "add-dataset")
  fs::dir_create(strTarget)
  writeLines("old skill", fs::path(strTarget, "SKILL.md"))
  expect_error(
    Skill_AddDataset(strPkgRoot = strPkgRoot, lglOverwrite = FALSE)
  )
  expect_identical(readLines(fs::path(strTarget, "SKILL.md")), "old skill")
})

test_that("Skill_AddDataset() installs into strTargetDir (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strPath <- suppressMessages(
    Skill_AddDataset(strTargetDir = ".github/skills", strPkgRoot = strPkgRoot)
  )
  expect_equal(
    fs::path_real(strPath),
    fs::path(strPkgRoot, ".github", "skills", "add-dataset", "SKILL.md")
  )
})

test_that("Skill_AddDataset() installs at the package root from a subdirectory (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strSubdir <- fs::dir_create(fs::path(strPkgRoot, "R"))
  strPath <- suppressMessages(Skill_AddDataset(strPkgRoot = strSubdir))
  expect_equal(
    fs::path_real(strPath),
    fs::path(strPkgRoot, ".agent", "skills", "add-dataset", "SKILL.md")
  )
})

test_that("Skill_AddDataset() errors outside a package (#181)", {
  skip_if_not_installed("pkgload")
  strDir <- withr::local_tempdir()
  expect_error(
    Skill_AddDataset(strPkgRoot = strDir),
    class = "gsm.datasim-error-not_package"
  )
})

test_that("InstallSkill() normalizes the skill name (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strPath <- suppressMessages(
    InstallSkill("Add  Dataset", strPkgRoot = strPkgRoot)
  )
  expect_equal(
    fs::path_real(strPath),
    fs::path(strPkgRoot, ".agent", "skills", "add-dataset", "SKILL.md")
  )
})

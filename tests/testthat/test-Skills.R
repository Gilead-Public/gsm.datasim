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

test_that("Skill_AddDataset() does not overwrite a different skill by default (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strPath <- local_existing_skill(strPkgRoot, "old skill")
  expect_error(
    Skill_AddDataset(strPkgRoot = strPkgRoot),
    class = "gsm.datasim-error-file_exists"
  )
  expect_identical(readLines(strPath), "old skill")
})

test_that("Skill_AddDataset() errors on a different skill when lglOverwrite is FALSE (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strPath <- local_existing_skill(strPkgRoot, "old skill")
  cnd <- expect_error(
    Skill_AddDataset(strPkgRoot = strPkgRoot, lglOverwrite = FALSE),
    class = "gsm.datasim-error-file_exists"
  )
  expect_match(conditionMessage(cnd), "SKILL.md", fixed = TRUE)
  expect_match(conditionMessage(cnd), "lglOverwrite = TRUE", fixed = TRUE)
  expect_identical(readLines(strPath), "old skill")
})

test_that("Skill_AddDataset() overwrites a different skill when lglOverwrite is TRUE (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strPath <- local_existing_skill(strPkgRoot, "old skill")
  expect_message(
    Skill_AddDataset(strPkgRoot = strPkgRoot, lglOverwrite = TRUE),
    "installed"
  )
  expect_identical(readLines(strPath), read_skill_source("add-dataset"))
})

test_that("Skill_AddDataset() reports a matching skill as up to date (#181)", {
  skip_if_not_installed("pkgload")
  for (lglOverwrite in c(FALSE, TRUE)) {
    strPkgRoot <- local_skill_pkg()
    strPath <- local_existing_skill(
      strPkgRoot,
      read_skill_source("add-dataset")
    )
    rawBefore <- readBin(strPath, "raw", fs::file_size(strPath))
    expect_message(
      strResult <- Skill_AddDataset(
        strPkgRoot = strPkgRoot,
        lglOverwrite = lglOverwrite
      ),
      "up to date"
    )
    expect_equal(fs::path_real(strResult), fs::path_real(strPath))
    expect_identical(readBin(strPath, "raw", fs::file_size(strPath)), rawBefore)
  }
})

test_that("Skill_AddDataset() ignores line endings when checking for a match (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  strPath <- local_existing_skill(
    strPkgRoot,
    read_skill_source("add-dataset"),
    strEol = "\r\n"
  )
  rawBefore <- readBin(strPath, "raw", fs::file_size(strPath))
  expect_message(
    Skill_AddDataset(strPkgRoot = strPkgRoot),
    "up to date"
  )
  expect_identical(readBin(strPath, "raw", fs::file_size(strPath)), rawBefore)
})

test_that("Skill_AddDataset() returns a matching skill's path invisibly (#181)", {
  skip_if_not_installed("pkgload")
  strPkgRoot <- local_skill_pkg()
  local_existing_skill(strPkgRoot, read_skill_source("add-dataset"))
  expect_invisible(
    suppressMessages(Skill_AddDataset(strPkgRoot = strPkgRoot))
  )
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

# Install a skill from gsm.datasim into a package repo

Install a skill from gsm.datasim into a package repo

## Usage

``` r
InstallSkill(
  strSkillName,
  strTargetDir = ".agent/skills",
  lglOverwrite = FALSE,
  strPkgRoot = ".",
  envCall = rlang::caller_env()
)
```

## Arguments

- strSkillName:

  (`length-1 character`) The name of the skill. Converted to lowercase,
  with whitespace replaced by hyphens, to find the skill in
  gsm.datasim's `skills`.

- strTargetDir:

  (`length-1 character`) Path to the directory, relative to the package
  root, where the skill should be added. The skill is installed as
  `<strTargetDir>/<skill-name>/SKILL.md`.

- lglOverwrite:

  (`length-1 logical`) Whether to overwrite the skill file if it already
  exists and differs from the bundled skill. If `FALSE` (the default), a
  differing file throws an error, so local edits are never replaced
  silently. A file that already matches the bundled skill (ignoring line
  endings) is left as is.

- strPkgRoot:

  (`length-1 character`) The path to a directory in the package. Will be
  expanded to the package root using
  [`pkgload::pkg_path()`](https://pkgload.r-lib.org/reference/packages.html).

- envCall:

  (`environment`) The environment to use for error reporting.

## Value

The path to the installed skill file (invisibly).

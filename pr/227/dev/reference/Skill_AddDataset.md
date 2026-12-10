# Use an AI skill to add a dataset to the test data bundles

**\[experimental\]**

Install an AI skill into a package repository to guide adding a new
dataset to the gsm test data bundles. The skill walks through building
the object in gsm.datasim, publishing it in a test data bundle, serving
and documenting it in gsm.core, and using it in downstream packages.

## Usage

``` r
Skill_AddDataset(
  strTargetDir = ".agent/skills",
  lglOverwrite = TRUE,
  strPkgRoot = "."
)
```

## Arguments

- strTargetDir:

  (`length-1 character`) Path to the directory, relative to the package
  root, where the skill should be added. The skill is installed as
  `<strTargetDir>/<skill-name>/SKILL.md`.

- lglOverwrite:

  (`length-1 logical`) Whether to overwrite the skill file if it already
  exists.

- strPkgRoot:

  (`length-1 character`) The path to a directory in the package. Will be
  expanded to the package root using
  [`pkgload::pkg_path()`](https://pkgload.r-lib.org/reference/packages.html).

## Value

The path to the created skill file (invisibly).

## Examples

``` r
if (FALSE) { # interactive()

  Skill_AddDataset()
}
```

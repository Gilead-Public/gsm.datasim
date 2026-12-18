# Use an AI skill to add data to the test data bundles

**\[experimental\]**

Install an AI skill into a package repository to guide adding data to
the gsm test data bundles. The skill covers three changes:

- A new raw domain: a gsm.mapping workflow, then a gsm.datasim
  generator, domain registry entry, and bundle config entry.

- A new KRI: a gsm.kri (or gsm.qtl) workflow, which the next bundle
  runs.

- A new object: built in gsm.datasim, published in a test data bundle,
  served and documented in gsm.core, and used in downstream packages.

## Usage

``` r
Skill_AddDataset(
  strTargetDir = ".agent/skills",
  lglOverwrite = FALSE,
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
  exists and differs from the bundled skill. If `FALSE` (the default), a
  differing file throws an error, so local edits are never replaced
  silently. A file that already matches the bundled skill (ignoring line
  endings) is left as is.

- strPkgRoot:

  (`length-1 character`) The path to a directory in the package. Will be
  expanded to the package root using
  [`pkgload::pkg_path()`](https://pkgload.r-lib.org/reference/packages.html).

## Value

The path to the installed skill file (invisibly).

## Examples

``` r
if (FALSE) { # interactive()

  Skill_AddDataset()
}
```

# Derive premature death fields

Impersonates the Stride derivation from the Premature Death data spec
(gsm.roadmap#121) so simulated `Raw_SUBJ` carries the same four fields
production data will. Uses the snapshot's `Raw_Death`, `Raw_AE` and
`Raw_STUDCOMP` without RNG draws.

## Usage

``` r
apply_premature_death_derivations(
  df,
  Raw_Death = NULL,
  Raw_AE = NULL,
  Raw_STUDCOMP = NULL,
  endDate
)
```

## Arguments

- df:

  A `Raw_SUBJ` frame after
  [`apply_ipns_derivations()`](https://gilead-public.github.io/gsm.datasim/dev/reference/apply_ipns_derivations.md).

- Raw_Death:

  The snapshot's `Raw_Death` with `subjid` and `death_dt`.

- Raw_AE:

  The snapshot's `Raw_AE` with `subjid`, `aereldrv`, `aetoxgr`,
  `aesdth`, `aeout` and `mdrpt_nsv`.

- Raw_STUDCOMP:

  The snapshot's `Raw_STUDCOMP` with `subjid` and `compyn`.

- endDate:

  Snapshot date, acting as "today".

## Value

`df` with `drv_days_lapsed_enrl_death` (inclusive days from enrollment
to death), `drv_premature_death_status` (one of five statuses, in
precedence order: `"Premature Death (1-30 days)"`,
`"Premature Death (31-90 days)"`, `"Alive at 90 Days"`, `"Ongoing"`,
`"Non-Death Study Completion <= 90 Days"`),
`drv_treatment_related_death` (`"Y"` or `NA`) and
`drv_ae_medra_coded_terms` (unique preferred terms of the qualifying
AEs, comma-separated). Non-enrolled subjects get `NA`.

## Details

The spec counts days since enrollment with `drv_days_lapsed_since_enrl`,
which is only populated for undosed subjects. Days since enrollment are
counted here for every enrolled subject, so dosed survivors are
classified too. Treatment-related flags and MedDRA terms are only set
for subjects with a death record.

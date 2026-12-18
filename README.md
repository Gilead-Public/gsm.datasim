# gsm.datasim actions

This branch contains only the shared action(s) for {gsm.datasim}. Do not
develop other features on this branch.

## Test data caller

[`testdata.yaml`](testdata.yaml) is a workflow template. Copy it to
`.github/workflows/testdata.yaml` in any gsm repo. On a push to `dev` or
`main`, it runs [`trigger-build`](trigger-build/action.yml), which:

1. Skips unless the repo is a test data input: by default, it must be listed
   in `packages.json` on gsm.datasim's `data-index` branch. Set
   `enabled` to `'true'` or `'false'` to override.
2. Generates a token (`gsm.utils/generate-token@actions-v1`) and runs
   `gh workflow run testdata-build.yaml -R Gilead-Public/gsm.datasim --ref
   <branch> -f triggered_by=<repo>@<sha>`.
3. Finds the dispatched run by its `run-name` and links it in the job summary.
4. With `wait: true`, waits for the build and fails if it fails.

Builds, logs, and releases all live in gsm.datasim. See the
README on `data-index` for what a build publishes.

## PR test data templates

Two more templates, for `.github/workflows/` in every gsm repo (listed in
gsm.utils' standard workflows). Both do nothing in repos where
[`needs-testdata`](needs-testdata/action.yml) is `false`.

- [`testdata-pr.yaml`](testdata-pr.yaml): on PRs to `dev`/`main`, builds one
  bundle from the PR's head commit (via `build-pr-bundle.yaml`). Its run is
  titled `build-pr-bundle pr<number> <sha>`, and every other test workflow waits for it
  with [`wait-for-bundle`](wait-for-bundle/action.yml), so the data is built
  once per commit.
- [`testdata-pr-cleanup.yaml`](testdata-pr-cleanup.yaml): when a PR closes,
  deletes its bundles.

To dispatch, callers need the `CM_BOT_APP_ID` and `CM_BOT_PRIVATE_KEY` secrets
for an app with `actions: write` on gsm.datasim. Without them,
`trigger-build` skips the dispatch with a notice (only gsm.datasim itself can
dispatch with `GITHUB_TOKEN`), and gsm.datasim's scheduled
`testdata-schedule.yaml` builds the head of `dev`/`main` of every input package
that `index.json` doesn't have yet. Either way, `wait-for-index` waits for that
build; with `on-superseded: skip` it stops early (successfully, exporting
`GSM_TESTDATA_SUPERSEDED=true`) once a newer commit replaces the one it's
waiting for, since only branch heads are guaranteed a build.

## Actions

| Action | Purpose |
|---|---|
| [`trigger-build`](trigger-build/action.yml) | Used by `testdata.yaml` and qcthat's release reports. Dispatches `testdata-build.yaml` for `sha` (default `github.sha`), links the run, and optionally waits. Skips if `index.json` already records the commit or a build of it is running, and with a notice when it has no app credentials (the scheduled build covers it). `force: true` builds a commit that's no longer its branch head (e.g. a release). |
| [`build-bundle`](build-bundle/action.yml) | Installs gsm.datasim at a commit with its Suggests (the input packages, e.g. gsm.kri), plus optional `extra-packages`, e.g. `local::.`) with `gsm.utils::pkg()` (which resolves conflicting Gilead `Remotes`; `installer-ref` sets the gsm.utils ref, default `dev`) and runs `build_testdata_bundle()`. Publishes nothing; outputs `bundle-dir`, `fingerprint`, `inputs-hash`. Needs R already set up. |
| [`publish-bundle`](publish-bundle/action.yml) | Creates or reuses the `data-<fp12>` release for a built bundle and records it on `data-index`. Needs `contents: write`. |
| [`needs-testdata`](needs-testdata/action.yml) | Outputs `needed` = `true` if a package is listed in `packages.json` on `data-index` (published from `.bundle_packages` by gsm.datasim's `testdata-packages` workflow on `dev`). |
| [`find-run`](find-run/action.yml) | Polls for a workflow run by exact `run-name`, e.g. one just dispatched. |
| [`wait-run`](wait-run/action.yml) | Waits for a run and fails if it didn't succeed. |
| [`has-workflow`](has-workflow/action.yml) | Outputs `found` = `true` if a repo has a given `.github/workflows/` file at a commit. Used by the wait actions' install check. |
| [`wait-for-index`](wait-for-index/action.yml) | After a merge: polls `data-index` `index.json` until a build records `package` at `sha`. Outputs `tag` and `fingerprint`; with `download: true`, downloads the release zip and exports `GSM_TESTDATA_SNAPSHOT`. On `timeout`, fails with a link to the build runs. With `on-superseded: skip`, checks `branch`'s head every `superseded-interval` seconds and, once a newer commit replaces `sha`, succeeds early with output `superseded: true` and env `GSM_TESTDATA_SUPERSEDED=true`. Skips with a warning (output `waited: false`) if the repo doesn't have `testdata.yaml`, since then no build is dispatched. |
| [`build-pr-bundle.yaml`](.github/workflows/build-pr-bundle.yaml) | Reusable workflow for PRs: builds the bundle with the caller's package (`local::.`) and uploads the artifact `testdata-pr<number>-<sha>`, deleting the PR's older bundles once it succeeds. Called by the [`testdata-pr.yaml`](testdata-pr.yaml) template, not directly; the template's `datasim-ref` (default `dev`) sets the gsm.datasim ref. |
| [`wait-for-bundle`](wait-for-bundle/action.yml) | Finds the `build-pr-bundle` run for a SHA, waits for it, downloads its artifact, and exports `GSM_TESTDATA_SNAPSHOT`. Skips with a warning (output `waited: false`) if the repo doesn't have `testdata-pr.yaml` at that SHA, so shared workflows can add the wait before every repo installs the template. Needs `actions: read`. |
| [`delete-pr-bundles`](delete-pr-bundles/action.yml) | Deletes a PR's `testdata-pr<number>-*` artifacts, optionally keeping one. `build-pr-bundle` uses it to drop superseded bundles; the [`testdata-pr-cleanup.yaml`](testdata-pr-cleanup.yaml) template (copy it into every gsm repo) uses it when a PR closes. Needs `actions: write`. |

Actions and reusable workflows on this branch reference its actions with `uses: $/<action>`, so they resolve at the ref they were called at.

## Code of Conduct

Please note that the `{gsm.datasim}` project is released with a [Contributor
Code of Conduct](https://gilead-public.github.io/gsm.datasim/CODE_OF_CONDUCT.html).
By contributing to this project, you agree to abide by its terms.

# Changelog

All notable changes to `lean-action` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

### Added

- new `lake-check-sandbox` input (`"none"` | `"apparmor"` | `"sysctl"` | `"setuid"`, default `"none"`) choosing how to make bubblewrap's sandbox able to start on a runner that restricts unprivileged user namespaces, as GitHub-hosted runners do. `"apparmor"` is narrowest: it grants the capability through an AppArmor profile and leaves the restriction in force for everything else. `lean-action` never changes a runner's configuration unless asked, and only when the sandbox is found not to work

## v1.8.0 - 2026-12-19

### Added

- new `lake-check` input to check the project with `lake check`: build it and replay the result through one or more kernels inside a sandbox, erroring on any use of a non-standard axiom. `"true"` uses Lean's own kernel; `"paranoid"` additionally runs every external checker the toolchain bundles (`leanchecker-paranoid`, `con-leche` and `con-ron`, plus `lean4lean` and `nanoda` on Lean v4.35.0 to v4.37.x), none of which has to be built. Requires a Linux runner, Lean `v4.35.0-rc1` or newer (`"paranoid"` needs `v4.35.0-rc2`), and a runner permitting the user namespaces bubblewrap needs; see the README. Default: false
- new `lake-check-status` output parameter

### Changed

- `nanoda` uses the toolchain's bundled `leanexport` and `nanoda_bin` when it has them
  (Lean v4.35.0 to v4.37.x), instead of building lean4export and nanoda from source

### Deprecated

- `nanoda` and `nanoda-allow-sorry`, in favour of `lake-check: paranoid`. On Lean v4.38.0-rc1
  and later, which no longer bundle nanoda (leanprover/lean4#16903), `nanoda: true` is not
  supported: it warns, checks nothing and leaves `nanoda-status` empty

### Fixed

- `nanoda` on toolchains before v4.35.0 builds lean4export at the tag matching the toolchain
  and nanoda_lib's default branch. It used nanoda_lib's `debug` branch, which cannot read the
  NDJSON export format that lean4export writes, so the check failed before checking anything
- `nanoda` exports the root module of the package's first `lean_lib` rather than the package
  name, which is not a module name for packages such as those made by `lake init`

## v1.7.1 - 2026-11-06

### Fixed

- restore the GitHub cache before automatic configuration and `mk_all-check`, so those steps can reuse cached dependencies and build artifacts

## v1.7.0 - 2026-10-27

### Changed

- set `MATHLIB_CACHE_GET_URL` to `https://cache.mathlib.org/mathlib4` for
  `lake exe cache get`, so Mathlib cache clients that read this variable download from
  cache.mathlib.org. A value that the workflow sets takes precedence. An empty value
  unsets the variable, so the cache client uses its own default endpoint

### Fixed

- pass `--no-modify-path` to `elan-init` so installing elan no longer edits the
  runner's persistent environment (`HKCU\Environment\PATH` on Windows,
  `~/.profile` and friends elsewhere). `lean-action` already puts
  `$HOME/.elan/bin` on `$GITHUB_PATH`, so this is a no-op on GitHub-hosted
  runners; on self-hosted runners it stops every job from accumulating PATH
  entries that outlive it
## v1.6.2 - 2026-10-12

### Fixed

- save the GitHub cache after testing and linting so their build artifacts can be reused, preserving caching after test or lint failures and skipping saves on an exact cache hit

## v1.6.1 - 2026-10-02

### Changed

- pin the `actions/cache` steps, and all actions used by this repository's workflows, to full commit SHAs, so that `lean-action` works in organizations that require SHA-pinned actions

## v1.6.0 - 2026-08-22

### Added

- new `leanchecker-args` input to pass arguments to `lake env leanchecker`,
  e.g. `leanchecker-args: "-v"` for verbose output or explicit module prefixes
  such as `leanchecker-args: "MyPkg.Core"` to narrow the set of modules checked
- new `axiom-audit` input to audit the project's axioms with [axiom-audit](https://github.com/leanprover-community/axiom-audit): fail if any declaration depends on an axiom outside the allowlist (catches `sorry`, `native_decide`, and home-rolled axioms). Default: false
- new `axiom-audit-allow` input for the allowlist (default: `propext,Classical.choice,Quot.sound`)
- new `axiom-audit-root` input to set the audited root namespace (default: the lakefile's library name)
- new `axiom-audit-status` output parameter
- new `lint-args` input to specify arguments to pass to `lake lint`
- new `mk_all-args` input to pass arguments to `lake exe mk_all --check`, e.g. `mk_all-args: "--lib Carleson"` to restrict the check to a specific library
- new `release.yml` workflow which automates the release process (see `RELEASING.md`)

### Changed

- document the `LEAN_NUM_THREADS` workaround for `leanchecker` memory exhaustion on projects with a Mathlib dependency

### Fixed

- pass the `test-args` input through to `lake test`; the input was previously ignored
- include `lake-package-directory` when hashing `lean-toolchain` and `lake-manifest.json` for the GitHub cache key, so projects whose Lake package lives in a subdirectory get a version-specific key instead of an empty one (the empty key previously caused stale, cross-version cache restores)
- use a more portable shebang, useful for self-hosted runners

## v1.5.0 - 2026-04-21

### Added

- new `nanoda` input to check environment with [nanoda](https://github.com/ammkrn/nanoda_lib) external type checker
- new `nanoda-allow-sorry` input to permit sorryAx axiom when running nanoda (default: true)
- new `nanoda-status` output parameter
- new reusable workflow `nanoda-daily.yml` for scheduled daily verification with notifications

### Changed

- rename the `lean4checker` input to `leanchecker`, while keeping `lean4checker` as a deprecated alias
- use the bundled `leanchecker` binary on Lean `nightly-2026-01-09` / `v4.28.0-rc1` and newer, with fallback to the external `lean4checker` repository on older toolchains

### Fixed
- fixed bug where callling `.test.sh` instead of `lake test` on lean4checker on Lean `v4.27.x` would cause a failure

## v1.4.0 - 2026-01-15

### Added

- new `test-args` input to specify arguments to pass to `lake test`
- fixed bug where elan installation failed but lean-action continued (#143)

## v1.3.0 - 2025-07-24

### Added

- Add a step to check all files in the default target's directory are imported in the main file by running `lake exe mk_all --check`. -
- Add `mk_all-check` input to enable the mk_all step and `mk_all-status` to use the result.

## v1.2.0 - 2025-05-16

### Added

- add option to always reinstall `lean4-pr-releases` toolchains, ensuring CI runs with the latest version

## v1.1.2 - 2025-03-28

### Fixed

- include runner architecture in cache key to avoid reusing `.lake` across different runner architectures

## v1.1.1 - 2024-11-23

### Fixed

- fix bug with passing multiple arguments to `lake build` via `build-args` input
- fix false feature flag logic when using `auto-config: true`

## v1.1.0 - 2024-9-16

### Added

- Windows GitHub runner support

### Fixed

- replace `actions/cache` with `actions/cache/restore` to prevent redundant cache saving
previously caused by the combination of `actions/cache` and `actions/cache/save`

## v1.0.2 - 2024-8-26

### Changed

- use empty string as default value for status outputs instead of "NOT_RUN"
to avoid `set-output-parameters` final step breaking log group expansion

### Fixed

- correct typo of in configuration step: "lake check-test failed" -> "lake check-lint failed"
- fix log group expansion in failing steps due to `set-output-parameters` step
and removing the end log group command when a step fails

## v1.0.1 - 2024-8-20

### Changed

- use lake-manifest.json to detect mathlib dependency instead of lakefile.{lean, toml}
to make lean-action more robust to changes in the configuration file formatting.

### Fixed

- switch elan installation method from download platform tar to `elan-init.sh`
to support addition runners, e.g., macos.

## v1.0.0 - 2024-07-20

### Added

- new `auto-config` input
to specify if `lean-action` should use the Lake workspace
to automatically determine which CI features to run, i.e., `lake build`, `lake test`, `lake lint`.
- new `build` input to specify if `lean-action` should run `lake build`
- new `lint` input to specify if `lean-action` should run `lake lint`
- parameterize functional tests by Lean toolchain to allow for testing `lean-action` on any Lean version.

### Changed

- `test` input now defaults to `auto-config`.
Users can still specify `test: true` to force `lean-action` to run `lake test`.
- removed `lint-module` input.
Users should now use a `@[lint_driver]` to integrate with the `Batteries` testing framework.

### Fixed

- improved GitHub cache keys
to make caching more efficient and avoid edge cases when upgrading Lean version.

## v1-beta.1 - 2024-06-21

### Added

- new `use-github-cache` input to specify if `lean-action` should use `actions/cache` to cache the `.lake` folder
- `build-status` and `test-status` output parameters
- new `lake-package-directory` input to specify the directory to run Lake commands.
This input will enable users to use `lean-action` when Lake packages are contained in repository subdirectories.
- new `auto-config` input to configure `lean-action` to use the Lake workspace to decide which steps to run

### Changed

- upgrade elan version to `v3.1.1`
- run `lake check-test` before running `lake test`
- improved log readability with explicit log group naming and additional white space

### Fixed

- remove misleading .toml error message in mathlib detection
- remove `elan-init` file after elan installation

## v1-beta.0 - 2024-05-21

### Added

- logs are grouped by step for better readability
- new `build-args` input to specify arguments to pass to `lake build`
- install elan step logs `lean --version` and `lake --version`

### Changed

- `lean-action` no longer contains an `actions/checkout` step
- `mathlib-cache` renamed to `get-mathlib-cache`

### Fixed

- improved default value for `get-mathlib-cache`

## v1-alpha - 2024-05-12

### Added

- build packages with `lake build`
- run tests with `lake test`
- automatically detect `mathlib` dependency and run `lake exe cache get`
- detect [Reservoir eligibility](https://reservoir.lean-lang.org/inclusion-criteria)
- check for environment hacking with lean4checker

# Repository Guidelines

## Project Structure & Module Organization

- `Tweaks/Compatibility/` holds the Swift/Orion entry point and Objective-C bridge. Put each production compatibility fix in a separately named file in this area.
- `Tweaks/Compatibility/Synchronization/` contains an opt-in Swift runtime metadata adapter. It is not a full Synchronization API backport and must stay out of normal packages until runtime coverage is verified.
- `Tweaks/InstallFixes/AppStore/` contains the App Store request hook; `Tweaks/InstallFixes/Installer/` contains the minimum-OS installation hook.
- `Tweaks/Settings/` contains the Preferences bundle and localized resources. `layout/`, `control`, `OmniKit.plist`, `Package.swift`, and the root `Makefile` configure the package.
- `tools/research/` contains experiments, diagnostics, and their tests. `docs/research/` records evidence; experimental probes are not production compatibility fixes.

## Mandatory Repository Layout

The rules cover tracked files only. Untracked local build output stays ignored. The allowed root files are `.gitignore`, `AGENTS.md`, `README.md`, `Makefile`, `Package.swift`, `OmniKit.plist` and `control`. The allowed root directories are `.github`, `Tweaks`, `docs`, `layout`, `tests` and `tools`. Do not add other root entries, helper manifests or scratch directories.

- Production compatibility code lives under `Tweaks/Compatibility/<Module>/`. `OmniKit` and `OmniKitC` are the only entrypoint exceptions. Every other module holds one fix per descriptively named file.
- Module sources sit at the module root or in a named subfeature directory. Public headers belong in `include/` when another target needs them.
- Add a dedicated build file inside the module when it needs its own target or generated resource. Experimental modules stay behind the existing `OMNIKIT_EXPERIMENTAL_*` gates and out of normal packages. `OMNIKIT_DIRECT_TEST` is a gated test-only path and must not become a default.
- Give each experimental module a local `README.md` that states its limits and verification status.
- Production targets must not import or link `tools/research/` code by default. Research probes reach production only through a purposeful migration that removes the probe copy.
- Do not duplicate an implementation across modules. Extend the owning module and delete superseded copies in the same change.
- Shared test fixtures may hold duplicate data only when each copy has documented independent fixture identity in its area README.
- Preserve vendor license texts when a module carries third-party code and keep the staged license copies current.
- Regression tests go in `tests/<area>/`. Local probe tests stay in `tools/research/<experiment>/`. New evidence goes in `docs/research/<topic>/`. Existing linked fixtures keep their current paths and stay readable from the documents that reference them.

## Retiring Code

Retire a module after checking its references and license obligations, then run the relevant suites and a package build. An obsolete experiment may have no replacement, so removal does not require one. Keep version history and license texts. Remove only the related build entries that testing shows are unused, such as root `Makefile` hooks, stage copies and license copies. Record the rationale and the checks you ran in the commit message or pull request description.

## Build, Test, and Development Commands

Install Theos, the configured iOS SDK, and Orion before building. Run commands from the repository root:

```sh
THEOS=/path/to/theos make package  # Build a rootless package in packages/
THEOS=/path/to/theos make clean    # Remove Theos build output
THEOS=/path/to/theos make spm      # Generate the SwiftPM configuration
THEOS=/path/to/theos OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1 make package  # Include experimental API libraries
```

For Python tests, use an environment with the research tools' dependencies, including Frida:

```sh
python -m unittest discover -s tools/research/compatibility-inventory -p 'test_*.py'
python -m unittest discover -s tools/research/observation-probe -p 'test_*.py'
```

Building does not install or launch the package. Device scripts named `test-*-device.sh` require an appropriately configured device; inspect them before running them.

## Coding Style & Naming Conventions

Follow the surrounding Swift, Objective-C, Logos, and Python style: four-space indentation and descriptive names. Name production fix files for their specific behavior, such as `StoreVersion.xm` or `MinimumOS.xm`. Keep hooks scoped to the intended processes and conditions. No repository-wide formatter or linter is configured.

## Testing Guidelines

Python tests use `unittest` and the `test_*.py` naming pattern. Add focused regression coverage for behavior changes and run the relevant tests plus a package build. For device changes, record the package version, test scenario, and observed result; distinguish installation from successful app launch. No coverage threshold is configured.

## Pre-Commit Checks

Run these checks on the staged tree before every commit and report any check you could not run.

```sh
git diff --cached --check
python3 tests/repository/check_layout.py
python3 -m unittest discover -s tests/repository
```

Then run the suites for each touched area and a package build. The path checker inspects tracked and staged paths against the allowed layout. Review module boundaries and duplicated implementations manually, since no checker covers them.

## Commit & Pull Request Guidelines

The existing history uses a concise, imperative commit subject, for example `Initial OmniKit compatibility and App Store fixes`. Describe the problem, implementation, and validation in pull requests; link relevant issues and include screenshots for visible Settings changes. Do not commit generated packages, local Vesper state, credentials, or device logs containing account data.

## Pi workers

- When authorized, assign independent reviews with `pi_delegate`. Give each new session a distinct name, repository cwd, goal, scoped prompt and explicit read-only or file ownership instructions. Start with up to four independent workers. Keep orchestration and integration with the lead.
- Keep one named session per worker and one active run per session. Poll each runId with `pi_status` until terminal. A timeout only ends the poll. Use `pi_kill` for unwanted running jobs.
- For follow-ups, check `pi_session_snapshot` for the expected cwd and idle status. Reuse the exact `session` in `pi_delegate`, send the next prompt and repeat constraints on every call. The server supplies Pi's saved session ID. Track the new runId separately.
- Verify continuity by asking for a prior task detail without repeating it. A message counter alone cannot prove recall. If the registry or history is lost, explicitly restore the verified task summary and report the break. Avoid forking when continuing the same chat.
- Keep secrets, authentication, device access and publishing with the lead. Share only sanitized excerpts. Avoid overlapping edits and isolate concurrent builds.
- Ask for concise findings with source locations and reproducible checks. Verify each claim against the checkout and actual test output before merging. Treat provider and model labels as metadata only.
- Bind every worker to a named scope and owner. List the owned paths in the prompt and forbid edits outside them. No two workers edit the same file, and the lead performs all integration and final validation.

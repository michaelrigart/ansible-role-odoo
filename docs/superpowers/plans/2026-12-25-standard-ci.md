# Standard CI for the Odoo role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the Odoo role runs the same CI as the other roles, loses no check, and is ready to publish as
`michaelrigart.odoo` from a version tag.

**Architecture:** `ci.yml` calls only `tests/lint.sh` and `tests/run.sh <image>`. `run.sh` is today's
`tests/install.sh`: it runs Ansible on the host against a container with systemd. Nothing runs as a script
inside the container, so this role has no `tests/cases.sh`.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md)
in `michaelrigart/ansible-role-aliases`, step 4

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

## Constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` are byte for byte the files on
  `feat/standard-ci` of aliases, or on its `main` once merged. No difference is allowed for this role.
- `tests/requirements.txt` pins `ansible==14.7.0`, `ansible-core==2.21.7`, `ansible-lint==26.11.1` and
  `cryptography==50.0.2`. The full `ansible` package is needed: the tests use `community.docker` and the
  role uses `community.postgresql`.
- `tasks`, `handlers`, `templates`, `defaults` and the test cases do not change. A fault in the role itself
  is parked, not fixed.
- Every YAML file directly in `tests/` is a playbook. `test.yml` and `refuse.yml` both are; nothing moves.
- The tests that need a container run in CI on the pull request, not locally.
- The merge waits until aliases `v1.0.0` is published. Nothing in this plan pushes a tag.

## Task 1: The lint contract

**Depends on:** nothing

**Files:** create `tests/lint.sh`, `tests/requirements.txt`; modify `.ansible-lint`

- [x] **Step 1:** Copy `tests/lint.sh` (executable) and `.ansible-lint`; write `tests/requirements.txt`.
- [x] **Step 2:** With exactly those requirements installed, `tests/lint.sh` exits 0. The copied
  `.ansible-lint` sets the `production` profile.
- [x] **Step 3:** With `host:` for `hosts:` in `tests/refuse.yml`, and a stand-in `ansible-lint` that exits
  0, it exits non-zero: the second playbook is checked too, which today's CI does not do. Restore it.
- [x] **Step 4:** Commit: `Lint every test playbook with the shared settings`

## Task 2: One entry point for the tests

**Depends on:** Task 1 (`tests/requirements.txt`)

**Files:** rename `tests/install.sh` to `tests/run.sh` with `git mv`

- [x] **Step 1:** Rename it and correct its usage text. Nothing else in it changes.
- [x] **Step 2:** `bash -n tests/run.sh` passes, and without an argument it exits non-zero.
- [x] **Step 3:** Commit: `Name the test entry point like the other roles`

## Task 3: The workflow and the README

**Depends on:** Tasks 1 and 2 (the workflow calls both scripts)

**Files:** modify `.github/workflows/ci.yml`, `README.md`

- [x] **Step 1:** Copy `ci.yml`. The object ids of the three copied files equal those in aliases.
- [x] **Step 2:** Use `michaelrigart.odoo` in the README's example. `meta/main.yml` already has
  `namespace: michaelrigart`. `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`.
- [x] **Step 3:** Galaxy's importer 0.4.45, in scratch, loads the role: name `odoo`, namespace
  `michaelrigart`, no error.
- [x] **Step 4:** `tests/lint.sh` passes.
- [x] **Step 5:** Commit: `Run the standard CI and publish from a version tag`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3 and an approving pre-merge review

- [ ] **Step 1:** Compare the three copied files with aliases again, right before the pre-merge review.
- [ ] **Step 2:** Push the branch and open the pull request, on hold, with the table below and a link to
  the spec. `lint`, both `role` jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 3:** Push one commit that expects mode `0600` instead of `0640` for the configuration in
  `tests/test.yml`. Both `role` jobs fail at `Check the installation`, and `ci` is red, not skipped. Then
  put the branch back on the reviewed head with `--force-with-lease`, and wait for green.
- [ ] **Step 4:** Lift the hold once the `publish` job of `v1.0.0` in aliases is green and the copied files
  still equal those on its `main`.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, for `tests/refuse.yml` too |
| `ansible-lint`, profile `production` | the same, plus `strict` (a warning fails too) and `offline` |
| No deprecation warning in either | the same |
| `tests/install.sh` on `ubuntu:24.04` and `debian:13` | `tests/run.sh`, on the same two, with every check below |
| Odoo answers on port 8069 and reaches its database | `tests/test.yml`, unchanged |
| The service is active and enabled | `tests/test.yml`, unchanged |
| The process runs as `odoo`, with `odoo_config` on its command line | `tests/test.yml`, unchanged |
| Odoo is version 20.0; wkhtmltopdf is the build with patched Qt | `tests/test.yml`, unchanged |
| The configuration belongs to `odoo` with mode `0640` | `tests/test.yml`, unchanged |
| A second run with the defaults changes nothing | `tests/run.sh`, unchanged |
| `--tags configuration` with `odoo_config=/etc/odoo.conf`: the service uses that file, and it holds `admin_passwd` | `tests/run.sh` and `tests/test.yml`, unchanged |
| `--tags package` with two other `odoo_directories`: a second run changes nothing, and both belong to `odoo:odoo` with mode `750` | `tests/run.sh`, unchanged |
| The role stops, and leaves root's directory alone, at a configuration in a linked directory, at a linked configuration file, and at two directories behind a link | `tests/refuse.yml`, called three times by `tests/run.sh`, unchanged |
| No run prints a deprecation warning | `tests/run.sh`, unchanged |
| `ansible` 14.2.0 | `ansible` 14.7.0 with `ansible-core` 2.21.7 |
| On pull requests | also on pushes to `main` and on version tags |

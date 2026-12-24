# Modernize the Odoo role: implementation plan

**Status:** Tasks 1 to 4 completed on 2026-12-24; do not run them again. The open steps under Finish
belong to the pull request of the branch `feat/modernize`, which shows their outcome.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan
> task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** the role installs and runs Odoo 20.0 from source on Ubuntu 24.04 and Debian 13 with
ansible 14.2, proven by an install test that CI runs too.

**Architecture:** the role keeps its four task files, tags and variable names. A test script starts
a systemd container per system and applies the role twice with its defaults. The test comes first
and fails on the current role.

**Tech stack:** ansible 14.2.0 (ansible-core 2.21), ansible-lint 26.11.1, Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-odoo-role-design.md`

**Execution:** the line's own session does all tasks. They are small and each builds on the last.

## Global constraints

- No new role variable, and no new key inside `odoo_user` or `odoo_server_config`.
- Tags stay `users`, `package`, `configuration`, `service`. The service stays `odoo-server`, and the
  handler still answers to `odoo_restart`.
- Dependencies are only those the mandate names, at those versions. Actions are pinned by commit.
- Internal variables and registered results start with `odoo_`.
- `# noqa` only on a single line, only for the two cases the mandate names or a new one that the
  pull request then names.

## Review focus

Inputs that the install test does not cover. Task 4 checks each one by hand.
1. `odoo_service_state: stopped` with a changed configuration: Odoo stays stopped.
2. `odoo_config` in a directory anyone can enter: the service reads it, other users cannot.
3. A tampered or empty dependency list: the validation task stops the role before apt runs. Three
   commits: the entry `Conflicts: git`, the entry `${misc:Depends} invalid` beside valid ones, and
   only placeholders.
4. Odoo's main process is killed: `systemctl is-active odoo-server` reports `failed` or `inactive`
   before anything else runs, and the next run brings the service and `/web/health` back.
5. `odoo_version: '19.0'`, set by replacing the whole `odoo_user`: Odoo 19 is installed and runs.

---

### Task 1: Install test

**Depends on:** none

**Files:** create `tests/Dockerfile`, `tests/install.sh` (executable); modify `tests/test.yml`

**Produces:** `tests/install.sh <image>`, exit 0 only when every check passes.

- [x] **Step 1: `tests/Dockerfile`.** Build argument `IMAGE`. Installs `systemd`, `systemd-sysv`,
  `dbus`, `python3` and `sudo`, removes the apt lists, and adds the user `ansible` with
  `NOPASSWD: ALL`. Removes `/usr/sbin/policy-rc.d`, with which these images stop packages from
  starting their services: a real host has none. Command: `/sbin/init`.
- [x] **Step 2: `tests/test.yml`.** One named play on `all` with `become: true`.
  - `pre_tasks`: install `git` and `postgresql`; make sure `postgresql` is started; clone
    `{{ odoo_user.odoo_repo }}` at `{{ odoo_user.odoo_version }}` to `/opt/odoo.git` with
    `--bare --depth 1`, only if it is not there; write `/etc/gitconfig` with
    `[safe] directory = /opt/odoo.git`; write the wrapper `/usr/local/bin/git`, which adds
    `-c url.file:///opt/odoo.git.insteadOf=<odoo_repo>` to every call but those with `--get-url`.
  - `roles`: `"{{ playbook_dir }}/.."`, so that it always tests its own checkout.
  - `post_tasks`, none of which reports a change:
    - `http://127.0.0.1:8069/web/health` returns 200, retried for up to a minute;
    - `systemctl show odoo-server` gives `ActiveState=active` and `UnitFileState=enabled`, and
      `/proc/<MainPID>` belongs to `odoo`;
    - `/srv/odoo/20.0/odoo-bin --version` contains `20.0`, both written out here and not taken from
      the role's variables;
    - `wkhtmltopdf --version` contains `with patched qt`;
    - `{{ odoo_config }}` belongs to `odoo` and has mode `0640`.
- [x] **Step 3: `tests/install.sh`.** Bash with `set -euo pipefail`. Builds the image, starts it
  detached with `--privileged`, removes the container on exit, and waits for systemd. Runs
  `ansible-playbook -i <container>, -c community.docker.docker -u ansible tests/test.yml` twice.
  Fails when a run fails, when either output contains `deprecation warning` or `DeprecationWarning`
  in any case, or when the second recap is not `changed=0`. The container name contains the image
  name, so both systems can run at the same time.
- [x] **Step 4: see it fail.** `tests/install.sh debian:13` fails with
  `The 'ansible.builtin.include' action plugin has been removed`, and leaves no container behind.
- [x] **Step 5: commit** `Add an install test for Ubuntu 24.04 and Debian 13`.

### Task 2: The role

**Depends on:** Task 1

**Files:** modify `defaults/main.yml`, `handlers/main.yml`, `meta/main.yml`, `tasks/*.yml`,
`templates/odoo-server.conf.j2`; create `templates/odoo-server.service.j2`, `.ansible-lint`; delete
`templates/odoo-server.j2`

**Consumes:** `tests/install.sh <image>`

- [x] **Step 1: defaults and meta** as the spec's Design section gives them. The wkhtmltopdf URL is
  `https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.<build>_<arch>.deb`
  with `jammy` for Ubuntu, `bookworm` for Debian, `amd64` for `x86_64` and `arm64` for `aarch64`.
- [x] **Step 2: `tasks/user.yml`.** Packages `acl` and `python3-psycopg2`, then group, user, and
  `community.postgresql.postgresql_user` as today.
- [x] **Step 3: `tasks/installation.yml`.** Checkout, dependencies, wkhtmltopdf
  (`ansible.builtin.apt` with `deb:` set to the URL), directories. For the dependencies:
  - read `debian/control` as the `odoo` user, not as root;
  - drop comment lines, take every `Depends` and `Recommends` field of the file, split on commas,
    and drop empty entries, those that are exactly one `${…}` placeholder, and `postgresql`.
    `Build-Depends` and `Pre-Depends` do not count;
  - assert that the list is not empty and that every entry matches
    `^NAME( \(OP VERSION\))?( \| NAME( \(OP VERSION\))?)*$`, where `NAME` is
    `[a-z0-9][a-z0-9+.-]*[a-z0-9+]`, so that apt's `package-` form for a removal does not match;
  - run `apt-get satisfy --yes --no-install-recommends --no-remove <list>` as an argument vector,
    with `DEBIAN_FRONTEND=noninteractive` and `LC_ALL=C`. It is changed unless a line starts with
    `0 upgraded, 0 newly installed`.
- [x] **Step 4: `tasks/configuration.yml`, templates, handler, `tasks/main.yml`** as the spec's
  Design section gives them. The unit has `Type=simple`, `KillMode=mixed`,
  `After=network.target postgresql.service` and `WantedBy=multi-user.target`.
- [x] **Step 5: `.ansible-lint`** with `profile: production`.
- [x] **Step 6: check.** `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and
  `ansible-lint` exit 0 without a deprecation warning. `tests/install.sh ubuntu:24.04` and
  `tests/install.sh debian:13` exit 0.
- [x] **Step 7: commit** `Install Odoo 20.0 on Ubuntu 24.04 and Debian 13`.

### Task 3: CI

**Depends on:** Task 1, Task 2

**Files:** create `.github/workflows/ci.yml`

- [x] **Step 1: workflow.** On `pull_request`, `permissions: contents: read`, runner `ubuntu-24.04`,
  Python 3.13, checkout without persisted credentials.
  - Job `lint`: installs `ansible==14.2.0 ansible-lint==26.11.1 'cryptography<51'`, runs the syntax
    check and `ansible-lint`, and fails on a deprecation warning in either output, as Task 1 does.
  - Job `install`: matrix `ubuntu:24.04`, `debian:13`, without `fail-fast`; installs
    `ansible==14.2.0 'cryptography<51'` and runs `tests/install.sh ${{ matrix.image }}`.
- [x] **Step 2: check.** `ansible-lint` still passes. Each `run` command works locally as written.
  The proof on GitHub's runners is the pull request's own run.
- [x] **Step 3: commit** `Run the lint and install checks on every pull request`.

### Task 4: README and the checks by hand

**Depends on:** Task 2

**Files:** modify `README.md`

- [x] **Step 1: README.** Supported systems, requirements, variables, a `Changes` section with every
  row of the spec's table, the note on `admin_passwd`, and the note that the default wkhtmltopdf is
  unmaintained.
- [x] **Step 2: Review focus 1 to 5 by hand,** in a container built from `tests/Dockerfile`, with
  playbooks outside the repository. Number 3 uses committed revisions of a test repository, as the
  spec says. A defect found here is fixed in the role, and `tests/install.sh` runs again.
- [x] **Step 3: commit** `Describe the supported systems and changed defaults`.

### Finish

- [ ] Run both install tests, the syntax check and `ansible-lint` on the final commit.
- [x] Set the spec's status to `Implemented`, naming the pull request of `feat/modernize`, and mark
  this plan completed.
- [ ] Final review of the whole branch, then the pre-merge review. Push, open the pull request, and
  wait for CI.

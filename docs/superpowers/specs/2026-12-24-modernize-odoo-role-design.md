# Bring the Odoo role up to date

**Status:** Implemented, in the pull request of the branch `feat/modernize`
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations"
**Size:** about 400 lines of non-test code, added plus deleted. It rests on the files listed under
Design: the init script (70 lines) goes, the four task files and the defaults are rewritten, and a
unit file, a lint configuration and a workflow are added. One increment.

## Summary

- The role installs a working Odoo from source on Ubuntu 24.04 and Debian 13 with ansible 14.2.
- Done when a clean copy of each system serves Odoo after one run and a second run changes nothing,
  the syntax check and `ansible-lint` pass without deprecation warnings, and CI runs all of this on
  every pull request.
- Your choices: Odoo 20.0 is the default, there is no upgrade path for old hosts, and CI also
  installs the role on both systems.
- A systemd unit replaces the init script. Variable names stay; some default values change.
- PDF reports depend on wkhtmltopdf's last release (2023), which gets no more security fixes.

## Mandate

- **Goal.** The role installs and runs Odoo from source on Ubuntu 24.04 and Debian 13, using
  ansible 14.2 / ansible-core 2.21, with its public variables kept.
- **Done when.**
  1. `tests/install.sh ubuntu:24.04` and `tests/install.sh debian:13` pass: the role runs with its
     default variables on a clean system, `/web/health` returns 200, and a second run reports
     `changed=0`.
  2. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and `ansible-lint` exit 0,
     and neither they nor the install runs print a deprecation warning.
  3. `.github/workflows/ci.yml` runs 1 and 2 on every pull request, and is green on this one.
  4. The README names every changed default and behaviour listed under Changes a user sees.
- **May touch.** This repository, on the branch `feat/modernize`. Not the other role repositories,
  not `master`, no forge settings.
- **Increments.** One.
- **Dependencies.** Each was looked up at its registry on 2026-12-24 and is the intended one.
  - `community.postgresql`, <https://galaxy.ansible.com/ui/repo/published/community/postgresql/>,
    4.2.0 as bundled in ansible 14.2.0. The role uses it at run time.
  - CI only: `ansible` 14.2.0 (<https://pypi.org/project/ansible/14.2.0/>) and `ansible-lint`
    26.11.1 (<https://pypi.org/project/ansible-lint/26.11.1/>).
  - CI only: `actions/checkout` v7.0.1 (`3d3c42e5aac5ba805825da76410c181273ba90b1`) and
    `actions/setup-python` v7.1.0 (`6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`), pinned by commit.
  - Tests only: the official Docker images `ubuntu:24.04` and `debian:13`.
  - On the managed host: wkhtmltox 0.12.6.1-3
    (<https://github.com/wkhtmltopdf/packaging/releases/tag/0.12.6.1-3>), and the distribution
    packages `acl`, `python3-psycopg2` and those Odoo lists in `debian/control`.
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. An `ansible-lint` rule conflicts with behaviour the role needs: keep the behaviour, silence
     that rule on that line only, and name it in the pull request. Two are expected: calling
     `apt-get satisfy`, and the test playbook's relative path to the role.
  2. Something else in the role turns out broken on one of the two systems: fix it when a default
     install needs it, and name it in the README. Otherwise report it.
  3. systemd does not run in a Docker container on GitHub's runners: find another way to run a full
     systemd for both systems there. The checks in done-when 1 do not shrink. If no way works, the
     pull request says that done-when 3 is not met.
  4. GitHub Actions turns out to be disabled for the repository: park switching it on for you.

## Current state

- The role does not parse on ansible-core 2.21, which removed `include`, and `iteritems()` in the
  configuration template fails on Python 3.
- The default Odoo, 8.0, needs Python 2, which neither system has. The default wkhtmltopdf URL
  points to `download.gna.org`, which no longer exists.
- The dependency step looks for `python-*` packages. Current Odoo lists `python3-*` packages, some
  as alternatives (`python3-pypdf2 | python3-pypdf`) and one that exists only as a virtual package
  (`python3-renderpm`).
- The PostgreSQL user is created before anything installs psycopg2, which that module needs.
- The log file task passes `;` and `chown` to `touch` as file names, so it never did its job. Odoo
  creates the file itself, in a directory it owns.
- `tests/test.yml` refers to `../../ansible-role-odoo`, so in any other checkout directory it tests
  a different copy of the role.

Tried in containers on both systems on 2026-12-24: Odoo 19.0 and 20.0 start from source with only
distribution packages, answer 200 on `/web/health`, and render a barcode and a PDF with a header.

## Approaches

**Odoo's Python packages**
1. *Distribution packages, read from `debian/control` in the checkout (chosen).* As today: it
   follows whatever `odoo_version` is set, and the system's updates cover the packages.
2. *A virtual environment from `requirements.txt`.* Gives the exact versions Odoo pins, but needs
   compilers on the host, and nobody updates it after the install.
3. *A fixed package list in the role.* Simple, but wrong as soon as someone sets another version.

**Resolving that list**
1. *`apt-get satisfy` (chosen).* It understands alternatives and virtual packages.
2. *The `apt` module with a list.* It has no notion of alternatives, so the role would have to
   choose between them itself for each system.

**wkhtmltopdf**
1. *The project's last release, built for jammy on Ubuntu and bookworm on Debian (chosen).* It is
   the build with the patched Qt that Odoo needs for page headers and footers. It is unmaintained.
2. *The distribution's package.* Debian 13 has none; Ubuntu's lacks the patched Qt.

**Service**
1. *A systemd unit (chosen),* modelled on the one Odoo ships in `debian/odoo.service`.
2. *Keep the init script.* systemd wraps it, but does not notice when Odoo dies.

## Design

**`defaults/main.yml`**
- `odoo_user.odoo_version` is `'20.0'`. `odoo_daemon` and `addons_path` are built from
  `odoo_user.home` and `odoo_user.odoo_version`, so the version is set in one place.
- `odoo_wkhtmltopdf_package` selects the build by distribution and architecture (amd64, arm64) from
  the gathered facts. A plain URL still works as an override.
- No new variable, and no new key inside `odoo_user` or `odoo_server_config`: whoever overrides
  such a dictionary replaces it whole, and a new required key would break them.

**`tasks/`** keeps its four files and its tags (`users`, `package`, `configuration`, `service`),
loaded with `import_tasks`, so the tags still reach the tasks inside.
- `user.yml`: first installs `acl` and `python3-psycopg2`. Ansible needs `acl` to become an
  unprivileged user (`odoo`, `postgres`) when it connects as one. Then the group, the user and the
  PostgreSQL user, as today.
- `installation.yml`:
  - Checks out the source as today.
  - Reads `debian/control` and passes to `apt-get satisfy` every entry of `Depends` and
    `Recommends`, without the `${…}` placeholders and without the PostgreSQL server, which the
    README leaves to the user. It adds `--no-install-recommends`. The task reports a change only
    when apt installed or upgraded something.
  - Treats that list as untrusted, because the `odoo` user owns the checkout and apt runs as root:
    the role stops when the list is empty or an entry is anything but package names, alternatives
    and version limits, and `--no-remove` makes apt refuse to remove a package.
  - Installs wkhtmltopdf straight from its URL, not through a fixed file name in `/tmp` that
    another local user could prepare.
  - Creates the directories as `odoo` where it can, and as root through `systemd-tmpfiles` where it
    cannot (decision 2). The broken log file task goes: repaired, it would let root change the owner
    of whatever the `odoo` user links to from its own log directory.
- `configuration.yml`: writes the configuration to `odoo_config` and the unit to
  `/etc/systemd/system/odoo-server.service`. The configuration went to a fixed path before, while
  the service read `odoo_config`; for the default both are the same. Its mode becomes 0640: it holds
  `admin_passwd`, and another path may lack the protection of `/etc/odoo`, which only `odoo` enters.
  For the same reason `--diff` does not show it. Root creates a missing file through
  `systemd-tmpfiles`, and `odoo` writes the content (decision 2).
- `main.yml`: starts and enables the service, after a systemd reload.

**`templates/odoo-server.service.j2`** runs `odoo_daemon` as `odoo_user.username` with the options
the init script passed (`--config`, `--logfile`), and starts after the network and a local
PostgreSQL. **`templates/odoo-server.conf.j2`** uses `items()`. **`templates/odoo-server.j2`** is
deleted.

**`handlers/main.yml`**: the handler still answers to `odoo_restart`. It does nothing when
`odoo_service_state` is `stopped`; today it starts a service the user asked to keep stopped.

**`meta/main.yml`**: `galaxy_tags` replaces `categories`, the platforms are Ubuntu noble and Debian
trixie, and the minimum Ansible version is 2.21, the one that is tested.

**`.ansible-lint`** sets the `production` profile, the strictest.

**`.github/workflows/ci.yml`** runs on `pull_request` with read-only permissions. One job runs the
syntax check and `ansible-lint`. A second runs `tests/install.sh` for each of the two images.

**`README.md`**: requirements (PostgreSQL 16 or later on the host, Git, gathered facts,
`community.postgresql`), supported systems, the changes below, and a line telling users to replace
the default `admin_passwd`.

## Changes a user sees

| What | Before | After | Why |
|---|---|---|---|
| Supported systems | Ubuntu, any | Ubuntu 24.04, Debian 13 | the ones tested |
| Default Odoo version | 8.0 | 20.0 | 8.0 needs Python 2 |
| `odoo_daemon` default | `…/8.0/openerp-server` | `…/20.0/odoo-bin` | renamed by Odoo |
| `addons_path` default | `…/8.0/addons` | `…/20.0/addons` | follows the version |
| `odoo_wkhtmltopdf_package` default | gna.org, trusty, amd64 | GitHub, per system, amd64 and arm64 | old host is gone |
| Service | init script | systemd unit, same name `odoo-server` | see Approaches |
| Installed packages | Python packages Odoo lists | also its fonts and PostgreSQL client, plus `acl` and psycopg2 | needed on a clean system |
| `odoo_config` set to another path | file still written to the default path | file written there | the service reads it there |
| Mode of the configuration file | 0644 | 0640 | it holds the master password |
| Configuration file with `--diff` | shown | not shown | it holds the master password |
| Creating `odoo_directories` | as root | as `odoo` where it can, otherwise as root in an existing directory | decision 2 |
| Creating `odoo_config` | as root | as root in an existing directory; `odoo` writes the content | decision 2 |
| Links in those paths | followed as root | root creates nothing at a link, or on a path that leads from an ordinary user's directory into another user's; the role stops there | decision 2 |
| `odoo_service_state: stopped` | a configuration change starts Odoo | Odoo stays stopped | defect |

## Tests

`tests/install.sh <image>` builds a systemd container from `tests/Dockerfile`, with an ordinary user
that has `sudo`, and runs `tests/test.yml` in it through Ansible's Docker connection. It fails when
a run fails, when the second run reports a change, or when either prints a deprecation warning. CI
and a developer run the same script.

`tests/test.yml` installs the role's stated requirements (PostgreSQL, Git), applies the role found
in its own checkout with default variables, and then checks:
1. `/web/health` returns 200 once Odoo listens.
2. `odoo-server` is active and enabled, and runs as `odoo`.
3. `wkhtmltopdf --version` reports the patched Qt, and the configuration file belongs to `odoo`
   with mode 0640.

The script then applies the `configuration` tag alone with `odoo_config: /etc/odoo.conf` and repeats
these checks. It applies the `package` tag twice with one directory below the home of `odoo` and one
that only root can create: both belong to `odoo` with mode 0750, and the second run changes nothing.
Last, `tests/refuse.yml` applies the role to paths that `odoo` redirected to a
directory of root: the role must stop at `systemd-tmpfiles` and leave that directory as it was.

A small `git` wrapper in the container redirects Odoo's URL to a copy that holds only the newest
commit of 20.0, so the test does not download Odoo's full history. The role runs with its default
variables. The wrapper leaves out the call with which Ansible reads the remote's URL; otherwise
Ansible sees another URL than the default one and reports a change on every run.

By hand, once, before the pull request:
- `odoo_service_state: stopped` with a changed configuration leaves the service stopped.
- With `odoo_config: /etc/odoo.conf` the service reads that file, and another user cannot.
- A killed Odoo process shows as failed or inactive, and the next run starts it.
- With `odoo_repo` set to a test repository whose committed `debian/control` has the entry
  `Conflicts: git` inside `Depends`, the role stops at the validation task, before apt runs. The
  same for a commit whose `Depends` and `Recommends` hold only placeholders.

## Not in this change

- An upgrade path for hosts that ran an earlier version of this role.
- A shallow checkout. The role keeps cloning Odoo's full history, which is large. Making that
  configurable would need a new variable.
- Automatic restart after a crash, log rotation, a reverse proxy, more than one Odoo per host.

## Risks

- **A new commit on Odoo's 20.0 branch breaks CI** without a change here. The failure names the
  step; the default follows a branch today as well.
- **A compromised `odoo` account edits `debian/control`.** The next run can then still install extra
  packages from the system's own repositories, as today. It can no longer remove any. Closing this
  fully needs a checkout that `odoo` cannot write, which would change behaviour.
- **wkhtmltopdf has a vulnerability that nobody fixes.** `odoo_wkhtmltopdf_package` lets a user
  switch to another build; the README says the default is unmaintained.

## Decisions made without you

1. **CI installs `cryptography` below version 51.** Ansible already depends on this library. From
   version 51.0 it makes every Ansible command print a `CryptographyDeprecationWarning` about DSA
   keys, which comes from ansible-core's own code and not from this role. Options: hide the warning,
   not count it, or use an older version. Taken: the last, because done-when 2 asks for no
   deprecation warning at all and this hides nothing. It affects only the CI jobs, not the role's
   users. To reverse it, remove `'cryptography<51'` from the two `pip install` lines in
   `.github/workflows/ci.yml` once an ansible-core release no longer prints the warning.
2. **Root creates paths through `systemd-tmpfiles`, and `odoo` does the rest.** The role hands
   `/etc/odoo` to `odoo`, and `odoo_config` and `odoo_directories` can name any path. Written as
   root, a link placed by a compromised `odoo` account made root write to, or give away, whatever
   the link pointed to; this was reproduced for both. Options: let root judge each path first, no
   longer support paths outside `/etc/odoo`, or give root's part to a tool that refuses redirected
   paths. The first was built twice, and each review found another way around it. Taken: the last.
   `systemd-tmpfiles` is part of systemd on both systems. The cost: what root creates needs an
   existing parent directory, cannot be a link, and cannot lie on a path that leads from an ordinary
   user's directory into another user's. To reverse it, restore the single `file` and `template`
   tasks in `tasks/installation.yml` and `tasks/configuration.yml`, which brings the hole back.

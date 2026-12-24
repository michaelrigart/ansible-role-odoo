Ansible Odoo Role
=================

An ansible role for installing and configuring Odoo.
The installation happens from a git repository (source), so not from a package.
You can define your own repository and / or version for this.
Only one Odoo instance per host can be installed with this role.

Supported systems: Ubuntu 24.04 and Debian 13, with Ansible 14 (ansible-core 2.21).

There are also some dependencies:
  * PostgreSQL on the same host, version 16 or later for Odoo 20.0
  * Git on the host
  * A `debian/control` file in the Odoo source that lists the packages Odoo needs, also when you use your own repository. The role stops without it.
  * The `community.postgresql` collection, which the `ansible` package includes
  * Gathered facts, which the default wkhtmltopdf package is chosen by

You might also want to install Nginx or Apache to proxy the requests to your odoo-server process.

I do not use the Ansible dependency system, so you can freely choose which roles you use to install these dependencies.

Role Variables
--------------

```yaml
odoo_user: a dictionary holding all crucial information about the Odoo user and instance
odoo_server_config: a dictionary holding you odoo-server configuration parameters
odoo_daemon: path to the odoo-bin program of the checkout
odoo_config: path to the Odoo configuration file
odoo_directories: list of directories that need to be created
odoo_log: path to the Odoo log file
odoo_service_state: state of the odoo service
odoo_service_enabled: set to enable / disable odoo service
odoo_wkhtmltopdf_package: url to the wkhtmltopdf deb package
```

View the default vars - defaults/main.yml - for a more detailed example.

`odoo_user` and `odoo_server_config` are replaced as a whole when you set them, so copy all their keys.

Replace the default `admin_passwd`: it protects the creation and deletion of databases.

The default wkhtmltopdf is the last release of the project, from 2023. It gets no more security fixes. Set `odoo_wkhtmltopdf_package` to use another build.

Changes
-------

The role no longer supports systems older than the ones above, and it does not upgrade a host that ran an earlier version of it.

| What | Before | Now |
|---|---|---|
| Default Odoo version | 8.0 | 20.0 |
| Default `odoo_daemon` | `/srv/odoo/8.0/openerp-server` | `odoo-bin` in the checkout of `odoo_user` |
| Default `addons_path` | `/srv/odoo/8.0/addons` | `addons` in the checkout of `odoo_user` |
| Default `odoo_wkhtmltopdf_package` | 0.12.2.1 for Ubuntu 14.04, amd64 | 0.12.6.1 for the host's system, amd64 or arm64 |
| Service `odoo-server` | init script | systemd unit |
| Installed packages | the Python packages Odoo lists | also the fonts and PostgreSQL client it lists, `acl` and `python3-psycopg2` |
| `odoo_config` set to another path | the file was still written to `/etc/odoo/odoo-server.conf` | the file is written to that path |
| Mode of the configuration file | 0644 | 0640 |
| Configuration file with `--diff` | shown, with `admin_passwd` | not shown |
| Creating `odoo_directories` | as root | as `odoo` where it can, otherwise as root in an existing directory |
| Creating `odoo_config` | as root | as root in an existing directory; `odoo` writes the content |
| Links in those paths | followed as root | root creates nothing at a link, or on a path that leads from an ordinary user's directory into another user's; the role stops there |
| `odoo_service_state: stopped` | a changed configuration started Odoo | Odoo stays stopped |

Example Playbook
----------------

```yaml
- hosts: servers
  roles:
     - { role: MichaelRigart.odoo, become: true }
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>

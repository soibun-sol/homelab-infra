# Handoff

## 2026-12-16 — Repository scaffold and CI

**Objective** — Establish the project layout and catch YAML, Ansible and
credential mistakes before merging changes.

**Changes and files** — Added README.md, .gitignore, .yamllint, .ansible-lint,
requirements-dev.txt and .github/workflows/ci.yml. Added an empty inventory
in ansible/inventory/hosts.yml and an empty collection list in ansible/requirements.yml.
Added .gitkeep files under ansible/{group_vars,host_vars,roles,playbooks},
monitoring/{prometheus,alertmanager,grafana} and docs/decisions. Created HANDOFF.md.

**Local validation** — From the repository root with the development environment active

- `export ANSIBLE_HOME="$PWD/.ansible"` kept temporary files in the workspace.
- `yamllint .` passed.
- `ansible-lint --offline ansible/` passed on two files with zero rule violations.
- `.venv/gitleaks/gitleaks git --redact --log-opts="--all"` found no leaks in existing history.
- `.venv/gitleaks/gitleaks git --pre-commit --staged --redact` found no leaks in the scaffold.
- `git diff --cached --check` passed.
- `git check-ignore .vault_pass .vault-password.txt ansible/site.retry` matched all three paths.

**Lab steps** — None. There is no playbook to dry-run or apply and no host state to roll back.

**Rollback** — Close the PR before merge or use GitHub's Revert on the merged PR
and review the resulting rollback PR.

**Open issues and next steps** — Check both GitHub Actions jobs before merging.
Confirm the host list and SSH users with Keegan before populating inventory.

## 2026-12-17 — Import the working Proxmox fail2ban play

**Objective and changes** — Record ansible01 as the control node and move
the existing play into a role without changing its managed state. Preserve
the peer exemptions, SSH users and silent interpreter discovery. Ignore the
local source checkout in Git and YAML lint. Only builtin modules are used.

**Files** — AGENTS.md, .gitignore, .yamllint, README.md, HANDOFF.md,
ansible.cfg, ansible/inventory/hosts.yml, ansible/requirements.yml,
ansible/playbooks/fail2ban.yml and ansible/roles/fail2ban/{README.md,
tasks/main.yml,handlers/main.yml,templates/jail.local.j2}.

**Local validation** — From the repository root in Bash

- `export ANSIBLE_HOME="$PWD/.ansible"` set the local workspace.
- `yamllint .` and `ansible-lint --offline ansible/` passed with no findings.
- `ansible-playbook --syntax-check ansible/playbooks/fail2ban.yml` passed.
- `ansible-playbook ansible/playbooks/fail2ban.yml --list-hosts` listed only pve1 and pve2.
- `diff -u <(ansible-inventory -i import-ansible01/inventory.ini --list) <(ansible-inventory --list)` found no differences.
- `cmp import-ansible01/templates/jail.local.j2 ansible/roles/fail2ban/templates/jail.local.j2` matched.
- `git check-ignore import-ansible01/inventory.ini` matched. `git diff --check` passed.

**Lab verification and rollback**

On ansible01 as `keegan`, start in the existing working repository with
Ansible and SSH access configured. Keep that checkout for rollback. Use the
new repository root so Ansible reads its inventory and role paths from
`ansible.cfg`. All modules ship with ansible-core.

```sh
previous_repo="$PWD"
git clone --branch codex/import-ansible01 https://github.com/soibun-sol/homelab-infra.git "$HOME/homelab-infra"
cd "$HOME/homelab-infra"
ansible-playbook --check --diff ansible/playbooks/fail2ban.yml
```

Expect only pve1 and pve2, each with `changed=0 failed=0 unreachable=0`.
Stop and investigate any difference. After a clean check, run

```sh
ansible-playbook ansible/playbooks/fail2ban.yml
```

**Rollback** — A clean run needs no rollback. To reapply the previous
managed configuration in the same shell, review the dry run first.

```sh
cd "$previous_repo"
ansible-playbook --check --diff fail2ban.yml
ansible-playbook fail2ban.yml
```

The old playbook restores its intended state. It cannot recover undocumented
manual edits. After merge, omit `--branch codex/import-ansible01` for a fresh clone.

**Open issues and next steps** — Verify both CI jobs before merge. No lab hosts were contacted. Confirm zero changes on both nodes.

## 2026-12-21 — Rocky Linux 9 Node Exporter

**Objective and changes** — Manage EPEL Node Exporter on three Rocky hosts
without touching Debian exporters. Added local automation inventory,
service management, a source-specific firewalld rule and a collection
install before offline lint. Pinned ansible.posix 1.6.1 for core 2.14.18.

**Files** — `ansible/inventory/hosts.yml`, `ansible/requirements.yml`,
`ansible/playbooks/node_exporter.yml`, `ansible/roles/node_exporter/`
(`defaults/main.yml`, `tasks/main.yml`, `README.md`), `.github/workflows/ci.yml`,
`README.md` and `HANDOFF.md`.

**Local validation** — From the repository root on the T440p, these checks
passed with local core 2.20.12. Galaxy listed 1.6.1 first. Host listing
returned exactly lnx01, ansible01 and ipa01. Offline lint passed despite
the local firewalld library falling back to defaults because it could
not read its configuration.

```sh
export ANSIBLE_HOME="$PWD/.ansible" XDG_CACHE_HOME="$PWD/.ansible/cache"
ansible-galaxy collection install -r ansible/requirements.yml --force
ansible-galaxy collection list ansible.posix
yamllint .
ansible-playbook --syntax-check ansible/playbooks/node_exporter.yml
ansible-playbook --list-hosts ansible/playbooks/node_exporter.yml
ansible-lint --offline ansible/
git diff --check
```

### Run from ansible01

As `keegan` in the repository root, replace the incompatible user collection
(2.2.2) and verify the version before running any playbook.

```sh
ansible-galaxy collection install -r ansible/requirements.yml --force
ansible-galaxy collection list ansible.posix
```

Confirm 1.6.1 is first in the collection search path for core 2.14.18.
A system copy may also appear. This changes the user collection for other
playbooks too. If reverting that change separately, restore the previous
user version with `ansible-galaxy collection install ansible.posix:2.2.2 --force`
only after any host rollback.

Work through lnx01, ansible01 and ipa01 individually. Finish verification
on each before moving on. Record whether EPEL, the package, the service
and the rule already exist. Check that the default zone covers the lab
interface and no broader rule permits port 9100. Without running firewalld,
verify access controls separately before starting the exporter.

```sh
host=lnx01  # Next use host=ansible01, then host=ipa01
ansible-playbook --check --diff ansible/playbooks/node_exporter.yml --limit "$host" -K
```

Review before applying. A simulated EPEL install skips package resolution,
and a missing unit skips service management in check mode. Run once to
apply, then repeat to verify `changed=0 failed=0 unreachable=0`.

```sh
ansible-playbook ansible/playbooks/node_exporter.yml --limit "$host" -K
ansible-playbook ansible/playbooks/node_exporter.yml --limit "$host" -K
```

### Rollback

For a fresh installation only, keep the same single host selected. Review
the first command before running the second. This removes the matching
rule when firewalld is running, stops and disables the unit, and removes
the RPM. If the package or rule predates this rollout, preserve it and
restore only the changes identified in the dry run. EPEL remains available
for other packages. If firewalld has stopped since deployment, the permanent
rule will need review when it returns.

```sh
ansible-playbook --check --diff ansible/playbooks/node_exporter.yml --limit "$host" -K -e node_exporter_state=absent
ansible-playbook ansible/playbooks/node_exporter.yml --limit "$host" -K -e node_exporter_state=absent
```

**Open issues and next steps** — No hosts contacted. Confirm the lnx01
package layout on the other two hosts, check live access from Prometheus,
verify first-run check mode and repeat-run results on core 2.14.18,
and review PR lint and Gitleaks results before merge.

## Ordered patching

**2026-12-22** — Apply Linux package updates in a fixed sequence and stop
at the first failure. Separate plays preserve order even with a different
inventory order. Per-host limits allow separate sudo credentials. No play
targets the backup server.

**Files** — Added `ansible/playbooks/patch.yml`, `tests/patch-order.sh` and
`ansible/roles/patching/` (README.md, defaults/main.yml and tasks/main.yml,
preflight.yml, reboot.yml and health.yml). Updated README.md and HANDOFF.md.

**Local validation** — From the repository root on the T440p use the
repository lint environment for the first two checks and core 2.14.18
for the playbook checks.

```sh
yamllint .
ansible-lint --offline ansible/
ansible-playbook --version
ansible-playbook --syntax-check ansible/playbooks/patch.yml
bash tests/patch-order.sh
git diff --check
```

Both linters and syntax checks passed. The local test copies the playbook
into a temporary directory, uses a reversed inline inventory and substitutes
a debug/fail role with fact gathering disabled. The injected ansible01
failure returned 2. Only lnx01 and ansible01 appeared in the trace.
The pve1 limit and successful six-host dry-run order also passed.
Temporary module simulations (`bash /tmp/patch-mock.sh --check --diff`
and `bash /tmp/patch-mock.sh`) exercised role conditions with healthy,
up-to-date fixtures. All six reported zero changes. These temporary
fixtures do not test real package transactions or prove live idempotence.

### Maintenance on ansible01

As keegan in the repository root, verify the intended pre-update PBS
restore point for each guest and confirm a recovery plan for each physical
node before updating it. Record current kernel versions and ensure console
access. Run one command at a time. Inspect the preview before applying.
Stop on any failure or unexpected result. Repeat each real command before
moving on and require changed=0, failed=0 and unreachable=0. Check mode
uses existing package metadata, so a real refresh may find additional updates.

Guest rollback requires a PBS restore through Proxmox. Stop maintenance,
verify the selected backup and obtain approval before replacing any guest.
A restore can lose writes since the backup. Verify services after recovery.

#### lnx01

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit lnx01 -K
ansible-playbook ansible/playbooks/patch.yml --limit lnx01 -K
```

**Rollback** — Restore VM 322 from its pre-update PBS backup and verify domain access.

#### ansible01

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit ansible01 -K
ansible-playbook ansible/playbooks/patch.yml --limit ansible01 -K
```

**Rollback** — Restore container 302 from PBS using the Proxmox console. Verify the control checkout and Ansible before resuming.

#### ipa01

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit ipa01 -K
ansible-playbook ansible/playbooks/patch.yml --limit ipa01 -K
```

**Rollback** — Restore VM 301 from PBS. Verify identity services with `ipactl status`.

#### docker-01

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit docker-01 -K
ansible-playbook ansible/playbooks/patch.yml --limit docker-01 -K
```

**Rollback** — Restore VM 200 from PBS. Unlock the encrypted disk at the Proxmox console and verify all five containers. Never automate this reboot.

#### pve2

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit pve2 -K
ansible-playbook ansible/playbooks/patch.yml --limit pve2 -K
```

**Rollback** — Keep pve1 unchanged. For a kernel regression, arrange a supervised boot of pve2 into its previous installed kernel after accounting for hosted guests, including ansible01.

#### pve1

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit pve1 -K
ansible-playbook ansible/playbooks/patch.yml --limit pve1 -K
```

**Rollback** — Confirm pve2 is healthy. For a kernel regression, arrange a supervised boot of pve1 into its previous installed kernel after accounting for hosted guests.

A previous kernel only addresses kernel regressions. For other node
failures, stop and recover affected packages and configuration from a
verified pre-update host recovery source. No full node restore procedure
is documented here. Defer node updates until recovery is confirmed.

**Open issues and next steps** — No lab connections or PR. Confirm local
exporter listeners, available metadata, container names, backup metrics
and repeat-run results during rollout. Review CI including Gitleaks on
the future PR. Only lnx01 and ipa01 may reboot automatically.

## 2026-12-22 — Last successful patch timestamp

**Objective and changes** — Record successful checks even when packages
are current. After health checks and before the summary, the role verifies
the existing textfile directory and publishes target Unix time without
incrementing the change count. The six-host scope is unchanged.

**Files** — `ansible/roles/patching/tasks/main.yml`,
`ansible/roles/patching/README.md`, `README.md`, `HANDOFF.md`.

**Local validation** — `yamllint .`, `ansible-lint --offline ansible/`,
`ansible-playbook --syntax-check ansible/playbooks/patch.yml` and
`git diff --check` passed. Used `export ANSIBLE_LOCAL_TEMP=/tmp/patch-local-$$`
for sandbox writes. In a temporary localhost play containing only the new
block with a temporary path and local owner/group,
`ansible-playbook -i localhost, -c local --check --diff test.yml` skipped
all four tasks. After setting `export ANSIBLE_HOME=$PWD/home ANSIBLE_REMOTE_TEMP=$PWD/remote`
for writable temporary storage, `ansible-playbook -i localhost, -c local test.yml`
failed clearly with the directory missing. With it present, two runs
produced advancing timestamps, mode 0644 and changed=0.

**Lab verification** — As keegan on ansible01 from the repository root,
follow the [ordered patching runbook](#ordered-patching) during maintenance.
Start with lnx01. The real run can install updates and reboot it.

```sh
ansible-playbook --check --diff ansible/playbooks/patch.yml --limit lnx01 -K
ansible-playbook ansible/playbooks/patch.yml --limit lnx01 -K
ansible lnx01 -m ansible.builtin.stat -a 'path=/var/lib/prometheus/node-exporter/patching.prom'
ansible lnx01 -m ansible.builtin.command -a 'cat /var/lib/prometheus/node-exporter/patching.prom'
```

**Rollback** — Return to the previous role revision to stop refreshes.
To withdraw the metric, first confirm the file belongs to this role and
the destination is unused, then rename it outside the collector glob.

```sh
ansible lnx01 -b -K -m ansible.builtin.command -a 'mv -n /var/lib/prometheus/node-exporter/patching.prom /var/lib/prometheus/node-exporter/patching.prom.disabled'
```

Use the per-host recovery steps above for package regressions.

**Open issues and next steps** — No lab connections or PR. Verify root
ownership, mode 0644 and the gauge in Prometheus before continuing in
runbook order. Review CI after opening a PR.

## Alloy rollout

2026-12-22 — Forward Linux systemd journals to Loki on docker-01, one host
at a time. Each host checks Loki first. A failure stops the rollout and
leaves earlier successful hosts running. No changes to Loki, firewalls,
network equipment or patching reboot rules.

**Files changed** — Added `ansible/playbooks/alloy.yml`,
`ansible/inventory/host_vars/docker-01.yml` and `ansible/roles/alloy/`
(README.md, defaults/main.yml, handlers/main.yml, tasks/main.yml,
tasks/debian.yml, tasks/install.yml and templates/config.alloy.j2).
Updated README.md, HANDOFF.md and AGENTS.md, including the dependency
on Tang at ipa01 for automatic disk unlock.

**Local validation** — From the repository root on the T440p, these passed
with ansible-core 2.20.12. Lint reported zero violations. The local
firewalld library used fallback settings because its config was unreadable.

```sh
export ANSIBLE_HOME=$PWD/.ansible
yamllint .
ansible-lint --offline ansible/
ansible-playbook --syntax-check ansible/playbooks/alloy.yml
ansible-playbook ansible/playbooks/alloy.yml --list-hosts
ansible-inventory --host docker-01 | grep alloy
```

Confirmed six targets and the loopback override. The CLI host listing
prints an unordered set. InventoryManager.get_hosts with inventory order
returned lnx01, ansible01, ipa01, docker-01, pve2, pve1.

**Lab run** — As keegan on ansible01 from the repository root, start with
the existing installation while Loki is loopback-only. Review each diff
before applying. Save the rollback paths printed for each host, in order
(config, environment). A blank entry means no backup for that file.

```sh
ansible-playbook --check --diff ansible/playbooks/alloy.yml --limit docker-01 -K
ansible-playbook ansible/playbooks/alloy.yml --limit docker-01 -K
```

Until Loki is reachable from the other hosts, both full runs will stop
at lnx01. Once it is reachable, run the following and expect changed=0
on the last pass.

```sh
ansible-playbook --check --diff ansible/playbooks/alloy.yml -K
ansible-playbook ansible/playbooks/alloy.yml -K
ansible-playbook ansible/playbooks/alloy.yml -K
```

**Rollback** — A failed Loki preflight needs no rollback on that host.
For each new installation affected, set the host name individually and
stop forwarding. This leaves packages, repository files and state intact.

```sh
host=lnx01
ansible "$host" -b -K -m ansible.builtin.systemd -a 'name=alloy state=stopped enabled=false'
```

For an existing running installation, restore only files changed in this
run. Enter the exact remote backup paths when prompted, leaving unchanged
files blank. On Rocky use envfile=/etc/sysconfig/alloy. Stop on any error.

```sh
host=docker-01
envfile=/etc/default/alloy
read -r -p 'Config backup path or blank > ' config
read -r -p 'Environment backup path or blank > ' args
if [ -n "$config" ]; then
  ansible "$host" -b -K -m ansible.builtin.command -a "cp -a -- $config /etc/alloy/config.alloy"
fi
if [ -n "$args" ]; then
  ansible "$host" -b -K -m ansible.builtin.command -a "cp -a -- $args $envfile"
fi
ansible "$host" -b -K -m ansible.builtin.command -a 'alloy validate /etc/alloy/config.alloy' &&
  ansible "$host" -b -K -m ansible.builtin.systemd -a 'name=alloy state=restarted'
```

**Open issues and next steps** — No lab connections or PR CI run.
Verify on core 2.14.18, check second-run results and query
`{job="journal", host="docker-01"}` in Grafana Explore, then check each
additional host after rollout. Review PR CI before merging.

## 2026-12-23 — Miniflux on lnx01

**Objective and changes**

Capture the existing RSS stack on lnx01 only. The role checks manual TLS
material before deployment, manages PostgreSQL 18 through psql, verifies
the unsigned Miniflux 2.3.6 RPM by SHA256, configures nginx and HTTPS,
and installs the nightly backup timer. Existing database objects are
preserved. Only the initial login creation receives the password on stdin.
Keep the Vault file outside Git. No inventory or collection changes.

**Files modified**

README.md, HANDOFF.md, ansible/playbooks/miniflux.yml and
ansible/roles/miniflux/ (README.md, tasks, handlers, files and templates).

**Validation on the T440p from the repository root**

```bash
yamllint .
ansible-lint --offline ansible/
bash -n ansible/roles/miniflux/files/pg-backup
ansible-playbook --syntax-check ansible/playbooks/miniflux.yml
ansible-playbook --list-hosts ansible/playbooks/miniflux.yml
```

Both linters passed. The local firewalld library used fallback settings
because its system configuration was unreadable. Bash syntax passed.
Syntax and host listing passed with Python 3.11, core 2.14.18 and
ansible.posix 1.6.1. Only lnx01 was listed. Temporary localhost fixtures
tested password rejection and duplicate HBA rule placement with changed=0
on repeat. A simulated fresh-host dry run passed with package, service and
SELinux state mocked. No lab connection or live service tests.

**Rollout on ansible01 as keegan**

Use the existing quoted alphanumeric password in the external Vault file.
Check manual TLS prerequisites and take the six-file snapshot in the
[role README](ansible/roles/miniflux/README.md#rollout-from-ansible01)
after the dry run and before the first real run.

```bash
vault="$HOME/miniflux.vault.yml"
ansible-playbook --check --diff ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
# Pause here for the snapshot on lnx01.
ansible-playbook ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
ansible-playbook ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
```

**Rollback**

From ansible01 use `ssh keegan@lnx01` and `sudo -i`, then run the
[restore commands](ansible/roles/miniflux/README.md#rollback) with the
recorded snapshot. They restore only configuration, script and units,
validate before reload and leave database files and backups untouched.
No package or migration reversal is attempted.

**Open issues and next steps**

PR CI, both Rocky 9 dry runs and live verification remain pending. Confirm
both HTTP 200 checks, enforcing SELinux and changed=0 on the repeat run.
Check the next 01:30 backup and its textfile metrics.

## 2026-12-24 — Rocky 9 hardening

**Objective and changes**

Limit SSH passwords to the management workstation and approved users,
protect sshd with fail2ban and maintain VM timekeeping. Serial execution
limits exposure if an access check fails. The LXC uses nftables and skips
chrony. The existing Proxmox fail2ban role is unchanged.

**Files modified**

README.md, HANDOFF.md, ansible/playbooks/hardening.yml,
ansible/inventory/host_vars/{lnx01,ansible01,ipa01}.yml and
ansible/roles/hardening/ (README.md, tasks/{main,ssh,fail2ban}.yml,
templates/{01-homelab.conf,jail.local}.j2).

**Local validation from the repository root**

```bash
export ANSIBLE_HOME=$PWD/.ansible XDG_CACHE_HOME=$PWD/.ansible/cache
yamllint .
ansible-lint --offline
ansible-playbook --syntax-check ansible/playbooks/hardening.yml
ansible-playbook --list-hosts ansible/playbooks/hardening.yml
```

Both linters passed. Syntax passed and the host set contained only the
three intended targets. Additional temporary controller checks used

```bash
export PYTHONPATH=/tmp/hardening-test/lib/core PATH=/tmp/hardening-test/lib/core/bin:$PATH
ansible-playbook --syntax-check ansible/playbooks/hardening.yml
ansible-playbook /tmp/hardening-order.yml
```

Core 2.14.18 passed syntax. The temporary play copied the play header,
disabled facts and used debug and fail only. A conditional initially hit
Python 3.14's missing ast.Str. A loop-based simulation confirmed lnx01
first, deliberate failure on ansible01 and no ipa01 execution.

**Lab steps and rollback**

Save the [console baseline](ansible/roles/hardening/README.md#run) first.
From the repo root as keegan on ansible01 run

```bash
ansible-playbook --check --diff ansible/playbooks/hardening.yml
ansible-playbook ansible/playbooks/hardening.yml
ansible-playbook ansible/playbooks/hardening.yml
```

For rollback use the [exact root console commands](ansible/roles/hardening/README.md#rollback)
on affected hosts in reverse order. Packages remain installed.

**Open issues and next steps**

No lab connections. PR CI, dry run, real run and changed=0 verification
remain pending. Verify new key sessions and check ansible01 for nftables
permission errors with `sudo journalctl -u fail2ban -b`.

## 2026-12-24 — SSH key access and Proxmox fail2ban

Adopt the three existing SSH drop-ins without changing their contents.
Preserve Proxmox root key access and disable root login on docker-01.
The role checks the inventory user's keys, validates before reload and
restores the previous file on failed full validation. Aggressive SSH
matching covers failed attempts against real accounts. Rocky is unchanged.

**Files modified**

README.md, HANDOFF.md, ansible/playbooks/ssh_keys_only.yml,
ansible/inventory/host_vars/docker-01.yml,
ansible/roles/ssh_keys_only/{README.md,defaults/main.yml,tasks/main.yml,templates/01-homelab.conf.j2}
and ansible/roles/fail2ban/{README.md,templates/jail.local.j2}.

**Local validation on the T440p from the repo root**

```bash
export ANSIBLE_HOME=$PWD/.ansible XDG_CACHE_HOME=$PWD/.ansible/cache
yamllint .
ansible-lint --offline
git diff --check
export PYTHONPATH=/tmp/hardening-test/lib/core PATH=/tmp/hardening-test/lib/core/bin:$PATH
ansible-playbook --syntax-check ansible/playbooks/ssh_keys_only.yml
ansible-playbook /tmp/ssh-success.yml
ansible-playbook /tmp/ssh-order.yml
```

Lint and whitespace checks passed. Core 2.14.18 passed syntax. Temporary
controller-only simulations with facts disabled confirmed pve2, pve1,
docker-01 in order and an intentional failure on pve1 stopped docker-01.
Both template variants passed a local byte comparison.

**Lab steps and rollback**

Save the console backups in the [SSH runbook](ansible/roles/ssh_keys_only/README.md#run)
and [fail2ban instructions](README.md#proxmox-fail2ban) first.
As keegan on ansible01 from the repository root, review each dry run
before applying. Expect no SSH changes and at most the SSH jail mode diff.

```sh
ansible-playbook --check --diff ansible/playbooks/ssh_keys_only.yml
ansible-playbook ansible/playbooks/ssh_keys_only.yml
ansible-playbook ansible/playbooks/ssh_keys_only.yml
ansible-playbook --check --diff ansible/playbooks/fail2ban.yml
ansible-playbook ansible/playbooks/fail2ban.yml
ansible-playbook ansible/playbooks/fail2ban.yml
```

For rollback use the linked fail2ban restore commands on affected nodes
and the [SSH console restore commands](ansible/roles/ssh_keys_only/README.md#rollback)
in reverse rollout order.

**Open issues and next steps**

No lab connections. PR CI and live checks remain pending. Confirm fresh
key logins and changed=0 on repeat runs.

## 2026-12-26 — Adopt the management firewall

Manage the existing rules without restarting unchanged services. Added
`ansible/playbooks/mgmt_firewall.yml`, `ansible/roles/mgmt_firewall/tasks/main.yml`
and the role README. Updated README.md and HANDOFF.md. Preserved both
.nft files and mgmt-firewall.service under the role's files directory.
A local timer protects changed rules until a fresh controller SSH login
and service checks succeed. The next batch requires the prior host to
finish because an unreachable host could otherwise allow rollout to continue.

**Local validation from the repository root**

```sh
export ANSIBLE_HOME=$PWD/.ansible XDG_CACHE_HOME=$PWD/.ansible/cache
yamllint .
ansible-lint
ansible-playbook --syntax-check ansible/playbooks/mgmt_firewall.yml
sha256sum ansible/roles/mgmt_firewall/files/*
export ANSIBLE_REMOTE_TEMP=$PWD/.ansible/tmp
ansible-playbook --check --diff -i 'pve2,pve1,docker-01,' -c local -e ansible_become=false ansible/playbooks/mgmt_firewall.yml
ANSIBLE_REMOTE_TEMP=/dev/null/invalid ansible-playbook --check --diff -i 'pve2,pve1,docker-01,' -c local -e ansible_become=false ansible/playbooks/mgmt_firewall.yml
```

Lint and syntax passed on the local toolchain (core 2.20.12). All three
SHA-256 hashes matched the originals. The local-only preview predicted
two missing files per host in the requested order. The last test failed
as intended on unreachable pve2 and blocked the pve1 role before contact.

**Lab steps and rollback**

As keegan on ansible01 from the repository root, keep console access
open and investigate any unexpected diff before applying.

```sh
ansible-playbook --check --diff ansible/playbooks/mgmt_firewall.yml
ansible-playbook ansible/playbooks/mgmt_firewall.yml
ansible-playbook ansible/playbooks/mgmt_firewall.yml
```

If SSH fails, allow five minutes for recovery without rebooting or retrying.
Use the [console rollback commands](ansible/roles/mgmt_firewall/README.md#console-rollback)
to restore the previous rules or disable a first installation.

**Open issues and next steps**

No lab connections. Core 2.14.18, live timer behavior, changed=0 on
adoption and repeat, and PR CI remain unverified.

## 2026-12-27 — Bootstrap firewalld for Miniflux

Support Rocky 9 images without firewalld. The role installs the package,
enables and starts the service, then applies the existing HTTPS rule.
Check mode uses service facts to skip a missing unit and waits for a
running daemon before checking HTTPS. The ansible.posix 1.6.1 pin,
default zone and SSH rules are unchanged.

Changed `ansible/roles/miniflux/tasks/nginx.yml`,
`ansible/roles/miniflux/README.md`, `README.md` and `HANDOFF.md`.

Local validation passed with `yamllint .`, `ansible-lint --offline ansible/`
(0 failures, 0 lint warnings) and `git diff --check`.

**Lab validation and rollback**

No hosts contacted. As keegan on ansible01 from the repo root, follow the
[role README](ansible/roles/miniflux/README.md) for TLS and file snapshots.
Expect changed=0 on lnx01 if firewalld is already enabled and running
and the stack is in sync. Investigate unexpected changes before applying.

```bash
vault="$HOME/miniflux.vault.yml"
ansible-playbook --check --diff ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
ansible-playbook ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
ansible-playbook ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
```

If the preview is unexpected, stop and return to the previous revision.
A no-change run needs no host rollback. For changed stack files use the
[documented rollback](ansible/roles/miniflux/README.md#rollback), which
leaves firewalld active. On a new VM, take a VM snapshot before applying
and use it for full rollback if needed. Fresh-image behavior and live
idempotence still need lab validation. Review CI before merging.

## 2026-12-27 — Adopt Prometheus rules on docker-01

Track 26 existing alerts verbatim and validate before reload. Added
`monitoring/prometheus/rules/{glpi,grafana,pve,web}.yml`,
`tests/grafana.yml`, `ansible/playbooks/prometheus_rules.yml` and
`ansible/roles/prometheus_rules/{README.md,tasks/main.yml,vars/main.yml}`.
Updated `.github/workflows/ci.yml`, `.yamllint`, README.md, AGENTS.md and HANDOFF.md.

Local checks passed on the T440p workspace. All four original SHA-256 hashes
matched. Promtool found 2, 2, 19 and 3 rules and passed the backup age test.

```bash
yamllint .
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local ansible-lint --offline ansible/
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local ansible-playbook --syntax-check ansible/playbooks/prometheus_rules.yml
promtool() { podman run --rm --security-opt label=disable --entrypoint promtool -v "$PWD:/repo:ro" -w /repo docker.io/prom/prometheus:v3.17.0 "$@"; }
promtool check rules monitoring/prometheus/rules/*.yml && promtool test rules tests/grafana.yml
```

A temporary localhost simulation (`ANSIBLE_REMOTE_TEMP=/tmp/prom-remote bash /tmp/test-prom-role.sh`)
used local ownership, a stub Docker command and mock HTTP server. Preview
left mode intact. Forced validation failure restored contents and mode without
POST. Successful apply reloaded once and the next run reported changed=0.

No lab connections. After CI and review, run as keegan from the repo root
on ansible01. Stop unless the preview shows only pve.yml ownership and mode.

```sh
ansible-playbook --check --diff ansible/playbooks/prometheus_rules.yml -K
ansible-playbook ansible/playbooks/prometheus_rules.yml -K
ansible-playbook ansible/playbooks/prometheus_rules.yml -K
```

Rollback after successful first adoption, from the same directory

```sh
ansible docker-01 -b -K -m ansible.builtin.file --check --diff \
  -a 'path=/opt/monitoring/prometheus/rules/pve.yml owner=ubuntuserver group=ubuntuserver mode=0664'
ansible docker-01 -b -K -m ansible.builtin.file \
  -a 'path=/opt/monitoring/prometheus/rules/pve.yml owner=ubuntuserver group=ubuntuserver mode=0664'
```

Live verification remains open. Confirm lifecycle POST is enabled, all alerts
evaluate successfully and the second run reports changed=0. Config check
failure rolls back automatically. See the role README for post-reload failures.

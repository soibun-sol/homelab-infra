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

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

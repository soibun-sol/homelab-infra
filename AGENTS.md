# AGENTS.md - Instructions for Codex in homelab-infra

## Purpose

This repo is infrastructure-as-code for Keegan's homelab. It is also a public portfolio piece that hiring managers will read as evidence of Linux sysadmin and DevOps skill. Everything in this repo describes how the lab is actually configured. Write code and docs that you would be comfortable having an interviewer read line by line.

Keegan is moving from field-service work into Linux sysadmin / DevOps. Keep the work clear, conventional, and explainable.

## HARD CONSTRAINT: VLAN 20 and the household security cameras

VLAN 20 (Home-WiFi) carries the household security cameras. An outage there is a real-world problem, not a lab inconvenience.

- Before proposing any change that could disrupt the EdgeRouter X, the Cisco switch (lab-sw1), the access point, or VLAN 20, say so explicitly and get Keegan's approval first.
- Playbooks and roles must NOT target the router, switch, or AP unless Keegan explicitly asks. If he does ask, the first run is always check mode (`--check --diff`), and the change comes with a rollback step.
- When in doubt whether a change touches that path, assume it does and ask.

## Public repo security

This repo is public. Treat every file as published.

- Never commit passwords, API keys, tokens, private keys, kubeconfigs, or Ansible Vault plaintext.
- Secrets live in Ansible Vault (encrypted files only) or are referenced in text as "stored in password manager".
- Real internal RFC1918 addresses (192.168.x.x) are fine. Do NOT include public IPs, ISP details, or Keegan's home address.
- CI runs a secret scan (gitleaks). Do not bypass or disable it. If it flags something, remove the secret and tell Keegan so he can rotate it.

## Lab facts

Use these exactly. If a task needs a fact not listed here, ask rather than guess.

- Proxmox cluster, two nodes: pve1 192.168.30.10, pve2 192.168.30.11
- Switch: Cisco Catalyst 2960X (lab-sw1). Router: EdgeRouter X (router-on-a-stick).
- VLAN 10 Management, VLAN 20 Home-WiFi, VLAN 30 Homelab (192.168.30.0/24)
- docker-01 (VM 200, 192.168.30.50): Prometheus, Grafana, Alertmanager, Portainer, Loki and Alloy. Since 2026-12-22, Clevis automatically unlocks the encrypted disk at boot using Tang on ipa01. ipa01 must be up and reachable. Keep the patching reboot restriction.
- ipa01 (VM 301, Rocky Linux 9, 192.168.30.30): FreeIPA, realm LAB.HOME.ARPA, domain lab.home.arpa
- dc01 (VM 320, Windows Server 2025, 192.168.30.32): Active Directory DC for corp.home.arpa. client01 (Windows 11 VM) is joined to it.
- ansible01 (LXC 302 on pve2, Rocky Linux 9, 192.168.30.31) is the Ansible control node. Keegan runs playbooks there as keegan.
- Planned: Gitea, Restic backups
- Workstations: ThinkPad T440p (Fedora Sway) and a MacBook.

## Repo layout

```
ansible/
  inventory/hosts.yml
  group_vars/
  host_vars/
  roles/
  playbooks/
  requirements.yml
monitoring/
  prometheus/        # alert and recording rules
  alertmanager/      # alertmanager config (no secrets)
  grafana/           # dashboards as JSON
docs/
  decisions/         # ADRs: docs/decisions/NNNN-title.md
.github/workflows/
HANDOFF.md
README.md
AGENTS.md
```

Each role gets its own README covering purpose, variables, and an example play.

## Working rules

- Never assume live configuration. Read the existing files in the repo first, and state any assumption you are making in your PR description.
- Codex does NOT connect to lab hosts. You write code and the exact commands for Keegan to run from ansible01 for playbooks and the T440p for local checks.
- Every set of run instructions must include:
  1. A dry run: `ansible-playbook --check --diff ...`
  2. The real run
  3. A rollback step
- Roles must be idempotent. A second run should report no changes.
- Pin collection versions in `ansible/requirements.yml`.
- One small change per branch. Branch names: `codex/<topic>`.
- Never push directly to main. Never force-push. Keegan reviews and merges.
- Record architectural decisions as ADRs in `docs/decisions/`.
- Prefer official vendor documentation and well-maintained community roles over clever custom code.
- Destructive operations (deleting data, wiping disks, removing VMs, changing firewall or VLAN config) require Keegan's explicit approval before you propose the commands.

## Definition of done

A task is not done until all of these are true:

- `yamllint` and `ansible-lint` pass locally (state the commands and results).
- CI is green on the PR.
- The README, and the role README if a role changed, are updated.
- A HANDOFF.md entry is written.

## CI

`.github/workflows/ci.yml` runs on every push and pull request:

- `yamllint`
- `ansible-lint`
- `promtool check rules` and `promtool test rules` (Prometheus v3.17.0)
- secret scan with gitleaks

Keep it fast and readable. Pin action versions.

## Commit messages

Conventional style with a `[codex]` prefix:

```
[codex] feat(common): add chrony NTP configuration
[codex] fix(ci): pin gitleaks action version
[codex] docs(adr): record decision to use Ansible Vault
```

Types: feat, fix, docs, chore, refactor, ci, test.

## Handoff

At the end of each task, append an entry to HANDOFF.md (newest at the bottom, do not rewrite old entries) with:

- Date
- Objective
- Changes
- Files modified
- Validation performed (exact commands and their results)
- What Keegan needs to run on the lab (exact commands, dry run first)
- Rollback
- Open issues
- Next steps

Claude reads HANDOFF.md and writes the matching documentation in Keegan's separate, private Obsidian vault (homelab-vault). Codex must NOT edit or reference paths in that vault. Write HANDOFF.md so it makes sense without outside context.

## Suggested first tasks (in order)

1. Repo scaffold and CI: directory layout, README, `.yamllint`, `.ansible-lint`, gitleaks, GitHub Actions workflow, `.gitignore` covering vault password files and `*.retry`.
2. Inventory: `ansible/inventory/hosts.yml` with groups for the Proxmox nodes, docker-01, ipa01, and Windows hosts. Ask Keegan to confirm the host list and SSH users.
3. `common` role for Linux hosts: chrony (NTP), fail2ban, node_exporter.
4. FreeIPA client enrollment role for Linux hosts against LAB.HOME.ARPA (enrollment secrets via Ansible Vault or prompt, never in the repo).
5. Import existing Prometheus alert rules and Grafana dashboards as files in `monitoring/`. Ask Keegan to supply the current files; do not reconstruct them from memory.
6. Restic backup role.

## Communication

Keegan is learning, and this repo is part of his interview story. In every PR description, briefly explain the why behind the choices: what problem the change solves, what alternatives you considered, and what could go wrong. Keep it plain and short enough that he can retell it in an interview.

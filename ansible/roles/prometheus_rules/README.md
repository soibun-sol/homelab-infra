# Prometheus rules

Manage four existing regular files on docker-01. The role copies the repository
YAML verbatim as root:root 0644 and leaves all other files, including backups,
alone. No inventory variables are required. Internal variables in
`vars/main.yml` define the source directory (`prometheus_rules_source`),
destination (`prometheus_rules_dest`) and filenames (`prometheus_rules_files`).

Example play from `ansible/playbooks/prometheus_rules.yml`

```yaml
- name: Manage Prometheus alert rules
  hosts: docker-01
  become: true
  gather_facts: false
  roles:
    - prometheus_rules
```

## Preview and apply

From the repository root as keegan on ansible01, preview first.

```sh
ansible-playbook --check --diff ansible/playbooks/prometheus_rules.yml -K
```

Expect only pve.yml to move from ubuntuserver:ubuntuserver 0664 to
root:root 0644. Stop on any content diff during adoption. Check mode skips
validation, reload and API requests. Apply and repeat to confirm changed=0.

```sh
ansible-playbook ansible/playbooks/prometheus_rules.yml -K
ansible-playbook ansible/playbooks/prometheus_rules.yml -K
```

Changes trigger a full configuration check inside the prometheus container
before a lifecycle POST to localhost port 9090. Every real run polls
`/api/v1/rules` for healthy alert names by file under `/etc/prometheus/rules`.
Allow about three minutes per file for evaluation. A firing alert can be healthy.

## Rollback

Copy or config validation failure restores the in-memory snapshot including
ownership and mode before failing without a reload. Avoid concurrent edits.
For a failed POST or health check, inspect Prometheus logs. The validated
files remain on disk. A no-change run checks health but skips reload.

To undo the first metadata-only deployment from ansible01, run

```sh
ansible docker-01 -b -K -m ansible.builtin.file --check --diff \
  -a 'path=/opt/monitoring/prometheus/rules/pve.yml owner=ubuntuserver group=ubuntuserver mode=0664'
ansible docker-01 -b -K -m ansible.builtin.file \
  -a 'path=/opt/monitoring/prometheus/rules/pve.yml owner=ubuntuserver group=ubuntuserver mode=0664'
```

For later content changes, use a checkout of the last known good rules revision
and repeat the preview and apply steps above.

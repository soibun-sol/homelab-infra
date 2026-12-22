#!/usr/bin/env bash
# Copy only the playbook. All targets are local and the test role only logs or fails.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp ansible/playbooks/patch.yml "$work/"
cd "$work"
touch ansible.cfg
mkdir -p roles/patching/tasks
cat > roles/patching/tasks/main.yml <<'YAML'
---
- name: Trace selected hosts
  ansible.builtin.debug:
    msg: "visited {{ inventory_hostname }}"

- name: Inject failure
  ansible.builtin.fail:
    msg: intentional failure
  when: inventory_hostname == 'ansible01' and inject | default(true) | bool
YAML
run_test() {
    ANSIBLE_CONFIG="$work/ansible.cfg" ANSIBLE_GATHERING=explicit ansible-playbook \
        -i 'pve1,pve2,docker-01,ipa01,ansible01,lnx01,' -c local \
        -e ansible_become=false patch.yml "$@"
}
status=0
run_test > trace || status=$?
cat trace
test "$status" = 2
grep -q 'intentional failure' trace
test "$(grep -oE 'visited [a-z0-9-]+' trace)" = $'visited lnx01\nvisited ansible01'
run_test --limit pve1 > limited
test "$(grep -oE 'visited [a-z0-9-]+' limited)" = 'visited pve1'
run_test --check --diff -e inject=false > full
expected=$'visited lnx01\nvisited ansible01\nvisited ipa01\nvisited docker-01\nvisited pve2\nvisited pve1'
test "$(grep -oE 'visited [a-z0-9-]+' full)" = "$expected"
echo 'Failure stop, single-host limit and full order passed.'

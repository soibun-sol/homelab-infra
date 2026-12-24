# Rocky 9 hardening

[The example play](../../playbooks/hardening.yml) uses privilege escalation,
one host per batch and a fatal error boundary. The explicit pattern puts
lnx01 first and the FreeIPA server last. Use the whole play from ansible01
as keegan because its inventory connection is local. Only built-in modules
are needed with ansible-core 2.14.18 and the repository's ansible.posix 1.6.1 pin.

## Access and services

The way back in is the **Proxmox console**. Verify console login and test
keegan's key in a second session before rollout. A readable public key
doesn't prove you have its private half. Keep the original session open.

The inventory variable `hardening_password_users` is a comma-separated SSH
user pattern. lnx01 allows `*@corp.home.arpa` and the other two also allow
`khinton`, only from 192.168.10.20. The first drop-in wins for global
settings. The role leaves 04-ipa.conf and GSSAPI alone. It validates the
candidate and full configuration, reloads sshd on change and checks effective
policy for keegan and a synthetic AD username at both source addresses.
Failed full validation or access checks trigger restoration and halt rollout.

EPEL must already be available. The VMs use firewalld rich rules and keep
their chrony sources. The unprivileged ansible01 LXC skips chrony and uses
nftables. Jail status alone cannot prove the container can enforce bans.
Check its journal for permission errors. Other enabled jails cause failure
so review existing overrides before applying.

## Run

Before the first apply, on each host from a root console, save a baseline
once. Use a fresh directory name for subsequent rollouts and match it below.

```bash
(
  set -e
  d=/root/pre-hardening
  mkdir -m 700 "$d"
  for f in /etc/ssh/sshd_config.d/01-homelab.conf /etc/fail2ban/jail.local; do
    if test -f "$f"; then cp -a "$f" "$d/"; fi
  done
  systemctl is-active fail2ban > "$d/active" || true
  systemctl is-enabled fail2ban > "$d/enabled" || true
  touch "$d/ready"
)
```

From the repository root on ansible01, review the preview before applying.
On first install check mode skips jail rendering if the directory is absent.
Activation and live policy checks require a real run. Repeat to verify
`changed=0` on all three hosts.

```bash
ansible-playbook --check --diff ansible/playbooks/hardening.yml
ansible-playbook ansible/playbooks/hardening.yml
ansible-playbook ansible/playbooks/hardening.yml
```

## Rollback

On each affected host in reverse order, use the Proxmox console as root.
This restores the two files and ordinary enabled/active fail2ban states.
It retains installed packages and leaves the VMs' existing chronyd running.

```bash
(
  set -e
  d=/root/pre-hardening
  test -f "$d/ready"
  restore_policy() {
    if test -f "$d/${1##*/}"; then
      cp -a "$d/${1##*/}" "$1"
    elif test -f "$1"; then
      mv "$1" "$d/${1##*/}.withdrawn"
    fi
  }
  restore_policy /etc/ssh/sshd_config.d/01-homelab.conf
  /usr/sbin/sshd -t
  systemctl reload sshd
  restore_policy /etc/fail2ban/jail.local
  if systemctl cat fail2ban >/dev/null 2>&1; then
    if grep -qx enabled "$d/enabled"; then systemctl enable fail2ban
    else systemctl disable fail2ban; fi
    if grep -qx active "$d/active"; then systemctl restart fail2ban
    else systemctl stop fail2ban; fi
  fi
)
```

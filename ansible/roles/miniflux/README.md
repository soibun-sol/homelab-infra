# Miniflux on lnx01

Manage the existing Rocky 9 x86_64 RSS reader at https://rss.lab.home.arpa.
PostgreSQL 18 and Miniflux listen for the application connection on loopback.
nginx terminates TLS. Only HTTPS is opened in the default firewalld zone.
SELinux stays enforcing with the persistent HTTP relay boolean.

The sole input is `miniflux_db_password`. Store the existing database password
as a quoted YAML string of ASCII letters and digits in an Ansible Vault file
outside the checkout, even when encrypted. A different value breaks login
because the role only sets the password when creating the PostgreSQL login.
The login and database are checked separately with psql. No database collection
or vendor RPM repository is needed. The pinned SHA256 authenticates the
expected unsigned RPM contents. Review any version difference before running
because installing the pin may downgrade a newer build.

## Example play

```yaml
---
- name: Manage the RSS reader on lnx01
  hosts: lnx01
  become: true
  roles:
    - miniflux
```

## Rollout from ansible01

Use the repo root as keegan with ansible-core 2.14.18 and ansible.posix 1.6.1.
Assume Rocky AppStream offers postgresql:18 and openssl and curl are installed.
The role installs, enables and starts firewalld before allowing HTTPS.
On a fresh image, check mode previews the package install and skips the
missing service and its HTTPS rule. Before applying, verify that the existing
zone policy permits your SSH access. The role leaves SSH rules and the
default zone unchanged.

Install the FreeIPA
certificate at `/etc/pki/nginx/rss.crt` and its matching unencrypted key at
`/etc/pki/nginx/private/rss.key` by hand. The certificate must have more than
30 days left. Only public keys are compared locally on lnx01.

Use the path below for the external Vault file or adjust it to match yours.
Create it once with `ansible-vault create "$vault"` if needed.

```bash
vault="$HOME/miniflux.vault.yml"
ansible-playbook --check --diff ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
```

A fresh host can preview without TLS files. Check mode reports missing files
and skips actions that depend on installed software or live services, including
RPM installation, timer activation and endpoint tests. It cannot predict every
change. A real run requires both TLS files before installing anything.

Before applying to the existing stack, save the current files locally on
lnx01. From ansible01 run `ssh keegan@lnx01`, then `sudo -i` and run the
following in Bash. Record the printed directory. Stop if any copy fails.
The snapshot contains credentials and must stay on lnx01.

```bash
snapshot=$(mktemp -d /root/miniflux-before.XXXXXXXX)
echo "$snapshot"
cp -a --parents /etc/miniflux.conf /etc/nginx/conf.d/miniflux.conf \
  /var/lib/pgsql/data/pg_hba.conf /usr/local/sbin/pg-backup \
  /etc/systemd/system/pg-backup.{service,timer} "$snapshot/"
exit
exit
```

Back on ansible01, apply and repeat. Expect `changed=0` on the second run.
Both health checks require HTTP 200. The HTTPS probe uses loopback with
the real server name and skips trust verification because lnx01 lacks the CA.

```bash
ansible-playbook ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
ansible-playbook ansible/playbooks/miniflux.yml -K --ask-vault-pass -e "@$vault"
```

For a new instance only, create the web admin interactively on lnx01 with
`sudo miniflux -config-file /etc/miniflux.conf -create-admin`.

The persistent timer runs at 01:30 local time. It checks the dump catalog
for entries table data before publishing the dump and exports roles separately.
Keep `/var/lib/pgsql/backups` private because roles.sql contains password hashes.
The script uses `-mtime +14` for dumps and `-mtime +1` for incomplete files.
It publishes metrics only when the node exporter directory exists.

## Rollback

For the existing stack, reconnect with `ssh keegan@lnx01` and `sudo -i`.
Enter the recorded directory below. Restore only the six managed files.
This assumes the four services were already enabled and running. It leaves
packages, SELinux, firewall settings, database contents and backups in place.
File rollback cannot reverse automatic schema migrations.

```bash
read -r -p 'Snapshot directory: ' snapshot
(
  set -e
  for file in /etc/miniflux.conf /etc/nginx/conf.d/miniflux.conf \
    /var/lib/pgsql/data/pg_hba.conf /usr/local/sbin/pg-backup \
    /etc/systemd/system/pg-backup.{service,timer}; do
    cp -a "$snapshot$file" "$file"
  done
  nginx -t
  errors=$(runuser -u postgres -- psql -XAt -v ON_ERROR_STOP=1 -d postgres \
    -c 'SELECT count(*) FROM pg_hba_file_rules WHERE error IS NOT NULL')
  test "$errors" = 0
  systemctl daemon-reload
  systemctl reload postgresql
  systemctl restart miniflux
  systemctl reload nginx
  systemctl restart pg-backup.timer
)
```

For a fresh installation without prior files, contain a failed rollout on
lnx01 with `sudo systemctl disable --now miniflux pg-backup.timer`.
Leave PostgreSQL and its backups intact.

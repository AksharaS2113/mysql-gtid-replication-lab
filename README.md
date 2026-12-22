# MySQL 8 GTID Replication Lab

A hands-on home lab where I built GTID-based MySQL 8 source-replica replication on two KVM virtual machines, then broke it on purpose and fixed it.

## What this lab covers

- GTID-based source-replica replication with `SOURCE_AUTO_POSITION`
- A consistent initial data copy with `mysqldump --set-gtid-purged=ON`
- A read-only replica (`read_only` and `super_read_only`)
- Recovery from a lost connection to the source, a duplicate-key error, and replication lag
- A small Bash health check for the replica

## Lab environment

| Item | Details |
| --- | --- |
| Host | Windows laptop (8 GB RAM), WSL2 (Ubuntu) running KVM and libvirt |
| VMs | 2 x Rocky Linux 9.9, 2 vCPU, 1.5 GB RAM each |
| db1 | 192.168.122.11, MySQL source |
| db2 | 192.168.122.12, MySQL replica |
| MySQL | 8.0.46 from Rocky's AppStream |
| Firewall / SELinux | firewalld on, SELinux enforcing |

```
          +-----------------------+    binlog events (GTID)    +-----------------------+
          | db1  192.168.122.11   | -------------------------> | db2  192.168.122.12   |
          | MySQL source          |       TCP 3306, SSL        | MySQL replica         |
          | log_bin, gtid_mode=ON |                            | super_read_only=ON    |
          +-----------------------+                            +-----------------------+
```

## Setup

1. **Both VMs:** install `mysql-server`, run `mysql_secure_installation`, and store the root login in `/root/.my.cnf` with `chmod 600`. Quote the password if it contains `#`, because `#` starts a comment in MySQL option files.
2. **db1:** add [configs/db1/replication.cnf](configs/db1/replication.cnf), restart mysqld, open the firewall with `firewall-cmd --permanent --add-service=mysql`, then run [sql/01-source-setup.sql](sql/01-source-setup.sql).
3. **db2:** add [configs/db2/replication.cnf](configs/db2/replication.cnf) without the read-only lines, and restart mysqld.
4. **Initial copy:**
   ```bash
   # db1
   mysqldump --all-databases --single-transaction --triggers --routines --events --set-gtid-purged=ON > /root/full.sql
   scp /root/full.sql db2:/root/
   # db2
   mysql -e "RESET MASTER;"
   mysql < /root/full.sql
   mysql -e "SELECT @@gtid_purged;"   # matches db1's gtid_executed
   ```
5. **db2:** turn on `read_only` and `super_read_only`, restart mysqld, then run [sql/02-replica-setup.sql](sql/02-replica-setup.sql).

## Verification

- `SHOW REPLICA STATUS\G` on db2 shows `Replica_IO_Running: Yes`, `Replica_SQL_Running: Yes` and `Seconds_Behind_Source: 0`.
- Rows inserted on db1 appear on db2 within a second.
- [scripts/check-replication.sh](scripts/check-replication.sh) prints the thread states and lag, and exits non-zero if replication is broken or behind.

![Rows inserted on db1 arriving on db2](screenshots/01-replica-receiving-rows.png)

## Failure scenarios I tested

| Scenario | What I saw on db2 | Cause | Fix |
| --- | --- | --- | --- |
| Source unreachable (mysqld stopped on db1) | `Replica_IO_Running: Connecting`, `Last_IO_Errno: 2003` | Replica can't connect to the source | Started mysqld on db1. The replica reconnected and caught up by itself, because GTID auto-positioning asks for exactly the transactions it is missing. |
| Duplicate key | `Replica_SQL_Running: No`, `Last_SQL_Errno: 1062` | A row with the same primary key was written directly on the replica first | Removed the conflicting row on db2 and ran `START REPLICA`. The source's version of the row then replicated. |
| Replication lag | `Retrieved_Gtid_Set ...:8-2016` but `Executed_Gtid_Set ...:1-16` | SQL thread stopped while 2,000 inserts ran on db1 | Started the SQL thread. The replica applied the backlog and `Executed_Gtid_Set` reached `1-2016`. |

![Duplicate key error fixed on the replica](screenshots/02-duplicate-key-fixed.png)

## What I learned

- A runtime `firewall-cmd --remove-service=mysql` doesn't cut an existing replication connection. firewalld only blocks new connections, so the replica kept streaming until it had to reconnect.
- Writing directly on a replica creates errant transactions: `gtid_executed` on db2 gained a second server UUID. That is why replicas should run with `super_read_only`.
- MySQL 8's default `caching_sha2_password` plugin needs `SOURCE_SSL=1` (or `GET_SOURCE_PUBLIC_KEY=1`) for the replication login.
- With GTIDs, `sql_replica_skip_counter` doesn't work. Skipping a transaction means committing an empty transaction under its GTID, which can leave the data out of sync, so I prefer fixing the data and checking with `CHECKSUM TABLE`.

## Repository layout

```
configs/db1/replication.cnf   source settings
configs/db2/replication.cnf   replica settings
sql/01-source-setup.sql       replication user and test data
sql/02-replica-setup.sql      CHANGE REPLICATION SOURCE TO
scripts/check-replication.sh  replica health check
screenshots/                  output from the lab
```

## Next steps

- iSCSI block storage (targetcli and iscsiadm with CHAP) between the same two VMs
- A Pacemaker cluster with a floating IP for failover

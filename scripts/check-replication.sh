#!/usr/bin/env bash
# Health check for a MySQL 8 replica. Run on the replica.
# Logs in with the credentials in ~/.my.cnf.
# Usage: ./check-replication.sh [max_lag_seconds]   (default 60)
# Exit codes: 0 healthy, 1 problem found, 2 not a replica
set -euo pipefail

MAX_LAG="${1:-60}"
status="$(mysql -e 'SHOW REPLICA STATUS\G')"

if [[ -z "$status" ]]; then
  echo "This server is not configured as a replica."
  exit 2
fi

field() { awk -F': ' -v f=" $1:" 'index($0, f) { print $2; exit }' <<<"$status"; }

io="$(field Replica_IO_Running)"
sql="$(field Replica_SQL_Running)"
lag="$(field Seconds_Behind_Source)"

echo "IO thread: ${io} | SQL thread: ${sql} | Lag: ${lag}s"

if [[ "$io" != "Yes" || "$sql" != "Yes" ]]; then
  echo "Replication is not running:"
  echo "  Last_IO_Error:  $(field Last_IO_Error)"
  echo "  Last_SQL_Error: $(field Last_SQL_Error)"
  exit 1
fi

if [[ "$lag" == "NULL" || "$lag" -gt "$MAX_LAG" ]]; then
  echo "Replica is more than ${MAX_LAG}s behind the source."
  exit 1
fi

echo "Replication is healthy."

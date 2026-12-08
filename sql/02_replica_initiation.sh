#!/bin/sh
set -eu

REPL_USER="replicator"
REPL_PASSWORD="${POSTGRES_REPLICATOR_PASSWORD}"
REPLICA_IP="${REPLICA_IP}"

psql -v ON_ERROR_STOP=1 \
    --username "$POSTGRES_USER" \
    --dbname postgres <<SQL

DO \$\$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname='${REPL_USER}'
    ) THEN
        CREATE ROLE ${REPL_USER}
            WITH LOGIN
            REPLICATION
            PASSWORD '${REPL_PASSWORD}';
    END IF;
END
\$\$;

SQL

echo "host replication ${REPL_USER} ${REPLICA_IP}/32 scram-sha-256" \
    >> "$PGDATA/pg_hba.conf"

pg_ctl reload -D "$PGDATA"
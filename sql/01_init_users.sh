#!/bin/sh
set -e

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- 1. Create Prometheus Exporter User
    CREATE USER postgres_exporter WITH PASSWORD '${POSTGRES_EXPORTER_PASSWORD}';
    ALTER USER postgres_exporter SET SEARCH_PATH TO postgres_exporter,pg_catalog;   
    GRANT CONNECT ON DATABASE "${POSTGRES_DB}" TO postgres_exporter;
    GRANT CONNECT ON DATABASE postgres TO postgres_exporter;
    GRANT pg_monitor TO postgres_exporter;

    -- 2. Create Replication User
    CREATE USER replicator WITH REPLICATION ENCRYPTED PASSWORD '${POSTGRES_REPLICATOR_PASSWORD}';
EOSQL

# Allow the replicator user to connect over the Docker network
echo "host replication replicator 0.0.0.0/0 scram-sha-256" >> "$PGDATA/pg_hba.conf"

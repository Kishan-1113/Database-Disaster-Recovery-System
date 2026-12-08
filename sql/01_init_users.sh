#!/bin/sh
set -e

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- 1. Create Prometheus Exporter User
    CREATE USER postgres_exporter WITH PASSWORD '${POSTGRES_EXPORTER_PASSWORD}';
    ALTER USER postgres_exporter SET SEARCH_PATH TO postgres_exporter,pg_catalog;   
    GRANT CONNECT ON DATABASE "${POSTGRES_DB}" TO postgres_exporter;
    GRANT CONNECT ON DATABASE postgres TO postgres_exporter;
    GRANT pg_monitor TO postgres_exporter;


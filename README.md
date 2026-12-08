# Database Disaster Recovery System

A Spring Boot REST API backed by PostgreSQL through PgBouncer, with PostgreSQL
write-ahead-log (WAL) archiving and Prometheus/Grafana monitoring.

> **Current scope:** Compose runs one PostgreSQL primary and archives WAL files
> to a Docker volume. It does not configure a standby database, automatic
> failover, or a tested restore procedure. Do not treat this setup as a complete
> production disaster-recovery plan.

<details open>
<summary><strong>Contents</strong></summary>

- [Architecture and network addresses](#architecture-and-network-addresses)
- [Versions](#versions)
- [Run locally with Docker Compose](#run-locally-with-docker-compose)
- [Access points and metrics](#access-points-and-metrics)
- [REST API](#rest-api)
- [Run and test without Docker](#run-and-test-without-docker)
- [Operations and troubleshooting](#operations-and-troubleshooting)
- [Security and data notes](#security-and-data-notes)

</details>

## Architecture and network addresses

```mermaid
flowchart LR
    Browser[Browser or API client] -->|localhost:8080| App[Spring Boot app]
    App -->|pgbouncer:6432| Pool[PgBouncer]
    Pool -->|postgres-primary:5432| DB[(PostgreSQL primary)]
    DB -->|WAL archive volume| WAL[(wal_archive)]
    Browser -->|localhost:9090| Prom[Prometheus]
    Browser -->|localhost:3000| Grafana[Grafana]
    Prom -->|app:8080/actuator/prometheus| App
    Prom -->|postgres-exporter:9187| Exporter[PostgreSQL exporter]
    Grafana -->|prometheus:9090| Prom
```

Docker Compose gives each service a DNS name on its shared Docker network. Use
that service name **from another container**, not `localhost`:

| Caller | Address to use | Why |
| --- | --- | --- |
| Browser/API client on your machine → app | `http://localhost:8080` | Compose publishes app port 8080 on the host |
| App container → PgBouncer | `pgbouncer:6432` | `localhost` in the app container refers to the app container itself |
| PgBouncer → PostgreSQL | `postgres-primary:5432` | Internal Compose service address |
| Browser on your machine → Prometheus | `http://localhost:9090` | Compose publishes Prometheus port 9090 |
| Browser on your machine → Grafana | `http://localhost:3000` | Compose publishes Grafana port 3000 |
| Grafana container → Prometheus data source | `http://prometheus:9090` | Grafana must reach Prometheus over Docker DNS |
| Prometheus → Spring metrics | `app:8080/actuator/prometheus` | Configured in `Monitoring/prometheus.yml` |
| Prometheus → PostgreSQL exporter | `postgres-exporter:9187` | Configured in `Monitoring/prometheus.yml` |

PostgreSQL itself has no host-published port. PgBouncer publishes host port
6432 for local database clients, but application containers should still use
`pgbouncer:6432`. The `db-network` is internal to Docker.

## Versions

Versions below are those declared in the repository. Some image tags are
floating or unspecified, so their actual versions can change when images are
pulled.

| Component | Declared version |
| --- | --- |
| Java | 21 |
| Spring Boot | 4.1.3 |
| Maven Wrapper | 3.3.4 |
| Maven distribution | 3.10.2 |
| Application build/runtime images | Eclipse Temurin 21 JDK/JRE Alpine |
| PostgreSQL | 17.3 Alpine |
| PgBouncer | 1.24.1-p1 |
| Archive-init image | Alpine 3.21 |
| Prometheus | `latest` (not pinned) |
| Grafana | `latest-distroless-slim` (not pinned) |
| PostgreSQL exporter | Tag unspecified (not pinned) |

## Run locally with Docker Compose

### Prerequisites

- Docker Desktop (Windows/macOS) or Docker Engine (Linux), with Docker Compose
  v2 (`docker compose`).
- Network access to download the container images and Maven dependencies on the
  first build.
- Ports `3000`, `6432`, `8080`, and `9090` available on the host.

### 1. Configure private local settings

Create a `.env` file in the repository root using a local editor. `.env` is
git-ignored; **do not commit it or paste its contents into tickets, screenshots,
or public documentation.** Use unique, strong, private values for each
password.

The following is a template only. Replace every placeholder locally; it
contains no working credentials:

```dotenv
POSTGRES_DB=primaryDB
POSTGRES_USER=app_user
POSTGRES_PASSWORD=<set-a-private-database-password>
POSTGRES_EXPORTER_PASSWORD=<set-a-separate-private-exporter-password>
POSTGRES_REPLICATOR_PASSWORD=<set-a-separate-private-replication-password>

PGBOUNCER_MAX_CLIENT_CONN=100
PGBOUNCER_DEFAULT_POOL_SIZE=20
PGBOUNCER_QUERY_WAIT_TIMEOUT=120
PGBOUNCER_SERVER_LOGIN_RETRY=10

GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=<set-a-unique-private-grafana-password>
```

Set `POSTGRES_DB` explicitly. Although the PostgreSQL container has a
`primaryDB` fallback, the app JDBC URL, PgBouncer, and exporter use the variable
directly and will not all use that fallback consistently. Set the remaining
database and PgBouncer settings explicitly as shown. Do not reuse a password
across database roles or Grafana. The
`GRAFANA_ADMIN_PASSWORD` setting is required by Compose and is deliberately not
stored as a default in the tracked Compose file.

> The SQL bootstrap script creates its exporter and replication roles on the
> first initialization of an empty PostgreSQL data volume. If you change
> initialization credentials later, an existing database volume is not
> automatically recreated or updated.

### 2. Build and start

Run these commands from the repository root:

```sh
docker compose up --build -d
docker compose ps
```

The first build may take a few minutes. Follow startup logs if needed:

```sh
docker compose logs -f app postgres-primary pgbouncer
```

Wait until `postgres-primary` and `pgbouncer` are healthy, then check the app:

- Health: [http://localhost:8080/actuator/health](http://localhost:8080/actuator/health)
- API base path: [http://localhost:8080/api/users](http://localhost:8080/api/users)

The API base path does not implement a collection `GET`; use the email query
parameter described in [REST API](#rest-api).

### 3. Stop or remove

Stop and remove the containers while retaining database and monitoring data:

```sh
docker compose down
```

To also delete PostgreSQL, WAL archive, Prometheus, and Grafana volumes:

```sh
docker compose down -v
```

> **Destructive:** `down -v` permanently deletes the persisted data in those
> Compose volumes. Back up anything needed before running it.

## Access points and metrics

### Application and health

| Purpose | Link |
| --- | --- |
| REST API base | [http://localhost:8080/api/users](http://localhost:8080/api/users) |
| Actuator health | [http://localhost:8080/actuator/health](http://localhost:8080/actuator/health) |
| Liveness probe | [http://localhost:8080/actuator/health/liveness](http://localhost:8080/actuator/health/liveness) |
| Readiness probe | [http://localhost:8080/actuator/health/readiness](http://localhost:8080/actuator/health/readiness) |
| Actuator info | [http://localhost:8080/actuator/info](http://localhost:8080/actuator/info) |
| Spring/Micrometer Prometheus metrics | [http://localhost:8080/actuator/prometheus](http://localhost:8080/actuator/prometheus) |

Only health, info, and Prometheus are exposed by the current Actuator
configuration. Health details are enabled; do not expose this service directly
to an untrusted network without reviewing that setting.

### Prometheus

| View | Link |
| --- | --- |
| Prometheus query/graph | [http://localhost:9090/graph](http://localhost:9090/graph) |
| Scrape targets and their health | [http://localhost:9090/targets](http://localhost:9090/targets) |
| Prometheus alerts | [http://localhost:9090/alerts](http://localhost:9090/alerts) |
| Prometheus health | [http://localhost:9090/-/healthy](http://localhost:9090/-/healthy) |

In the graph page, try these PromQL expressions:

```promql
up
up{job="spring-boot"}
up{job="postgres"}
http_server_requests_seconds_count
```

Prometheus scrapes every 15 seconds. The configured jobs are Prometheus itself,
the Spring Boot app, PostgreSQL exporter, and a PgBouncer exporter target.
**Compose does not currently define a `pgbouncer-exporter` service**, so that
target will be down until an exporter is added and attached to the monitoring
network. The PostgreSQL exporter is the only database exporter currently
defined.

### Grafana

- UI: [http://localhost:3000](http://localhost:3000)
- Dashboards: [http://localhost:3000/dashboards](http://localhost:3000/dashboards)
- Explore: [http://localhost:3000/explore](http://localhost:3000/explore)

Sign in with the private values configured in `.env`; credentials are
intentionally not included in this README. Add a Prometheus data source in
Grafana with the URL **`http://prometheus:9090`** (not `http://localhost:9090`,
because Grafana makes the connection from inside its container). No Grafana
dashboards or data sources are provisioned by this repository, so configure
them in the UI after the first start.

## REST API

The controller is rooted at `/api/users`. The current application exposes two
operations:

| Method | Path | Purpose | Success |
| --- | --- | --- | --- |
| `POST` | `/api/users` | Validate and create a user record | `201 Created`, JSON record |
| `GET` | `/api/users?email={email}` | Find one record by its exact email | `200 OK`, JSON record |

### Create a user

Send JSON with all six required fields: `firstName`, `lastName`, `email`,
`phoneNumber`, `address`, and `city`. An `id` is generated by the database.
Use synthetic values in examples and tests; these fields can contain personal
information.

```sh
curl -i -X POST http://localhost:8080/api/users \
  -H "Content-Type: application/json" \
  -d '{
    "firstName": "Example",
    "lastName": "Person",
    "email": "example@example.invalid",
    "phoneNumber": "0000000000",
    "address": "Example address",
    "city": "Example city"
  }'
```

### Find a user by email

```sh
curl -i --get http://localhost:8080/api/users \
  --data-urlencode "email=example@example.invalid"
```

### Common responses

| HTTP status | Meaning |
| --- | --- |
| `200` | User lookup succeeded |
| `201` | User created |
| `400` | Missing/blank required field, missing email, malformed JSON, or invalid request |
| `404` | No user exists for the requested email |
| `409` | Email already exists or a record conflicts with a database constraint |
| `500` | Unexpected server error |
| `503` | Database request failed or database unavailable |

Errors are JSON objects with an `error` message. The API has no authentication
or authorization configured. Do not expose it publicly or send real personal
data until access control, transport security, and privacy requirements are
addressed.

## Run and test without Docker

For development, install JDK 21 and use the included Maven Wrapper. The local
application still needs a reachable PostgreSQL-compatible PgBouncer endpoint.
When running the app on your host, the default database address is
`localhost:6432`; set `PGBOUNCER_HOST` and `PGBOUNCER_PORT` if your endpoint
differs. Set `POSTGRES_USER`, `POSTGRES_PASSWORD`, and `POSTGRES_DB` in the
process environment or in a private local `.env` file.

On Windows PowerShell:

```powershell
.\mvnw.cmd test
.\mvnw.cmd spring-boot:run
```

On macOS/Linux:

```sh
./mvnw test
./mvnw spring-boot:run
```

The project test suite includes an application context-load test. Run it with
`test` before launching.

## Operations and troubleshooting

<details>
<summary><strong>Compose says a required variable is missing</strong></summary>

Check that `.env` exists in the same directory as `docker-compose.yml` and that
all required names from the configuration template are set. Keep the file
private and do not paste it into logs or issue reports.

</details>

<details>
<summary><strong>The app cannot connect to PostgreSQL</strong></summary>

From inside Compose, the app must use `pgbouncer:6432`; `localhost` points back
to the app container. Check service health and logs:

```sh
docker compose ps
docker compose logs --tail=100 postgres-primary pgbouncer app
```

The database data directory persists in a named volume. PostgreSQL's init
scripts only run when that data directory is first initialized.

</details>

<details>
<summary><strong>A Prometheus target is down</strong></summary>

Check [Prometheus targets](http://localhost:9090/targets) and the related
service logs. The PgBouncer target is expected to be down with the current
Compose file because it has no corresponding exporter service.

</details>

<details>
<summary><strong>Ports are already in use</strong></summary>

Stop the process using the host port or edit the corresponding port mapping in
`docker-compose.yml`. Keep internal service addresses and ports (such as
`pgbouncer:6432`) in sync if you change container ports.

</details>

## Security and data notes

- Keep `.env`, database dumps, and logs containing user data out of version
  control and public reports. The `.env` file is git-ignored.
- Set distinct, strong values for the database, exporter, replication, and
  Grafana credentials. Rotate them if they have been shared.
- Compose publishes the application, PgBouncer, Prometheus, and Grafana ports
  on the host. These services are intended for local development; review
  firewall, authentication, TLS, and network exposure before using them on a
  shared or public host.
- The API currently stores contact and address fields and has no authentication
  or authorization. Use synthetic data for local examples.
- PostgreSQL persistence, WAL archiving, and replication-related setup do not
  by themselves constitute a verified backup, restore, or failover strategy.
  Test recovery procedures and retain independent backups for important data.

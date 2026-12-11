# Docker Task Manager

A full-stack task management application built with React, Node.js, Express, and MySQL.

The project is also being used as a practical learning project for containerization, automated testing, CI/CD, and production deployment practices.

## Tech Stack

- React + Vite
- Node.js
- Express
- MySQL 8.4
- Knex
- Zod
- Docker
- Docker Compose
- Nginx
- Caddy (HTTPS)
- Jest
- Supertest
- GitHub Actions
- AWS (EC2, SSM, IAM OIDC)

## Overview

The application provides a REST API and React interface for managing tasks.

Current functionality:

- Create tasks
- View tasks
- Update tasks
- Mark tasks as completed
- Delete tasks
- Clear error messages in the UI when a request fails or the API is unreachable

The application follows a traditional client-server architecture:

```text
React (served by Nginx)
  |
  | HTTP / REST API  (/api is proxied by Nginx)
  v
Node.js + Express
  |
  | SQL
  v
MySQL
```

The application itself is intentionally simple so that the focus can remain on the engineering and infrastructure surrounding it.

## Quick Start

Requires Docker with Docker Compose.

```bash
cp .env.sample .env   # then set DB_PASSWORD
docker compose up -d --build
```

Open http://localhost:5173. Database migrations run automatically on startup.

Stop the stack with `docker compose down` (add `-v` to also delete the database volume).

## API

| Method | Endpoint         | Description                                  |
|--------|------------------|----------------------------------------------|
| GET    | `/api/tasks`     | Get all tasks                                |
| POST   | `/api/tasks`     | Create a task (`title`, optional `description`) |
| PATCH  | `/api/tasks/:id` | Partially update a task                      |
| DELETE | `/api/tasks/:id` | Delete a task                                |
| GET    | `/api/health`    | API health check                             |

`PATCH` only changes the fields that are sent (`title`, `description`, `completed`); at least one is required. Sending `"description": null` clears the description.

### Validation and errors

Request bodies and task IDs are validated with Zod before any database access:

- `title`: required on create, 1–255 characters
- `description`: optional, up to 5000 characters
- `completed`: must be a boolean
- `id`: must be a positive integer

Invalid input returns `400` with a single readable message, for example `{ "error": "Title is required" }`. Unknown tasks return `404`. Unexpected failures return `500` with a generic message; stack traces and database errors are logged on the server, never sent to the client.

### Security

- Parameterized SQL queries for all database access
- HTTP security headers via `helmet`
- No CORS: the browser only talks to Nginx, which serves the app and proxies `/api` from the same origin
- The API container runs as the non-root `node` user
- `.env` files are excluded from Git and from Docker images
- In production, HTTPS everywhere (HTTP redirects to HTTPS, HSTS header) and the API connects to MySQL as a non-root user
- The API refuses to start if a required setting is missing or invalid

## Database

MySQL is used as the application's relational database.

Database schema changes are managed using Knex migrations rather than manually modifying the database schema.

The project also uses a separate test database for integration testing.

## Testing

The backend is tested using Jest and Supertest.

The current test suite covers:

- API health check
- Fetching, creating, updating, and deleting tasks
- Partial updates (only sent fields change, clearing a description, empty updates rejected)
- Input validation for titles, descriptions, `completed`, and task IDs
- `404` handling for nonexistent tasks
- Generic error responses when the database fails
- Unit tests for the Zod validation schemas
- Unit tests for the startup configuration check

The integration tests run against a real MySQL database rather than mocked database calls.

Before each test, the task table is cleared to keep tests isolated from one another.

### Running tests locally

Tests read their connection from `server/.env.test` (same keys as `.env.sample`, with `DB_NAME=task_manager_test` and `DB_PORT=3307` to reuse the development MySQL container). With the dev stack running:

```bash
docker compose exec mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "CREATE DATABASE IF NOT EXISTS task_manager_test"'
cd server
npm run migrate:test
npm test
```

### Production smoke test

`deploy/smoke-test.sh` builds both images and starts the real production stack (`compose.production.yml`) with `DOMAIN=localhost`, so Caddy serves HTTPS with its own local certificate. It then checks:

- The React app and `/api/health` over HTTPS, and the HSTS header
- That HTTP redirects to HTTPS
- Creating a task through the API as the non-root database user
- A backup, then a restore that brings back a deleted task
- That the API exits with a clear error when its settings are missing

It needs Docker and free ports 80 and 443, and cleans up its containers and volumes when it finishes:

```bash
deploy/smoke-test.sh
```

## Docker

The application is fully containerized for development and production-style deployment.

The stack consists of:

```text
Nginx Container (React build)
       |
       v
Express Container  <-- one-shot Migrate Container (runs first)
       |
       v
MySQL Container
       |
       v
Persistent Docker Volume
```

Docker is used to provide:

- Dockerfiles and image creation
- Container lifecycle management
- Port mapping
- Container networking
- Environment variables
- Docker volumes
- Docker Compose
- Health checks and startup ordering
- Production containerization
- Multi-stage builds

### Frontend Container

The frontend uses a multi-stage Docker build.

The first stage:

- Installs Node.js dependencies
- Builds the React application with Vite

The final stage uses Nginx to serve the generated static files and proxy `/api/` requests to the Express container. Unknown paths fall back to `index.html`, and the proxy gives up after 5 seconds if the API is down so the UI can show an error quickly.

This keeps the production frontend image separate from the Node/Vite development environment.

### Backend Container

The backend uses a production-oriented Node.js image.

Development dependencies are omitted from the production installation, and the server runs as a non-root user.

The API listens on `PORT` (default `5003`).

The image includes a health check against `/api/health`, and the Nginx container only starts once the API reports healthy, so the first request after startup doesn't hit a `502`.

Database migrations are not executed automatically when the API server starts.

### Database Container

MySQL runs in its own container and stores database files in a persistent Docker volume.

A `mysqladmin ping` health check makes dependent services wait until MySQL is ready.

The production-style Compose configuration does not expose MySQL directly to the host.

## Docker Compose

The project uses separate Compose configurations for development and production-style deployment.

Both use the same startup order: MySQL becomes healthy, the `migrate` container applies pending migrations and exits, the API starts and becomes healthy, then Nginx starts.

### Development (`compose.yml`)

Builds images from the local source and exposes the services needed for local development:

- App (Nginx serving the React build, proxying `/api`): http://localhost:5173
- API: http://localhost:5003
- MySQL: `localhost:3307`

To work on the frontend with hot reload instead, run `npm run dev` in `client/`; the Vite dev server proxies `/api` to the API on port 5003.

### Production (`compose.production.yml`)

```text
        Internet (80 / 443)
                |
                v
         ┌──────────────┐
         │    Caddy     │  HTTPS, certificates, HTTP -> HTTPS
         └──────┬───────┘
                |
                v
         ┌──────────────┐
         │    Nginx     │
         │ React build  │
         └──────┬───────┘
                |
                v
         ┌──────────────┐
         │   Express    │
         │    API       │
         └──────┬───────┘
                |
                v
         ┌──────────────┐        ┌──────────────┐
         │    MySQL     │ <───── │    Backup    │
         └──────┬───────┘        └──────┬───────┘
                |                       |
                v                       v
         Persistent Volume       Backups Volume
```

Uses prebuilt images from GitHub Container Registry, selected by `IMAGE_TAG` (a commit SHA). Only Caddy is published, on ports 80 and 443; Nginx, the API and MySQL are reachable only inside the Compose network.

Production database migrations run through a dedicated one-shot migration container before the API server starts.

This keeps schema changes separate from application startup.

Every long-running service restarts automatically (`restart: unless-stopped`), so the stack comes back after a crash or an instance reboot.

#### HTTPS and domain

Caddy serves the app on `DOMAIN`, gets a free Let's Encrypt certificate on first start and renews it automatically. HTTP requests are redirected to HTTPS, and responses carry a `Strict-Transport-Security` header. Certificates are kept in the `caddy_data` volume. The configuration is in `deploy/Caddyfile`.

#### Backups

The `backup` service runs `deploy/backup/backup.sh`, which dumps the database with `mysqldump` every `BACKUP_INTERVAL_SECONDS` (default: daily) into the `mysql_backups` volume as gzipped SQL files, and deletes dumps older than `BACKUP_RETENTION_DAYS` (default: 7). A failed dump is logged and retried on the next run, and never replaces a good file.

Take a backup now, list backups, or restore one (the restore replaces the current data):

```bash
docker compose -f compose.production.yml exec -e BACKUP_RUN_ONCE=1 backup /scripts/backup.sh
docker compose -f compose.production.yml exec backup ls -lh /backups
docker compose -f compose.production.yml exec backup /scripts/restore.sh latest
```

`restore.sh` also takes a file name from the list instead of `latest`.

The backups live on the same server as the database, so they protect against mistakes and bad migrations, not against losing the instance. Copying them off the server (for example to S3) is listed in the roadmap.

## Configuration

Environment-specific configuration is handled through environment variables.

For local development, copy `.env.sample` to `.env`:

```env
DB_HOST=
DB_USER=
DB_PASSWORD=
DB_NAME=
DB_PORT=
```

Inside Compose, `DB_HOST` and `DB_PORT` are set to the `mysql` service automatically.

For production, copy `.env.production.sample` to `.env` on the server, next to `compose.production.yml`, and fill in every value:

| Variable | Purpose |
|----------|---------|
| `DOMAIN` | Public domain for the app; Caddy gets its HTTPS certificate |
| `ACME_EMAIL` | Email for Let's Encrypt certificate notices |
| `DB_NAME` | Database name |
| `DB_USER`, `DB_PASSWORD` | Non-root MySQL account the app uses, created on first start |
| `DB_ROOT_PASSWORD` | MySQL root password, used only for health checks and backups |
| `BACKUP_INTERVAL_SECONDS` | How often to back up (default `86400`, daily) |
| `BACKUP_RETENTION_DAYS` | How many days of backups to keep (default `7`) |
| `IMAGE_TAG` | Image version; set by the Deploy workflow |

Compose refuses to start if a required value is missing, and the API checks its own settings at startup and exits with a list of what's wrong.

MySQL only creates `DB_USER` when its data volume is first initialised. If you reuse an old `mysql_data` volume where the app connected as `root`, create the user by hand or start from a fresh volume and restore a backup.

Sensitive configuration is excluded from version control through `.gitignore` and from Docker images through `.dockerignore`. On the server, keep `.env` readable only by its owner (`chmod 600 .env`).

## CI/CD

GitHub Actions runs three chained workflows:

```text
CI  ──(success)──>  Publish Docker Images  ──(success)──>  Deploy
```

### CI (`ci.yml`)

Runs on pushes to `main` and pull requests targeting `main`, with three jobs:

**Server**

1. Starts a MySQL service
2. Installs dependencies using `npm ci`
3. Runs database migrations
4. Runs the test suite

**Client**

1. Installs dependencies using `npm ci`
2. Lints the code with ESLint
3. Builds the production bundle with Vite

**Production stack**

1. Lints the deployment shell scripts with ShellCheck
2. Validates `compose.production.yml`
3. Runs the production smoke test (HTTPS, API, redirect, backup and restore)

This ensures that changes are tested in a clean CI environment before being considered ready.

### Publish (`publish.yml`)

After CI succeeds on `main`, builds the server and client images and pushes them to GitHub Container Registry, tagged with both `latest` and the commit SHA.

### Deploy (`deploy.yml`)

After publishing succeeds, authenticates to AWS with GitHub OIDC (no stored AWS keys) and uses AWS Systems Manager (SSM) on EC2 instances tagged `Deployment=docker-task-manager` to copy `compose.production.yml` and `deploy/` from the deployed commit onto the instance, then run `docker compose pull` and `up -d` with the new `IMAGE_TAG`. The instance keeps its own `.env`. The workflow waits for the SSM command result and fails if the deployment fails.

> The Deploy workflow is currently **disabled** in GitHub Actions because the EC2 instance has been shut down to save costs.

## Production Deployment

The production stack contains:

- Caddy terminating HTTPS for the app's domain
- Nginx serving the built React application
- Express API
- MySQL
- Dedicated database migration job
- Scheduled database backups
- Persistent MySQL, backup and certificate storage

The stack has been deployed to AWS EC2 through the automated pipeline above. The EC2 instance has since been removed to save costs.

### Bringing it back up on AWS

1. Launch an EC2 instance with Docker and the Compose plugin, the SSM agent, an instance role that allows SSM, and the tag `Deployment=docker-task-manager`.
2. Open ports 80 and 443 in its security group (port 80 is needed for the certificate check and the HTTPS redirect).
3. Point the domain's DNS A record at the instance's public IP (an Elastic IP keeps it stable across restarts).
4. Create `/home/ec2-user/docker-task-manager/.env` from `.env.production.sample`.
5. Enable the Deploy workflow in GitHub Actions and push to `main`, or re-run the latest Deploy.

## Roadmap

### Application
- [x] React + Vite frontend
- [x] Express REST API
- [x] MySQL integration
- [x] Task CRUD operations
- [x] API health check
- [x] Input validation
- [x] Partial task updates
- [x] UI error handling

### Database
- [x] Knex migration tooling
- [x] Tasks database migration
- [x] Separate test database
- [x] Persistent MySQL volume
- [x] Environment-based database configuration

### Docker
- [x] Dockerize backend
- [x] Dockerize frontend
- [x] Dockerize MySQL
- [x] Docker Compose development environment
- [x] Container networking
- [x] Environment variables
- [x] Persistent Docker volumes
- [x] Production Docker configuration
- [x] Production backend image
- [x] Production frontend image
- [x] Multi-stage frontend build
- [x] Production database migration container
- [x] Development database migration container
- [x] MySQL health check
- [x] API health check and startup ordering
- [x] Non-root API container

### Security
- [x] Parameterized SQL queries
- [x] HTTP security headers
- [x] Generic error responses
- [x] Same-origin API (no CORS)
- [x] HTTPS with automatic certificates
- [x] Non-root database user in production
- [x] Startup configuration check

### Testing
- [x] Jest test setup
- [x] Supertest API testing
- [x] Automated API tests
- [x] Integration tests against MySQL
- [x] Test database isolation
- [x] Validation unit tests
- [x] Error handling tests
- [x] Startup configuration tests

### CI/CD
- [x] GitHub repository
- [x] GitHub Actions CI pipeline
- [x] Automated database migrations in CI
- [x] Automated integration tests in CI
- [x] Client lint and build in CI
- [x] Publish images to GitHub Container Registry
- [x] Commit SHA image tags
- [x] Continuous deployment via AWS SSM (currently disabled)
- [x] Production stack smoke test in CI

### Cloud Deployment
- [x] Create AWS infrastructure
- [x] Create EC2 instance
- [x] Configure security groups
- [x] Install Docker on EC2
- [x] Deploy production Compose stack to AWS
- [x] Add deployment automation
- [x] Configure production environment variables
- [x] Configure domain name
- [x] Configure HTTPS
- [x] Configure production backups
- [ ] Copy backups off the server (S3)

## Project Goals

The main goal of this project is to gain practical experience taking a full-stack application from local development to a containerized and automated deployment workflow.

The project focuses on:

- Full-stack application development
- REST API design
- Relational database integration
- Database migrations
- Integration testing
- Docker and container networking
- Persistent data storage
- Production containerization
- CI/CD automation
- Cloud deployment
- Production-oriented operational practices

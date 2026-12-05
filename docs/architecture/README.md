# CardDemo architecture

This repository holds two implementations of CardDemo side by side:

| Path | What it is | Runs on |
|------|------------|---------|
| [`app/`](../../app) | The original CardDemo: COBOL, CICS (BMS maps), VSAM, JCL, with optional DB2, IMS and MQ modules. Same as the upstream [aws-samples/aws-mainframe-modernization-carddemo](https://github.com/aws-samples/aws-mainframe-modernization-carddemo). | IBM z/OS (or an emulator) |
| [`modern/`](../../modern) | A Java 21 rewrite: a 22-module Maven reactor built on Spring Boot 3.3, Spring Batch, JPA and Flyway over PostgreSQL 16, a React SPA in `modern/frontend`, and Terraform for AWS in `modern/deploy`. | JVM / Docker, AWS ECS Fargate |

The modern system re-implements every online transaction and batch job of `app/`. The COBOL sources stay in the repo as the behavioral reference: the parity tests compare the Java jobs against outputs of the COBOL programs, and the data migration jobs move data between the VSAM files and PostgreSQL in both directions.

Diagram sources are Mermaid files (`.mmd`) in [`diagrams/`](diagrams) next to their rendered `.svg` and `.png`. To re-render after editing a source:

```sh
npx -p @mermaid-js/mermaid-cli mmdc -i docs/architecture/diagrams/<name>.mmd -o docs/architecture/diagrams/<name>.svg
npx -p @mermaid-js/mermaid-cli mmdc -i docs/architecture/diagrams/<name>.mmd -o docs/architecture/diagrams/<name>.png -s 2 -b white
```

## 1. How the modern system relates to the COBOL application

![Legacy and modern CardDemo](diagrams/system-context.svg)

Source: [`diagrams/system-context.mmd`](diagrams/system-context.mmd)

- **Screens.** Each BMS map / CICS transaction (for example `COSGN00` sign-on, `COACTVW` account view, `COTRN02` add transaction) becomes a REST endpoint under `/api/v1/screens/<program>` in the OpenAPI contract [`modern/carddemo-contracts/src/main/resources/openapi/openapi.yaml`](../../modern/carddemo-contracts/src/main/resources/openapi/openapi.yaml), and a page of the React SPA. PF-key semantics (PF3 back, PF7/PF8 paging, and so on) are kept in the request and response DTOs.
- **Batch.** Each JCL job becomes a Spring Batch job with the same name (`POSTTRAN`, `TRANBKP`, `COMBTRAN`, `DALYREJS`, `CBPAUP0J`, ...). VSAM files become PostgreSQL tables (schema in the Flyway migrations under each module's `src/main/resources/db/migration`), and GDG datasets are stored through the `GenerationStore` port (filesystem implementation).
- **Records.** `carddemo-copybook` encodes and decodes the fixed-width EBCDIC records described by the copybooks in `app/cpy`, so files can be exchanged with the mainframe unchanged.
- **Data migration.** `carddemo-datamigration` provides the `VSAM_TO_RELATIONAL` load used at cutover and the `RELATIONAL_TO_VSAM` unload kept as the rollback path. The cutover runbook and scripts are in [`modern/tools/cutover`](../../modern/tools/cutover).
- **MQ.** The MQ-based optional features (authorization requests, account inquiry) use the `MessageChannelPort`, backed by Amazon SQS in AWS and LocalStack locally.
- **Parity.** `carddemo-parity` runs the Java jobs against golden-master outputs captured from the COBOL programs (compiled with GnuCOBOL; see the READMEs under `modern/carddemo-parity/src/test/resources/golden/`) and compares them record by record. The `Modern CI` workflow runs these checks.

Background and the original plan: [`docs/MIGRATION_PLAN_JAVA21.md`](../MIGRATION_PLAN_JAVA21.md) (written before the code; its diagrams show the plan, not the result). Workstream history and final integration: [`modern/MIGRATION_PROGRESS.md`](../../modern/MIGRATION_PROGRESS.md), [`modern/docs/PHASE5_REPORT.md`](../../modern/docs/PHASE5_REPORT.md). Decisions: [`modern/docs/adr/`](../../modern/docs/adr).

## 2. Modules of the Java 21 system

![Maven modules and dependencies](diagrams/module-layers.svg)

Source: [`diagrams/module-layers.mmd`](diagrams/module-layers.mmd). Arrows are Maven dependencies (`modern/*/pom.xml`).

| Layer | Modules | Role |
|-------|---------|------|
| Contracts | `carddemo-contracts` | Port interfaces (`MessageChannelPort`, `GenerationStore`, `BusinessClock`, `RecordCodec`, `ReportJobLauncherPort`, `MaintenanceModePort`, `UserCredentialService`, ...) and the OpenAPI contract the SPA's API client is generated from. |
| Core | `carddemo-domain`, `carddemo-copybook`, `carddemo-platform`, `security` | JPA entities and repositories; EBCDIC record codecs; adapters for the ports (SQS or in-memory messaging, filesystem GDG store, clock, wait); security headers and audit hardening. |
| Online | `carddemo-online-common`, `-auth`, `-account`, `-card`, `-transaction`, `-useradmin` | One module per group of CICS transactions. `online-auth` owns sign-on, menus and the Spring Security filter chain (session cookie, CSRF, roles for regular and admin users). |
| Extensions | `carddemo-ext-authorization`, `-trantype`, `-mqinquiry` | The upstream optional features (IMS/DB2/MQ authorizations, DB2 transaction types, MQ account inquiry), switched on with `carddemo.extensions.<name>.enabled`. |
| Batch | `carddemo-batch-posting`, `-interest`, `-reports`, `-datalifecycle`, `-orchestration`, `carddemo-datamigration` | Spring Batch jobs for the JCL; `batch-orchestration` adds cron triggers, CICS file open/close (maintenance mode), CSD definitions and S3 file transfer. |
| Assembly | `carddemo-app`, `carddemo-parity` | `carddemo-app` is the single Spring Boot application (`com.carddemo.app.CardDemoApplication`) that scans every module, owns the profiles (`local`, `test`, `aws`, `aws-sm`, `tls`) and is the Docker image. `carddemo-parity` holds the COBOL parity tests. |

## 3. Runtime view

![Runtime topology](diagrams/runtime-topology.svg)

Source: [`diagrams/runtime-topology.mmd`](diagrams/runtime-topology.mmd)

- The SPA (React 18, TypeScript, Vite; [`modern/frontend/README.md`](../../modern/frontend/README.md)) calls the API with a session cookie and CSRF token. In development Vite serves it on port 5173 and proxies `/api` to `CARDDEMO_API` (a Prism mock of the OpenAPI contract on 4010, or the app on 8080).
- The same JAR runs as the web application or, with `--spring.batch.job.enabled=true`, as a one-shot batch run of a single job (`modern/tools/cutover/run-job.sh`, or the ECS batch task in AWS). Inside the web app, scheduler triggers start the daily, weekly and monthly job chains and the report screen submits report jobs, whose status is read from `/api/v1/jobs/{executionId}`.
- Messaging defaults to an in-process channel; the `local` and `aws` profiles switch it to SQS.

### Running it locally

From `modern/` (needs Docker; no AWS account or real credentials):

```sh
docker compose up --build        # PostgreSQL 16 :5432, LocalStack SQS :4566, app :8080
```

The compose file sets local-only database settings and the `local` profile; Flyway creates the schema and loads the sample data on start. To work on the UI only, run the SPA against the Prism mock (see the frontend README). Build and test commands are in [Build and test](#5-build-and-test).

## 4. AWS deployment

![AWS deployment](diagrams/aws-deployment.svg)

Source: [`diagrams/aws-deployment.mmd`](diagrams/aws-deployment.mmd). Details and variables: [`modern/deploy/README.md`](../../modern/deploy/README.md).

The Terraform in `modern/deploy/terraform` deploys into an existing VPC: an HTTPS Application Load Balancer in front of an ECS Fargate service running the app image, an ECS task definition for batch runs, RDS PostgreSQL 16 (TLS `verify-full`, password generated and kept by RDS in Secrets Manager), SQS queues with dead-letter queues (`report-requests`, `auth-requests`, `auth-responses`), an S3 bucket for GDG generations (the app does not use it yet: GDG generations are always written by the filesystem `GenerationStore`; see `carddemo.gdg.type` below) and an S3 archive bucket that transitions to Glacier, one KMS key for data at rest, and CloudWatch Logs. The repository validates this Terraform offline only; it has not been applied to an AWS account.

Known gap: the Terraform sets `CARDDEMO_GDG_TYPE=s3` and `CARDDEMO_GDG_BUCKET`, and `application.yml` maps them to `carddemo.gdg.type` / `carddemo.gdg.bucket`, but no code reads those properties and `FileSystemGenerationStore` is the only `GenerationStore` implementation, so on ECS GDG files would land on the task's ephemeral disk.

## 5. Build and test

| What | Command | Where |
|------|---------|-------|
| Java build, unit, integration and parity tests | `mvn -B verify` (Java 21) | `modern/` |
| SPA tests and build | `npm ci && npm test && npm run build` (Node 20+) | `modern/frontend/` |
| Container image | `docker build -t carddemo-app:local .` | `modern/` |
| Terraform check | `terraform init -backend=false && terraform validate` | `modern/deploy/terraform/` |

CI: [`.github/workflows/modern-ci.yml`](../../.github/workflows/modern-ci.yml) (build, tests, parity, image), `modern-security.yml` (dependency and secret scanning) and `modern-perf.yml` (manual performance run).

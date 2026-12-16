# AGENT.md — Local Data Platform (DuckDB / dbt / Python)

## 1. Agent Role & Spec-Kit Workflow
- **Context**: Local-first analytical data platform using Python for ingestion, DuckDB as the embedded OLAP engine, and dbt (`dbt-duckdb`) for transformations.
- **Spec-Kit Integration**: Map all data models, grain definitions, and SLAs to the active Spec-Kit `data-model.md` before modifying SQL or Python pipelines.
- **Git & Governance (STRICT)**:
  - **NEVER** commit directly to `main` or commit large binary `.duckdb` / `.parquet` data files to Git.
  - **Mandatory Review Flag**: Changes to `/tests/**`, `schema.yml` data tests, or `.github/workflows/**` require mandatory human review.

## 2. Build & Deploy
- **Environment Setup**: `uv sync`
- **Ingest (Extract/Load)**: `uv run python pipelines/ingest.py` (writes partitioned Parquet to `./data/raw/`).
- **Transform (Build Models)**: `uv run dbt build --profiles-dir .` (runs seeds, models, snapshots, and tests against local DuckDB).
- **Deploy**: Scheduled local execution (cron / systemd / local orchestrator) or CI artifact build exporting curated Parquet/DuckDB read-only views for downstream consumption.

## 3. Quality Sensors (Run Before Concluding Any Task)
Run these checks via CLI and resolve all issues:
- **Python Type Check & Linter**: `uv run mypy --strict pipelines/` and `uv run ruff check pipelines/`
- **SQL Linter & Style**: `uv run sqlfluff lint models/ --dialect duckdb`
- **Bug & Anti-Pattern Detection**: `uv run sqlfluff lint --rules all models/` (catches `SELECT *`, ambiguous joins, unused CTEs) + `ruff check --select B,PD` (Pandas/data bugs).
- **Security Vulnerabilities (Dependencies)**: `uv run pip-audit`
- **Security Bugs (SAST)**: `uv run bandit -r pipelines/` (scans for unsafe `pickle`, `eval`, hardcoded credentials, or path traversal in file ingestion).
- **Data-Driven Tests**:
  - `uv run dbt test` (schema tests: `unique`, `not_null`, `accepted_values`, `relationships`, plus `dbt_expectations` row-count/distribution checks).
  - `uv run pytest tests/` (data-driven Python tests feeding synthetic edge-case DataFrames/Parquet files—nulls, schema drift, duplicates—into ingestion & transformation logic).

## 4. Platform & Architecture Best Practices
- **Medallion Architecture**: Structure dbt models strictly as `staging` (1:1 source cleanup/typing) -> `intermediate` (joins/business logic) -> `marts` (dimensional facts/dims).
- **DuckDB Performance**:
  - Query Parquet files directly using `read_parquet()` with Hive partitioning (`year=/month=`) for predicate pushdown.
  - Avoid `SELECT *`; project only required columns to leverage DuckDB's columnar storage.
  - Set explicit `memory_limit` and `threads` in `profiles.yml` to prevent local OOM crashes.
- **Security**:
  - Store API keys/credentials in `.env` (gitignored) or OS keyring—never in `profiles.yml` or SQL macros.
  - Sanitize external file paths and mask/hash PII in staging models.

## 5. Build Pipeline (`.github/workflows/data-ci.yml`)
1. Trigger on PR to `main`.
2. Run `ruff`, `mypy`, `sqlfluff lint`, `bandit`, and `pip-audit`.
3. Execute `pytest` with synthetic fixture data and `dbt build --target ci` on an ephemeral DuckDB instance.
4. Enforce Branch Protection (no push to `main`) and `CODEOWNERS` review on `/tests/`, `**/schema.yml`, and `.github/`.

## 6. LLM Code Review Mode (Read-Only)
When invoked for a review, **DO NOT modify any files**. Output a structured Markdown report evaluating:
1. Grain integrity, idempotency of ingestion/incremental models, and schema drift resilience.
2. DuckDB query efficiency (partition pruning, columnar projection, memory footprint).
3. Data quality test coverage (`unique`, `not_null`, edge-case fixtures).
4. Credential hygiene and PII handling.

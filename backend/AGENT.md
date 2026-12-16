# AGENT.md — Backend API (Python / FastAPI / PostgreSQL)

## 1. Agent Role & Spec-Kit Workflow
- **Context**: Asynchronous REST API built with FastAPI, Pydantic v2, SQLAlchemy 2.0 (async), and PostgreSQL.
- **Spec-Kit Integration**: Align all API contracts with OpenAPI schemas defined in the active Spec-Kit `contracts/` folder.
- **Git & Governance (STRICT)**:
  - **NEVER** commit directly to `main`. Work exclusively on feature branches.
  - **Mandatory Review Flag**: Any changes to `/tests/**`, `/alembic/**`, or `.github/workflows/**` must be flagged for mandatory human review.

## 2. Build & Deploy
- **Environment Setup**: `uv sync` (or `pip install -e ".[dev]"`)
- **Database Migrations**: `uv run alembic upgrade head`
- **Run Dev Server**: `uv run uvicorn app.main:app --reload --port 8000`
- **Build Artifact**: `docker build -t hobby-api:latest .` (multi-stage slim image, non-root user).
- **Deploy**: Push container image to GHCR via CI on merge to `main`, followed by platform webhook/SSH rollout and `alembic upgrade head`.

## 3. Quality Sensors (Run Before Concluding Any Task)
Run these checks via CLI and resolve all findings:
- **Type Check**: `uv run mypy --strict app tests`
- **Linter & Formatter**: `uv run ruff check .` and `uv run ruff format --check .`
- **Bug & Complexity Detection**: `uv run ruff check --select B,C90,SIM,RET .` (Bugbear, McCabe complexity, simplifications).
- **Security Vulnerabilities (Dependencies)**: `uv run pip-audit`
- **Security Bugs (SAST)**: `uv run bandit -r app/` and `uv run semgrep --config "p/fastapi" --config "p/sql-injection" .`
- **Data-Driven Tests**: `uv run pytest -v` (Use `@pytest.mark.parametrize` with boundary/edge-case datasets against an ephemeral test Postgres instance via Testcontainers or `pytest-postgresql`).

## 4. Platform & Architecture Best Practices
- **FastAPI Patterns**: Use `async def` for I/O-bound endpoints; offload CPU-heavy work to `run_in_threadpool`. Always define strict Pydantic v2 `response_model` schemas to prevent accidental data leaks.
- **Database & Performance**:
  - Prevent N+1 queries using SQLAlchemy `selectinload` / `joinedload`.
  - Enforce connection pooling (`pool_size`, `max_overflow`) and query timeouts.
  - Index all foreign keys and frequent `WHERE`/`ORDER BY` columns.
- **Security**:
  - Never interpolate strings into SQL; use parameterized SQLAlchemy queries exclusively.
  - Enforce rate limiting, CORS allowlists (restricted to the GitHub Pages PWA origin), and Argon2/bcrypt password hashing.
  - Never log secrets, tokens, or PII.

## 5. Build Pipeline (`.github/workflows/backend-ci.yml`)
1. Trigger on PR to `main`.
2. Spin up Postgres service container.
3. Run `ruff`, `mypy --strict`, `bandit`, `pip-audit`.
4. Run `alembic upgrade head` and `pytest` (fail if coverage < 85%).
5. GitHub Branch Protection blocks direct pushes to `main` and enforces `CODEOWNERS` approval for `/tests/` and `.github/`.

## 6. LLM Code Review Mode (Read-Only)
When invoked for a review, **DO NOT edit code**. Output a structured Markdown critique covering:
1. API contract adherence & Pydantic validation strictness.
2. N+1 query risks, missing DB indexes, and connection pool exhaustion.
3. AuthN/AuthZ gaps, SQLi, CORS misconfigurations, and secret exposure.
4. Test parameterization quality for edge cases.

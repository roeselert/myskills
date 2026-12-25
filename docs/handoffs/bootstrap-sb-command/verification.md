# Bootstrap Spring Boot Command — Verification Report

- **Feature slug:** `bootstrap-sb-command`
- **Date:** 2026-12-25
- **Design:** `docs/handoffs/bootstrap-sb-command/design.md`
- **Overall status:** PASS — testing passed and reviewer approved

## Implementation summary

Added a project-local OpenCode slash command `/bootstrap-sb` backed by a deterministic Bash helper script:

- `.opencode/commands/bootstrap-sb.md` — entry point (`agent: build`) that accepts optional positional `name` and `packageName`, asks for any missing values without deriving `packageName`, validates inputs, handles Kafka opt-in (default No) via prompt or `--kafka`/`--no-kafka`, invokes the helper script once with single-quoted arguments, and reports failures without claiming success.
- `.opencode/scripts/bootstrap-sb.sh` — Bash 3.2-compatible helper that validates CLI inputs and target availability, sends a fixed form-encoded POST request to `https://start.spring.io/starter.tgz` with strict HTTPS/TLS flags (`--proto '=https'`, `--proto-redir '=https'`, `--tlsv1.2`, `-f`), downloads to a private temp directory, extracts into a `$PWD/.bootstrap-sb.*` staging directory, verifies the expected `<name>/` directory, publishes atomically with `mv`, and cleans up via guarded EXIT/INT/TERM traps. Exit codes: 0 success/help, 2 usage/validation, 3 target exists, 4 download failure/empty archive, 5 extraction/missing root directory.

BCE split preserved: markdown command as boundary, shell script as control, validated in-memory request values as the only entity-like state (no persistence).

### Changed production files

- `.opencode/commands/bootstrap-sb.md` (new)
- `.opencode/scripts/bootstrap-sb.sh` (new)

### Tests added (tester-owned)

- `tests/bootstrap-sb/bootstrap_sb_test.sh` (new)
- `tests/bootstrap-sb/stubs/curl` (new)
- `tests/bootstrap-sb/stubs/tar` (new)

No existing tracked files were modified. Unrelated work was not touched.

## Tests and checks

| Command | Result |
| --- | --- |
| `bash -n .opencode/scripts/bootstrap-sb.sh tests/bootstrap-sb/bootstrap_sb_test.sh tests/bootstrap-sb/stubs/curl tests/bootstrap-sb/stubs/tar` | PASS |
| `bash tests/bootstrap-sb/bootstrap_sb_test.sh` (repo root) | PASS — 18 passed, 0 failed, exit 0 |
| `bash tests/bootstrap-sb/bootstrap_sb_test.sh` from `/tmp/opencode` (absolute script path) | PASS — path independence verified, exit 0 |
| `git diff --check` (plus per-file new-file whitespace check) | PASS — no whitespace errors |
| Static forbidden-construct scan (`mapfile`, `declare -A`, `mv -T`, `readlink -f`) | PASS — none found |
| `shellcheck` | Not run — unavailable in environment (optional per design) |

### Test coverage summary

Tests are offline, use PATH-injected `curl`/`tar` stubs, run in isolated temp working directories, and clean up with traps. Covered scenarios: command static contract (frontmatter, `$ARGUMENTS`, script reference, no direct curl/tar or dependency IDs), help, all validation negatives, existing targets (directory, file, symlink, broken symlink), request argv/fields/dependency lists with and without Kafka, URL encoding, download failures, extraction failures, missing expected root, TERM interruption cleanup, retry after failure, unrelated-file preservation, nested working-directory operation, success output, and regression checks on existing scripts/commands/agents/config.

## Functional requirements

| Requirement | Status | Evidence |
| --- | --- | --- |
| FR-1 Slash command entry point and delegation | PASS | T-CMD-1, T-CMD-3; reviewer inspection of `.opencode/commands/bootstrap-sb.md` frontmatter, `$ARGUMENTS`, script delegation, and absence of direct `curl`/`tar`. |
| FR-2 Parameter acquisition for `name` and `packageName` | PASS | T-CMD-2, T-VALIDATION-NEG, T-SUCCESS-OUTPUT; command instructions verified statically; interactive prompt walkthrough remains manual per design. |
| FR-3 Optional Kafka selection | PASS | T-CMD-2, T-REQUEST-DEFAULT, T-REQUEST-KAFKA, T-VALIDATION-NEG; script default exclusion and `--kafka`/`--no-kafka` handling verified. |
| FR-4 Spring Initializr request contract | PASS | T-REQUEST-DEFAULT, T-REQUEST-KAFKA, T-REQUEST-ENCODING; stub argv asserts endpoint, nine form fields, dependency lists, `--data-urlencode`, TLS/HTTPS flags, and `-f`. |
| FR-5 Input validation and target preflight | PASS | T-VALIDATION-NEG, T-PREFLIGHT-EXISTS; exit 2/3 codes, stderr prefix, no curl invocation, and untouched existing targets verified. |
| FR-6 Download, extraction, atomic publish, cleanup | PASS | T-REQUEST-DEFAULT, T-DOWNLOAD-FAIL, T-EXTRACT-FAIL, T-CLEANUP-INTERRUPT, T-UNRELATED-FILES, T-FOLLOWUP-SUCCESS. |
| FR-7 Script CLI, help, messages, exit codes | PASS | T-HELP, T-SUCCESS-OUTPUT, validation/download/extraction failure tests; exit codes 0/2/3/4/5 and stdout/stderr contracts verified. |

## Non-functional requirements

| Requirement | Status | Evidence |
| --- | --- | --- |
| NFR-1 Security — injection, path traversal, transport safety | PASS | T-VALIDATION-NEG (malicious/invalid payloads rejected before stubs), T-REQUEST-DEFAULT/T-REQUEST-ENCODING argv assertions, T-CMD-3; fixed endpoint, `--data-urlencode`, strict HTTPS/TLS flags, regex validation, private `mktemp -d`. |
| NFR-2 Reliability and idempotency of failure handling | PASS | T-PREFLIGHT-EXISTS, T-DOWNLOAD-FAIL, T-EXTRACT-FAIL, T-CLEANUP-INTERRUPT, T-FOLLOWUP-SUCCESS, T-UNRELATED-FILES; no target or staging/temp leftovers on failures, retry succeeds. |
| NFR-3 Compatibility and operability | PASS | `bash -n`, T-SCRIPT-SYNTAX (forbidden GNU/Bash-4 constructs absent), T-WORKDIR, T-HELP; portable utilities and cwd-relative target verified. |
| NFR-4 Maintainability — single source of fixed policy | PASS | T-CMD-1; fixed constants/dependency list exist only in `.opencode/scripts/bootstrap-sb.sh`; command contains no dependency IDs or request construction. |

## Review verdict

- **Verdict:** `STATUS: APPROVED`
- **Summary:** All FR/NFR requirements are implemented as designed; BCE boundary/control separation and file ownership boundaries are respected; the shell suite (18/18), syntax, and static checks pass.

### Non-blocking findings

- **[Nit] Redundant `-f` flag** in the curl invocation (`-fsSL -f`): functionally idempotent; `-fsSL` already contains `-f`. Owner: implementer if later cleanup is desired.
- **[Nit] Project-root wording** in `.opencode/commands/bootstrap-sb.md`: relies implicitly on OpenCode's project-root working directory for the repo-relative script path; behavior unaffected. Owner: implementer if later clarification is desired.

Neither finding is blocking; no follow-up cycle was required.

## Unresolved issues and residual risks

- Interactive OpenCode `/bootstrap-sb` prompt walkthroughs (missing values, empty answer, Kafka default prompt, cancellation, `--help`) and the optional live `start.spring.io` smoke test remain manual per design and were not executed in this environment; prompt behavior was verified statically and by inspection.
- `T-CLEANUP-INTERRUPT` validates cleanup and non-zero exit without pinning signal exit codes (observed TERM=143, INT=130).
- Runtime success against the live Initializr service depends on upstream availability and contract stability; fixed request policy is isolated in the helper script for maintenance.
- Concurrent invocations targeting the same new directory name are not locked (explicitly out of scope in the design).

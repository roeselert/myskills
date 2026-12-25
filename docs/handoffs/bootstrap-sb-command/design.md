# Bootstrap Spring Boot Command — Design Handoff

## 1. Summary

Add an OpenCode slash command `/bootstrap-sb` that scaffolds a Spring Boot application from `https://start.spring.io/starter.tgz`. The command collects a required application `name` and `packageName` (asking the user for any missing value, never deriving `packageName`), optionally includes the `kafka` dependency (default excluded, with an interactive yes/no prompt defaulting to No), and delegates deterministic validation/download/extraction to a helper shell script.

The helper script constructs the fixed Spring Initializr request (`maven-project`, Java 21, `com.example`, base dependencies), refuses to overwrite an existing target directory, downloads over HTTPS with strict TLS, extracts in a staging directory, and publishes `./<name>` only after extraction succeeds.

## 2. Scope

### In scope

- New OpenCode slash command `.opencode/commands/bootstrap-sb.md`, invoked as `/bootstrap-sb`.
- New helper script `.opencode/scripts/bootstrap-sb.sh`.
- Interactive parameter acquisition for missing `name` and `packageName`.
- Kafka dependency opt-in with default excluded and `--kafka` / `--no-kafka` non-interactive flags.
- Validation, safe download, extraction, cleanup, and stable error/exit-code behavior.
- Automated shell tests under `tests/bootstrap-sb/` owned by the tester.

### Out of scope

- Customizing `groupId`, `artifactId`, `baseDir`, `javaVersion`, `language`, `type`, or the fixed base dependency list.
- Auto-deriving or defaulting `packageName` from `name` or `groupId`.
- Post-generation edits inside the generated application (for example running `git init`, adding conventions, or building the Maven project).
- Installing the command globally in `~/.config/opencode`; it is project-local in this repository.
- Modifying `.opencode/commands/deliver.md`, existing agents, or `.opencode/README.md`.
- Supporting non-Maven project types or Java versions other than 21.
- Concurrent-run locking for two bootstrap invocations targeting the same directory name.

## 3. Clarifications and Assumptions

### Clarifications (question -> answer)

1. **Command invocation/name** -> Option A: `.opencode/commands/bootstrap-sb.md` invoked as `/bootstrap-sb`.
2. **Implementation shape** -> Option B: thin markdown slash command plus deterministic helper script `.opencode/scripts/bootstrap-sb.sh`.
3. **Kafka selection** -> Option A: excluded by default; the interactive command asks yes/no with default No; `--kafka` / `--no-kafka` support non-interactive use.
4. **Initializr fields beyond name/packageName** -> Option A: only `name` and `packageName` are user inputs; ask for either if missing and never auto-derive `packageName`. `artifactId` and `baseDir` equal `name`; `groupId=com.example`, `type=maven-project`, `language=java`, `javaVersion=21`, and the base dependency list are fixed, with Kafka optional.

### Assumptions (with impact if wrong)

- **Agent routing:** OpenCode's built-in `build` agent is available and has shell and question-tool access. The command uses `agent: build` so it works even when the repository's default session agent is `coordinator` (whose shell access is denied). If this OpenCode version/configuration lacks a `build` agent, the implementer should stop and report it; impact is limited to the command frontmatter, not the helper script.
- **Standard tooling:** the user environment provides `bash` (3.2+ compatible), `curl`, `tar`, `mktemp`, `mv`, and `rm`, as expected on Linux and macOS. Missing tools cause the script invocation to fail; no separate dependency installer is added.
- **Target location:** the generated app is created at `./<name>` relative to the current working directory (matching the Initializr `baseDir=<name>`). Users run `/bootstrap-sb` from the parent directory where they want the app directory. Impact if wrong: the app lands in the command execution cwd.
- **Existing target policy:** if `./<name>` already exists (including a symlink, even an empty directory), the script refuses to overwrite and exits non-zero. Impact if wrong: users must remove/rename an existing directory before bootstrapping.
- **Validation rules:** `name` must match `^[a-z][a-z0-9_-]*$` and `packageName` must match `^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$`. Impact if wrong: some otherwise-valid Maven names (for example names with uppercase letters or dots) are rejected; the rules deliberately prevent path traversal, option injection, and shell metacharacters.
- **Help handling:** `/bootstrap-sb --help` displays usage and does not prompt or download. Impact: users needing usage do not trigger a scaffold.
- **Non-interactive script:** the helper script never prompts. Only the slash command asks the user. Impact: direct script invocation must pass `--name` and `--package-name`; missing values fail with exit code 2.

## 4. Functional Requirements

### FR-1: Slash command entry point and delegation

- Requirement: Provide `.opencode/commands/bootstrap-sb.md` as an OpenCode command named `/bootstrap-sb`, with YAML frontmatter containing a `description` and `agent: build`, accepting `$ARGUMENTS` and delegating all download/extraction work to `.opencode/scripts/bootstrap-sb.sh`. The command must not duplicate the `curl`/`tar` implementation.
- Acceptance criteria (Given/When/Then):
  - Given the repository, when looking at `.opencode/commands/bootstrap-sb.md`, then it exists, has valid YAML frontmatter with `description` and `agent: build`, references `$ARGUMENTS` and `.opencode/scripts/bootstrap-sb.sh`, and contains no direct `curl` or `tar` invocation.
  - Given a user invokes `/bootstrap-sb` in OpenCode, when all required values are available, then the command executes `bash .opencode/scripts/bootstrap-sb.sh` once with quoted `--name`, `--package-name`, and `--kafka` or `--no-kafka` arguments and reports the script result.
  - Given the helper script exits non-zero, when the command reports back, then it surfaces the failure and does not claim the app was created.
- Priority: Must
- Verification: Static command-content tests in the shell suite plus manual OpenCode invocation recorded by the reviewer.

### FR-2: Parameter acquisition for name and packageName

- Requirement: `/bootstrap-sb` accepts optional positional `name` and `packageName` values in that order. If either is missing, the command asks the user for the missing value using OpenCode's question tool (falling back to a plain conversational question if needed) and waits for the answer. Empty answers are re-asked; provided values are validated before invocation. `packageName` must never be derived from `name` or defaulted.
- Acceptance criteria (Given/When/Then):
  - Given `/bootstrap-sb business-app com.example.businessapp`, when invoked, then no prompt is shown and the script receives exactly those two values.
  - Given `/bootstrap-sb business-app`, when invoked, then `name` is accepted and the command asks for `packageName`; it does not invent `com.example.businessapp`.
  - Given no arguments, when invoked, then the command asks for both values.
  - Given the user submits an empty answer, when the command processes it, then it asks again rather than invoking the script.
  - Given the user supplies an invalid value or cancels the prompt, when handling the answer, then the command reports/asks for correction or aborts without invoking the script or creating files.
  - Given more than two positional arguments, when invoked, then the command prints usage and stops.
- Priority: Must
- Verification: Static command-content tests, script missing-argument tests, and manual OpenCode prompt walkthrough.

### FR-3: Optional Kafka selection

- Requirement: Kafka is excluded by default. If neither `--kafka` nor `--no-kafka` is supplied, the command asks a yes/no question "Include Kafka?" with default No and passes the resolved flag to the script. Supplying `--kafka` includes Kafka without prompting; supplying `--no-kafka` excludes Kafka without prompting. Supplying both flags is an error. The script defaults to excluding Kafka when neither flag is passed and rejects both flags together.
- Acceptance criteria (Given/When/Then):
  - Given `/bootstrap-sb business-app com.example.businessapp --kafka`, when invoked, then no Kafka prompt appears and the Initializr dependencies include `kafka`.
  - Given `/bootstrap-sb business-app com.example.businessapp --no-kafka`, when invoked, then Kafka is excluded with no prompt.
  - Given `/bootstrap-sb business-app com.example.businessapp` with flags omitted, when invoked, then the command asks yes/no defaulting to No; accepting the default excludes Kafka, and answering yes includes it.
  - Given the script is run with neither flag, when it builds the dependency list, then `kafka` is absent.
  - Given the script is run with both `--kafka` and `--no-kafka`, when validated, then it exits 2 before any network call.
- Priority: Must
- Verification: Stubbed `curl` argument tests with and without Kafka, plus static command prompt-instruction checks and manual prompt check.

### FR-4: Spring Initializr request contract

- Requirement: The helper script sends one `POST` form request to exactly `https://start.spring.io/starter.tgz` with these parameters: `type=maven-project`, `language=java`, `javaVersion=21`, `baseDir=<name>`, `groupId=com.example`, `artifactId=<name>`, `name=<name>`, `packageName=<packageName>`, and `dependencies=web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator` plus `,kafka` as the final entry when Kafka is enabled. All parameter values are form-encoded with `curl --data-urlencode`. The request uses HTTPS only, a minimum of TLS 1.2, and fails on HTTP error status (`-f`).
- Acceptance criteria (Given/When/Then):
  - Given `name=business-app`, `packageName=com.example.businessapp`, and no Kafka, when the script downloads with stub `curl`/`tar`, then `curl` receives the fixed endpoint, each fixed parameter with the exact values above, dependency list `web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator`, HTTPS/TLS flags, and `-f`.
  - Given the same inputs with `--kafka`, then the dependency value is `web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator,kafka`.
  - Given unusual but valid package/name values, when encoded, then values are passed via `--data-urlencode` rather than interpolated into a shell URL.
- Priority: Must
- Verification: `tests/bootstrap-sb/bootstrap_sb_test.sh` using stub `curl` to record exact argv and a stub `tar` to simulate extraction.

### FR-5: Input validation and target preflight

- Requirement: Before any network request or filesystem creation, the script validates required CLI options, name/package formats, flag conflicts, and target availability. `./<name>` is treated as existing if it is a directory, file, or symlink (including a broken symlink). Invalid input exits 2; existing target exits 3. No network request occurs when preflight fails, and no existing target is modified or deleted.
- Acceptance criteria (Given/When/Then):
  - Given missing `--name`, missing `--package-name`, missing option value, unknown option, invalid name (for example `../evil`, `Business-App`, `has space`), invalid package name (for example `com.example..bad`, `com.1bad`), or both Kafka flags, when run, then exit code is 2, stderr explains the invalid input, target is untouched, and stub `curl` is not called.
  - Given `./<name>` already exists as a directory, file, or symlink, when run, then exit code is 3, stderr explains the target exists, existing content is unchanged, and stub `curl` is not called.
  - Given valid inputs and a free target path, when preflight completes, then the script proceeds to download and creates no files at the final target path until extraction succeeds.
- Priority: Must
- Verification: Negative/boundary tests in the shell suite asserting exit codes, stderr, unchanged target, and zero `curl` invocations.

### FR-6: Download, extraction, atomic publish, and cleanup

- Requirement: The script downloads the archive into a private temporary directory, extracts it into a temporary staging directory created inside the current working directory, verifies that the expected top-level `<name>` directory exists inside staging, and only then moves that directory to `./<name>`. A shell `EXIT`/`INT`/`TERM` trap cleans up temporary and staging directories on every path. Cleanup must never remove the final target or unrelated files.
- Acceptance criteria (Given/When/Then):
  - Given valid inputs and successful stub `curl`/`tar`, when the script finishes, then `./<name>` exists with the staged content, exit code is 0, and no temporary directory or `.bootstrap-sb.*` staging directory remains.
  - Given `curl` exits non-zero or produces an empty archive, when the script finishes, then exit code is 4, no `./<name>` exists, and temporary/staging directories are cleaned up.
  - Given `tar` exits non-zero or the archive lacks the expected `<name>/` top-level directory, when the script finishes, then exit code is 5, no `./<name>` exists, and temporary/staging directories are cleaned up.
  - Given unrelated files exist in the working directory before a failed or successful run, when the script finishes, then those files are unchanged.
  - Given the script receives `INT` or `TERM` during download/extraction and the trap runs, then temporary/staging directories are removed and no final target is published.
- Priority: Must
- Verification: Stub success/failure tests and cleanup assertions (including a deterministic signal test or reviewer check of trap registration).

### FR-7: Script CLI, help, messages, and exit codes

- Requirement: `.opencode/scripts/bootstrap-sb.sh` is invokable as `bash .opencode/scripts/bootstrap-sb.sh --name <name> --package-name <packageName> [--kafka | --no-kafka]`. It supports `-h`/`--help` (usage to stdout, exit 0), does not prompt interactively, writes success to stdout, writes errors to stderr prefixed with `bootstrap-sb:`, and uses stable exit codes: 0 success/help, 2 usage or validation error, 3 target exists, 4 download failure/empty archive, 5 extraction/archive validation failure.
- Acceptance criteria (Given/When/Then):
  - Given `--help` or `-h`, when run, then exit code is 0 and stdout shows the usage line with all supported flags; no network or filesystem side effects occur.
  - Given valid inputs and stub success, when run, then exit code is 0 and stdout includes the created target path (`$PWD/<name>`).
  - Given any failure category above, when run, then the specified exit code is returned and stderr contains `bootstrap-sb:` plus a reason.
  - Given the script is executed via `bash <path>` without relying on the executable bit, then it runs correctly.
- Priority: Must
- Verification: CLI contract tests in the shell suite and `bash -n` syntax check.

## 5. Non-Functional Requirements

### NFR-1: Security — injection, path traversal, and transport safety

- Requirement: User-controlled values cannot alter the request endpoint, dependency list, filesystem target outside `./<name>`, or shell command structure. The command instructs the agent to validate values and pass them as separate single-quoted shell arguments; the script independently re-validates and rejects values failing the name/package regex before use. The endpoint is fixed, form parameters use `--data-urlencode`, downloads require HTTPS with TLS 1.2+ and no HTTP redirects, and temporary directories use default private permissions from `mktemp -d`.
- Measurable acceptance criteria:
  - Payloads such as `../evil`, `foo;touch /tmp/pwn`, `foo$(id)`, `foo'bar`, `--kafka`, absolute paths, and newline-containing values are rejected with exit 2 and produce no file outside the intended test temp directory; stub `curl` is not invoked.
  - Stub `curl` argv always contains the literal HTTPS endpoint, `--proto '=https'`, `--proto-redir '=https'`, `--tlsv1.2`, and `-f`, and never contains a URL assembled from user input.
  - Stub `curl`/`tar` never receive shell fragments from user input as separate commands.
- Verification method: Malicious-input automated tests, argv assertions, and reviewer static inspection of command quoting instructions and script quoting.

### NFR-2: Reliability and idempotency of failure handling

- Requirement: A failed or interrupted run must not leave a partial `./<name>` or staging/temp artifacts, and re-running after a failure must succeed once inputs/environment are valid. Existing targets are never overwritten or deleted. A successful re-run is prevented only by the existence of the created target (exit 3), not by leftovers from prior failures.
- Measurable acceptance criteria:
  - Across every failing test path (validation, existing target, curl failure, empty archive, tar failure, missing expected directory), the target path remains absent unless it pre-existed, and no `.bootstrap-sb.*` directories remain in the working directory.
  - After a failed run into a free target path, a subsequent successful stub run creates `./<name>` and returns 0.
  - No test finds pre-existing files removed or altered.
- Verification method: Failure-path cleanup tests, follow-up success test, and filesystem snapshot assertions.

### NFR-3: Compatibility and operability

- Requirement: The helper script uses Bash 3.2-compatible syntax and standard portable CLI utilities (`curl`, `tar`, `mktemp`, `mv`, `rm`), avoiding Bash 4-only features and GNU-only flags (for example no `mv -T`, associative arrays, or `mapfile`). It works when invoked from any writable working directory and provides deterministic non-interactive behavior plus `--help`.
- Measurable acceptance criteria:
  - `bash -n .opencode/scripts/bootstrap-sb.sh` passes; the script contains none of the forbidden GNU/Bash-4 constructs (`mapfile`, `declare -A`, `mv -T`, `readlink -f`).
  - Running the script from a nested temporary working directory creates `./<name>` in that working directory and does not require repository-root execution beyond the script path supplied to bash.
  - `--help` exits 0 with complete usage text.
- Verification method: Syntax check, static construct scan, working-directory test, help test.

### NFR-4: Maintainability — single source of fixed policy

- Requirement: Fixed Initializr defaults (endpoint, type, language, javaVersion, groupId, base dependency list) live only in `.opencode/scripts/bootstrap-sb.sh` as named constants or a single builder function. The slash command contains only orchestration/prompt instructions and references the script; it does not duplicate dependency IDs or request construction.
- Measurable acceptance criteria:
  - Dependency IDs (`web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator`) appear only in the script (and in tests/design), not in `.opencode/commands/bootstrap-sb.md`.
  - Changing a default requires editing only the script.
- Verification method: Static content assertions in the test suite and reviewer inspection.

## 6. BCE Architecture

This feature is an OpenCode command plus a shell utility, not a Spring Boot service. BCE still applies at the artifact level: the slash command is the external boundary, the shell script holds procedural control/orchestration, and the validated request values are the only entity-like state (no persistence). There is no persistent entity layer to implement.

### Business components overview

| BC | Status (new/extended/existing) | Responsibility | Layers used |
| --- | --- | --- | --- |
| Spring Boot Bootstrap | new | Collect bootstrap parameters via `/bootstrap-sb`, validate them, request a starter archive, and safely publish a generated app directory | Boundary (OpenCode command), Control (shell script); Entity layer omitted (no persistent domain state) |

### Spring Boot Bootstrap

- **Boundary:** `.opencode/commands/bootstrap-sb.md`
  - External actor: OpenCode user invoking `/bootstrap-sb`.
  - Input contract: `/bootstrap-sb [name] [packageName] [--kafka | --no-kafka]` in `$ARGUMENTS`.
  - Responsibilities: parse arguments, ask for missing `name`/`packageName`, ask Kafka yes/no default No when neither flag is supplied, validate with the same rules as the script (or let the script report validation failure), quote values, invoke the helper script once, and report success/failure. Never constructs the Initializr request or duplicates dependency lists.
  - Errors: reports usage for extra/unknown arguments and flag conflicts; reports validation errors and re-asks/aborts; aborts on user cancellation without invoking the script; surfaces script stderr and exit status.
- **Control:** `.opencode/scripts/bootstrap-sb.sh`
  - Stateless procedural orchestration with functions: argument parsing/validation, dependency-list construction, target preflight, HTTPS download, extract-to-staging and top-level directory verification, publish by rename, and cleanup trap.
  - Inputs: `--name`, `--package-name`, optional `--kafka`/`--no-kafka`, `-h`/`--help`.
  - Outputs: extracted app directory at `$PWD/<name>`, success/error messages, and exit codes 0/2/3/4/5.
  - External calls: fixed `https://start.spring.io/starter.tgz` over HTTPS; filesystem temp/staging/target; `curl`, `tar`, `mktemp`, `mv`, `rm`.
  - Errors: validation -> 2; target exists -> 3; curl failure/empty archive -> 4; tar failure/missing expected root directory -> 5.
- **Entities:** none persistent. In-memory validated request values (`name`, `packageName`, `includeKafka`) carry invariants: regex validity, `artifactId == baseDir == name`, fixed `groupId`/project settings, and target non-existence. No database, schema, migration, or retention concerns.
- **Dependencies / allowed calls:** OpenCode user -> Boundary command -> Control script -> external HTTPS endpoint and local filesystem. The script never calls OpenCode/LLM tooling; the command never calls `curl`/`tar` directly. No cross-BC dependencies.
- **File placement:**
  - `.opencode/commands/bootstrap-sb.md` (new)
  - `.opencode/scripts/bootstrap-sb.sh` (new directory/file)
  - Tests (tester-owned): `tests/bootstrap-sb/bootstrap_sb_test.sh` and any test-owned helper fixtures under `tests/bootstrap-sb/`.

### Cross-component flows and contracts

1. User invokes `/bootstrap-sb` with zero to two positional values and optional Kafka flag.
2. Boundary prompts for any missing required value and/or Kafka choice (default No), validates, then runs `bash .opencode/scripts/bootstrap-sb.sh --name '<name>' --package-name '<packageName>' --kafka|--no-kafka`.
3. Control validates CLI and values, checks `$PWD/<name>` does not exist, downloads the `starter.tgz` form response to a temp directory, extracts it into a staging directory under `$PWD`, verifies `$staging/<name>` is a directory, moves it to `$PWD/<name>`, and cleans up temp/staging.
4. Boundary reports the script's stdout/exit status; on failure it reports the error and does not claim success.

## 7. Data and Interface Contracts

### Command file contract (`.opencode/commands/bootstrap-sb.md`)

Frontmatter:

```yaml
---
description: Bootstrap a Spring Boot application from start.spring.io
agent: build
---
```

Body instructions (contract, not full prose):

- Accept `$ARGUMENTS` with syntax `/bootstrap-sb [name] [packageName] [--kafka | --no-kafka]`.
- Extract recognized flags and positional arguments (`name` first, `packageName` second). More than two positionals, unknown flags, or both Kafka flags -> show usage and stop without invoking the script.
- `--help`/`-h` -> duplicate/display script usage and stop without prompting or running the script.
- If `name` or `packageName` is missing, ask the user via the question tool (or plain conversation if unavailable); re-ask on empty input; never derive `packageName`. Validate values against the design regex; if invalid, report the rule and re-ask or abort on cancellation.
- If neither Kafka flag is supplied, ask a yes/no question "Include Kafka?" defaulting to No. Map yes -> `--kafka`, no -> `--no-kafka`.
- Invoke the script once from the project root as separate, single-quoted arguments, only after all values are validated; do not interpolate raw input into a shell command without quoting and do not call `curl`/`tar` directly.
- Report stdout on success; on non-zero exit report the failure and exit code; never claim success after a non-zero exit.

### Script CLI contract (`.opencode/scripts/bootstrap-sb.sh`)

```text
Usage: bootstrap-sb.sh --name <name> --package-name <packageName> [--kafka | --no-kafka]
       bootstrap-sb.sh --help
```

- `--name <value>`: required; must match `^[a-z][a-z0-9_-]*$`. Used for Initializr `name`, `artifactId`, and `baseDir`, and for target `./<name>`.
- `--package-name <value>`: required; must match `^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$`.
- `--kafka` / `--no-kafka`: mutually exclusive; default is no Kafka. Passing both -> exit 2.
- `-h` / `--help`: print usage to stdout, exit 0.
- Unknown option, missing option value, missing required option, positional arguments -> exit 2 with stderr message.
- No interactive prompts in the script.

### HTTP request contract

- Method: `POST` form data (`--data-urlencode` for every field; curl's form-data options imply POST).
- Endpoint (fixed): `https://start.spring.io/starter.tgz`
- Curl safety flags: `--proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL` (and `-f` behavior included), output to temp archive path.
- Fields:

| Field | Value |
| --- | --- |
| `type` | `maven-project` |
| `language` | `java` |
| `javaVersion` | `21` |
| `baseDir` | `<name>` |
| `groupId` | `com.example` |
| `artifactId` | `<name>` |
| `name` | `<name>` |
| `packageName` | `<packageName>` |
| `dependencies` | `web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator`; append `,kafka` only when Kafka enabled |

- Response: `tar.gz` stream containing a top-level `<name>/` directory (per `baseDir`).

### Filesystem and error contract

- Temp download directory: created with `mktemp -d` under `${TMPDIR:-/tmp}`, private permissions, removed by trap.
- Staging directory: created with `mktemp -d "$PWD/.bootstrap-sb.XXXXXX"`, removed by trap.
- Target: `$PWD/<name>`. Preflight rejects if `-e` or `-L` matches (exit 3). Published only after extraction and directory verification.
- Cleanup trap: handles `EXIT`, `INT`, and `TERM`; removes only temp/staging paths guarded for non-empty values; never removes the final target.
- Exit codes: `0` success/help; `2` usage/validation; `3` target exists; `4` download failure or empty archive; `5` extraction failure or missing expected `<name>/` directory.
- Messages: success to stdout including the created target path (`$PWD/<name>`); errors to stderr with prefix `bootstrap-sb:`.

## 8. Implementation Plan

Production-file ownership: the implementer owns production files only (`.opencode/commands/bootstrap-sb.md`, `.opencode/scripts/bootstrap-sb.sh`) and must not edit tests or `docs/handoffs/**`. The tester owns test files only (`tests/bootstrap-sb/**`) and must not edit production files. No production code in this plan is written by the tester.

1. Create `.opencode/scripts/bootstrap-sb.sh`:
   - `#!/usr/bin/env bash`, `set -euo pipefail`; keep Bash 3.2 compatible.
   - Parse long options manually with `while`/`case`; support `--name`, `--package-name`, `--kafka`, `--no-kafka`, `-h`/`--help`; reject unknown options, extra positionals, missing values, and both Kafka flags (exit 2).
   - Validate `name` and `packageName` with the documented regexes before any filesystem/network action (exit 2).
   - Define fixed constants for endpoint, fixed parameters, and base dependency list; build dependency string by appending `kafka` only when enabled.
   - Resolve `target_dir="$PWD/$name"`; check `[[ -e "$target_dir" || -L "$target_dir" ]]` -> exit 3.
   - Register cleanup trap before creating temp/staging; use guarded `rm -rf` only for created temp/staging paths.
   - Download with `curl` to temp file using the fixed endpoint, HTTPS/TLS flags, `-o`, and one `--data-urlencode "key=value"` per field; non-zero curl or empty file -> exit 4.
   - Extract `tar -xzf "$archive" -C "$staging"`; failure or missing `"$staging/$name"` directory -> exit 5.
   - Publish with `mv "$staging/$name" "$target_dir"`; print success path; allow trap to clean remaining temp/staging.
   - Emit errors as `bootstrap-sb: <message>` on stderr; help to stdout; use only standard utilities and portable flags.
2. Create `.opencode/commands/bootstrap-sb.md` with the frontmatter (`description`, `agent: build`) and orchestration/prompt instructions from section 7. Reference the helper script; do not embed curl, tar, or dependency IDs.
3. Implementer checks production changes without editing tests:
   - `bash -n .opencode/scripts/bootstrap-sb.sh`
   - inspect argument parsing/quoting and ensure no test files touched.
4. Tester creates `tests/bootstrap-sb/bootstrap_sb_test.sh` and runs it per section 9. No repository-wide test harness exists; the shell suite is the test entry point.

## 9. Test Plan and Traceability

Test level: automated shell integration tests for the script using PATH-injected stub `curl` and `tar`, plus static assertions against the command markdown. All tests are isolated in `mktemp -d` working directories, use no real network, clean up via test traps, and are invoked with `bash tests/bootstrap-sb/bootstrap_sb_test.sh`.

Test fixture approach:

- Stub `curl` in a temp `bin/` prepended to `PATH`: records all argv to a log file, creates the `-o` output file with fake archive content unless `FAKE_CURL_EXIT` is set, and exits that code.
- Stub `tar`: records argv; for extraction creates `staging/$FAKE_APP_NAME` with a marker file unless `FAKE_TAR_EXIT` is set or `FAKE_MISSING_ROOT=1`.
- Each test runs the script from a fresh temp working directory with `PATH="$STUB_BIN:$PATH"`, asserts exit code/stdout/stderr/filesystem state, and verifies stub invocation counts.
- Optionally use `bash` trap-based cleanup; no sleeps required. A deterministic signal test may use a stub `curl` that sends `TERM` to its parent when `FAKE_SIGNAL=1`.

Planned scenarios:

- T-CMD-1 (FR-1, NFR-4): command file exists; frontmatter has `description` and `agent: build`; references `$ARGUMENTS` and `.opencode/scripts/bootstrap-sb.sh`; contains no `curl`, `tar`, or dependency ID list.
- T-CMD-2 (FR-2, FR-3): command text instructs asking for missing `name` and `packageName`, never deriving `packageName`, asking Kafka default No, handling `--help`, extra args, unknown flags, and both Kafka flags.
- T-CMD-3 (FR-1, NFR-1): command instructs single-quoted argument passing and reporting non-zero exits.
- T-SCRIPT-SYNTAX (NFR-3): `bash -n` passes and forbidden Bash-4/GNU constructs are absent.
- T-HELP (FR-7): `--help` and `-h` exit 0, print usage with all flags, create no files, and do not invoke stubs.
- T-VALIDATION-NEG (FR-5, NFR-1): table-driven invalid cases — missing `--name`, missing `--package-name`, missing option value, unknown option, extra positional, invalid names (`../evil`, `Business-App`, `has space`, `-lead`), invalid packages (`com.example..bad`, `com.1bad`, `com.example;rm`), both Kafka flags; assert exit 2, stderr prefix, no `curl` call, target untouched.
- T-PREFLIGHT-EXISTS (FR-5, NFR-2): existing target as directory, file, and symlink (including broken symlink) -> exit 3, no `curl`, existing content unchanged.
- T-REQUEST-DEFAULT (FR-4, FR-3): default/no-kafka success run -> stub `curl` argv contains exact endpoint, all fixed fields, exact base dependency list without `kafka`, `--data-urlencode` for every field, and TLS/HTTPS/`-f` flags; `tar` extraction succeeds; target contains marker; no leftovers.
- T-REQUEST-KAFKA (FR-3, FR-4): `--kafka` -> dependency string ends with `,kafka`; `--no-kafka` -> no `kafka`; neither -> no `kafka`.
- T-DOWNLOAD-FAIL (FR-6, FR-7, NFR-2): non-zero stub `curl` and empty archive -> exit 4, target absent, temp/staging removed, stderr message.
- T-EXTRACT-FAIL (FR-6, FR-7, NFR-2): non-zero stub `tar` and missing expected root directory -> exit 5, target absent, temp/staging removed, stderr message.
- T-CLEANUP-INTERRUPT (FR-6, NFR-2): deterministic `TERM` during stubbed download -> trap cleanup, no target, no `.bootstrap-sb.*` leftover.
- T-FOLLOWUP-SUCCESS (NFR-2): after a failed run into a free path, a second successful stub run creates target and exits 0.
- T-UNRELATED-FILES (FR-6, NFR-2): pre-existing sibling files remain byte-identical after success and failure runs.
- T-WORKDIR (NFR-3): run script from nested temp cwd -> target created there; script path can be absolute or repo-relative.
- T-SUCCESS-OUTPUT (FR-7): success stdout contains target path; errors on stderr only.
- Regression: verify `.opencode/commands/deliver.md`, existing agents, and `.opencode/README.md` are unchanged by the feature; existing scripts unaffected.

Manual checks (reviewer, not automatable): invoke `/bootstrap-sb` in OpenCode for the four prompt paths (no args, name only, missing Kafka flag default, `--kafka` no prompt, `--help`, cancellation) and confirm prompt behavior and no script invocation on cancel/invalid input. An optional live smoke test against `start.spring.io` may be run in a temp directory outside automated CI; it is not part of the required automated gate. If run, delete the generated app afterwards.

### Traceability

| Requirement | Planned tests / verification |
| --- | --- |
| FR-1 | T-CMD-1, T-CMD-3, manual `/bootstrap-sb` invocation |
| FR-2 | T-CMD-2, T-VALIDATION-NEG (script side), manual prompt walkthrough |
| FR-3 | T-CMD-2, T-REQUEST-DEFAULT, T-REQUEST-KAFKA, T-VALIDATION-NEG (flag conflict), manual Kafka prompt |
| FR-4 | T-REQUEST-DEFAULT, T-REQUEST-KAFKA |
| FR-5 | T-VALIDATION-NEG, T-PREFLIGHT-EXISTS |
| FR-6 | T-REQUEST-DEFAULT, T-DOWNLOAD-FAIL, T-EXTRACT-FAIL, T-CLEANUP-INTERRUPT, T-UNRELATED-FILES, T-FOLLOWUP-SUCCESS |
| FR-7 | T-HELP, T-SUCCESS-OUTPUT, T-VALIDATION-NEG, T-DOWNLOAD-FAIL, T-EXTRACT-FAIL |
| NFR-1 | T-VALIDATION-NEG, T-REQUEST-DEFAULT argv/TLS assertions, T-CMD-3, reviewer quoting inspection |
| NFR-2 | T-PREFLIGHT-EXISTS, T-DOWNLOAD-FAIL, T-EXTRACT-FAIL, T-CLEANUP-INTERRUPT, T-FOLLOWUP-SUCCESS, T-UNRELATED-FILES |
| NFR-3 | T-SCRIPT-SYNTAX, T-WORKDIR, T-HELP, reviewer portability inspection |
| NFR-4 | T-CMD-1, static dependency-list check |

## 10. Quality Gates and Verification

No repository-wide test or lint harness exists for this skills/config repo. Required gates:

1. `bash -n .opencode/scripts/bootstrap-sb.sh` — syntax pass.
2. `bash tests/bootstrap-sb/bootstrap_sb_test.sh` — all automated tests pass, run offline with stubs, exit 0.
3. Static contract checks embedded in the suite: command frontmatter/agent/script reference, no duplicated dependency list in command, no forbidden GNU/Bash-4 constructs in script, no test/production ownership violations (`git status --short` review shows only expected paths from each owner).
4. `git diff --check` — no whitespace errors.
5. If `shellcheck` is available in the environment, run `shellcheck .opencode/scripts/bootstrap-sb.sh` and address findings that are not false positives; availability is not required for the gate.
6. Reviewer manual checks: read the design and changed files, verify FR/NFR traceability from test output, confirm BCE boundary/control separation and command quoting instructions, and perform the OpenCode prompt walkthrough (including cancel and `--help`).

## 11. Risks, Edge Cases, and Rollout/Rollback

- **Network dependency at runtime:** successful real bootstrapping depends on `start.spring.io` availability and valid dependency IDs. Timeouts/HTTP/TLS failures produce exit 4 with no partial target; tests avoid the network via stubs.
- **Initializr schema drift:** dependency IDs or the `starter.tgz` contract could change upstream. Fixed constants are isolated in the script for easy update (NFR-4); a live smoke test is optional and manual.
- **Concurrent invocations:** two simultaneous runs targeting the same new `name` are not locked. Preflight rejects an already-existing target, but a narrow race could still contend at final publish. Acceptable for a developer bootstrap utility; documented as out of scope.
- **Existing target:** always refused (exit 3), including empty directories and symlinks; no automatic backup/merge. User must remove/rename manually.
- **Archive contents:** trusted only from the fixed HTTPS Initializr endpoint; extraction occurs in a private staging directory and only the expected top-level `<name>` directory is published. Temporary/staging cleanup is guarded against unset paths.
- **Name restrictions:** lowercase-only names and standard Java package syntax may reject unusual but technically possible Maven coordinates; chosen to prevent path/shell injection and match common conventions.
- **Agent availability:** if the built-in `build` agent is unavailable, the slash command cannot run its shell step; the helper script still works directly with `bash`.
- **Rollout:** additive files only (`bootstrap-sb.md`, `bootstrap-sb.sh`, tests); no changes to existing commands/agents/configs, no migrations.
- **Rollback:** delete the two production files and the test directory; generated Spring Boot applications are unaffected.

## 12. Open Questions

None

## 13. Handoff Checklist

- [ ] Implementer knows production-only scope and will not modify tests.
- [ ] Tester knows test-only scope and will not modify production.
- [ ] Every FR and NFR has objective acceptance criteria and a verification method.
- [ ] Reviewer can verify each requirement from the design and test evidence.

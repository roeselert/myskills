---
description: Bootstrap a Spring Boot application from start.spring.io
agent: build
---

Scaffold a Spring Boot application from a fixed Initializr request by delegating all downloading and extraction to `.opencode/scripts/bootstrap-sb.sh`.

Invocation syntax:

```text
/bootstrap-sb [name] [packageName] [--kafka | --no-kafka]
```

Raw arguments:

`$ARGUMENTS`

## Procedure

1. Parse `$ARGUMENTS` into optional positional values and recognized flags.
   - The first positional is `name`; the second positional is `packageName`.
   - Recognized flags are `--kafka`, `--no-kafka`, `-h`, and `--help`.
   - If `-h` or `--help` appears, display the usage below and stop without prompting or invoking the script.
   - If there are more than two positional arguments, an unknown flag, or both --kafka and --no-kafka, show usage and stop without invoking the script.

   ```text
   Usage: /bootstrap-sb [name] [packageName] [--kafka | --no-kafka]
          /bootstrap-sb --help
   ```

2. Validate supplied values before invoking the script:
   - `name` must match `^[a-z][a-z0-9_-]*$`.
   - `packageName` must match `^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$`.
   - If a supplied value is invalid, report the required format and ask the user to correct it; if the prompt is cancelled, stop without invoking the script.

3. Collect any missing required values:
   - If `name` is missing, ask the user for it with the `question` tool (or a plain conversational question if the tool is unavailable) and wait for the answer.
   - If `packageName` is missing, ask the user for it the same way and wait for the answer. Never guess or default it: never derive `packageName` from `name` or any other value.
   - If the user submits an empty answer, ask again. If the user cancels, stop without invoking the script.
   - Validate each collected value with the rules in step 2 before continuing.

4. Determine Kafka selection:
   - If `--kafka` was supplied, include it without prompting.
   - If `--no-kafka` was supplied, exclude it without prompting.
   - If neither flag was supplied, ask a yes/no question "Include Kafka?" with default No. A yes answer selects `--kafka`; a no answer or accepting the default selects `--no-kafka`.

5. Invoke the helper script once, only after all values are validated, using `bash` and separate single-quoted shell arguments:

   ```bash
   bash .opencode/scripts/bootstrap-sb.sh --name '<name>' --package-name '<packageName>' --kafka
   ```

   Replace `<name>` and `<packageName>` with the validated values and use `--no-kafka` instead of `--kafka` when Kafka is excluded. Pass values as single-quoted arguments; never interpolate raw input into an unquoted shell command. Do not call download or archive tools directly and do not construct Initializr requests in this command.

6. Report the result:
   - On success (exit code 0), report the script's stdout, including the created application path.
   - On a non-zero exit, report the failure, the script's stderr, and the exit code; do not claim that the application was created.

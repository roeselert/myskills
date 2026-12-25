#!/usr/bin/env bash
# Automated tests for the /bootstrap-sb OpenCode command and its helper script.
#
# Design handoff: docs/handoffs/bootstrap-sb-command/design.md
# Test IDs map to section 9 (Test Plan and Traceability). All tests run offline
# with PATH-injected curl/tar stubs in isolated temporary working directories.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCRIPT="$ROOT/.opencode/scripts/bootstrap-sb.sh"
COMMAND="$ROOT/.opencode/commands/bootstrap-sb.md"
STUB_DIR="$SCRIPT_DIR/stubs"
ORIG_PATH="$PATH"
BASE_TMPDIR="${TMPDIR:-/tmp}"

BASE_DEPS="web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator"
KAFKA_DEPS="$BASE_DEPS,kafka"

PASS=0
FAIL=0

CASE_DIRS=()
CASE_ROOT=""
CWD=""
BIN=""
LAST_STATUS=0
STDOUT=""
STDERR=""
ARGS=()

fail_test() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

assert_eq() {
  local actual="$1" expected="$2" label="$3"
  [ "$actual" = "$expected" ] || fail_test "$label: expected [$expected], got [$actual]"
}

assert_contains() {
  local haystack="$1" needle="$2" label="$3"
  case "$haystack" in
    *"$needle"*) : ;;
    *) fail_test "$label: expected to contain [$needle], got [$haystack]" ;;
  esac
}

assert_contains_ci() {
  local haystack="$1" needle="$2" label="$3"
  printf '%s' "$haystack" | grep -Eqi -- "$needle" || \
    fail_test "$label: expected case-insensitive pattern [$needle] in [$haystack]"
}

assert_not_contains() {
  local haystack="$1" needle="$2" label="$3"
  case "$haystack" in
    *"$needle"*) fail_test "$label: did not expect [$needle], got [$haystack]" ;;
    *) : ;;
  esac
}

assert_empty() {
  local value="$1" label="$2"
  [ -z "$value" ] || fail_test "$label: expected empty, got [$value]"
}

assert_status() {
  local expected="$1" label="$2"
  [ "$LAST_STATUS" -eq "$expected" ] || \
    fail_test "$label: expected exit $expected, got $LAST_STATUS (stdout=[$STDOUT] stderr=[$STDERR])"
}

assert_stderr_error() {
  local label="$1"
  case "$STDERR" in
    "bootstrap-sb: "?*) : ;;
    *) fail_test "$label: stderr should start with 'bootstrap-sb: ' and include a reason, got [$STDERR]" ;;
  esac
}

assert_file_exists() {
  local path="$1" label="$2"
  [ -f "$path" ] || fail_test "$label: expected file [$path] to exist"
}

assert_dir_exists() {
  local path="$1" label="$2"
  [ -d "$path" ] || fail_test "$label: expected directory [$path] to exist"
}

assert_path_absent() {
  local path="$1" label="$2"
  if [ -e "$path" ] || [ -L "$path" ]; then
    fail_test "$label: expected path [$path] to be absent"
  fi
}

assert_file_content() {
  local path="$1" expected="$2" label="$3" actual
  [ -f "$path" ] || fail_test "$label: expected file [$path] to exist"
  actual="$(cat "$path")"
  assert_eq "$actual" "$expected" "$label (file $path)"
}

assert_file_contains() {
  local file="$1" needle="$2" label="$3"
  grep -Fq -- "$needle" "$file" || fail_test "$label: missing [$needle] in $file"
}

assert_file_matches() {
  local file="$1" pattern="$2" label="$3"
  grep -Eqi -- "$pattern" "$file" || fail_test "$label: missing pattern /$pattern/ in $file"
}

cleanup_cases() {
  local dir
  for dir in "${CASE_DIRS[@]}"; do
    if [ -n "$dir" ]; then
      rm -rf "$dir"
    fi
  done
}

setup_case() {
  CASE_ROOT="$(mktemp -d "$BASE_TMPDIR/bootstrap-sb-test.XXXXXX")" || exit 1
  CASE_DIRS+=("$CASE_ROOT")
  trap cleanup_cases EXIT
  CWD="$CASE_ROOT/cwd"
  BIN="$CASE_ROOT/bin"
  mkdir -p "$CWD" "$BIN" "$CASE_ROOT/tmp"
  cp "$STUB_DIR/curl" "$BIN/curl"
  cp "$STUB_DIR/tar" "$BIN/tar"
  chmod +x "$BIN/curl" "$BIN/tar"
  export PATH="$BIN:$ORIG_PATH"
  export TMPDIR="$CASE_ROOT/tmp"
  export STUB_CURL_LOG="$CASE_ROOT/curl.log"
  export STUB_TAR_LOG="$CASE_ROOT/tar.log"
  export STUB_CURL_COUNT="$CASE_ROOT/curl.count"
  export STUB_TAR_COUNT="$CASE_ROOT/tar.count"
  : > "$STUB_CURL_LOG"
  : > "$STUB_TAR_LOG"
  : > "$STUB_CURL_COUNT"
  : > "$STUB_TAR_COUNT"
  unset FAKE_CURL_EXIT FAKE_CURL_EMPTY FAKE_CURL_SIGNAL FAKE_TAR_EXIT FAKE_TAR_SIGNAL FAKE_MISSING_ROOT
  export FAKE_APP_NAME=""
}

run_script() {
  local stdout_file="$CASE_ROOT/stdout"
  local stderr_file="$CASE_ROOT/stderr"
  ( cd "$CWD" && bash "$SCRIPT" "$@" ) > "$stdout_file" 2> "$stderr_file"
  LAST_STATUS=$?
  STDOUT="$(cat "$stdout_file")"
  STDERR="$(cat "$stderr_file")"
  return 0
}

stub_calls() {
  local kind="$1" file
  file="$CASE_ROOT/$kind.count"
  wc -l < "$file" | tr -d ' '
}

assert_stub_calls() {
  local kind="$1" expected="$2" label="$3" actual
  actual="$(stub_calls "$kind")"
  [ "$actual" -eq "$expected" ] || \
    fail_test "$label: $kind stub called $actual times, expected $expected"
}

assert_cwd_empty() {
  local label="$1" found
  found="$(find "$CWD" -mindepth 1 -maxdepth 1 -print 2>/dev/null)"
  [ -z "$found" ] || fail_test "$label: expected empty working directory, found: $found"
}

assert_no_leftovers() {
  local label="$1" found
  found="$(find "$CWD" -maxdepth 1 -name '.bootstrap-sb.*' -print 2>/dev/null)"
  [ -z "$found" ] || fail_test "$label: staging leftover(s) in cwd: $found"
  found="$(find "$TMPDIR" -mindepth 1 -maxdepth 1 -print 2>/dev/null)"
  [ -z "$found" ] || fail_test "$label: temp leftover(s) in TMPDIR: $found"
}

load_args() {
  local file="$1" line
  ARGS=()
  while IFS= read -r line; do
    [ "$line" = "### CALL ###" ] && continue
    ARGS+=("$line")
  done < "$file"
}

has_arg() {
  local want="$1" arg
  for arg in "${ARGS[@]}"; do
    if [ "$arg" = "$want" ]; then
      return 0
    fi
  done
  return 1
}

has_pair() {
  local opt="$1" val="$2" i=0 n
  n=${#ARGS[@]}
  while [ "$i" -lt "$((n - 1))" ]; do
    if [ "${ARGS[$i]}" = "$opt" ] && [ "${ARGS[$((i + 1))]}" = "$val" ]; then
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

value_after() {
  local opt="$1" i=0 n
  n=${#ARGS[@]}
  while [ "$i" -lt "$((n - 1))" ]; do
    if [ "${ARGS[$i]}" = "$opt" ]; then
      printf '%s' "${ARGS[$((i + 1))]}"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

count_arg() {
  local want="$1" arg c=0
  for arg in "${ARGS[@]}"; do
    if [ "$arg" = "$want" ]; then
      c=$((c + 1))
    fi
  done
  printf '%s' "$c"
}

assert_has_arg() {
  local want="$1" label="$2"
  has_arg "$want" || fail_test "$label: recorded argv missing [$want]"
}

assert_no_arg() {
  local unwanted="$1" label="$2"
  if has_arg "$unwanted"; then
    fail_test "$label: recorded argv unexpectedly contains [$unwanted]"
  fi
}

assert_has_pair() {
  local opt="$1" val="$2" label="$3"
  has_pair "$opt" "$val" || fail_test "$label: recorded argv missing pair [$opt] [$val]"
}

assert_arg_count() {
  local want="$1" expected="$2" label="$3" actual
  actual="$(count_arg "$want")"
  [ "$actual" -eq "$expected" ] || \
    fail_test "$label: argument [$want] appeared $actual times, expected $expected"
}

assert_data_field() {
  local pair="$1" label="$2"
  assert_has_pair --data-urlencode "$pair" "$label"
}

# Static command tests
test_command_static() {
  [ -f "$COMMAND" ] || fail_test "T-CMD-1 command file missing: $COMMAND"
  local first close_line fm body dep
  first="$(sed -n '1p' "$COMMAND")"
  assert_eq "$first" "---" "T-CMD-1 frontmatter opening delimiter"
  close_line="$(awk 'NR > 1 && $0 == "---" { print NR; exit }' "$COMMAND")"
  [ -n "$close_line" ] || fail_test "T-CMD-1 missing frontmatter closing delimiter"
  fm="$(sed -n "2,$((close_line - 1))p" "$COMMAND")"
  printf '%s\n' "$fm" | grep -Eq '^description:[[:space:]]*[^[:space:]].*$' || \
    fail_test "T-CMD-1 frontmatter missing description"
  printf '%s\n' "$fm" | grep -Eq '^agent:[[:space:]]*build[[:space:]]*$' || \
    fail_test "T-CMD-1 frontmatter missing agent: build"
  body="$(sed -n "$((close_line + 1)),\$p" "$COMMAND")"
  assert_contains "$body" '$ARGUMENTS' "T-CMD-1 references \$ARGUMENTS"
  assert_contains "$body" '.opencode/scripts/bootstrap-sb.sh' "T-CMD-1 references helper script"
  if printf '%s\n' "$body" | grep -Eq '(^|[^[:alnum:]_])(curl|tar)([^[:alnum:]_]|$)'; then
    fail_test "T-CMD-1 command body must not invoke or mention curl/tar directly"
  fi
  if grep -Fq -- 'https://start.spring.io/starter.tgz' "$COMMAND"; then
    fail_test "T-CMD-1 fixed endpoint must live only in the script, not the command"
  fi
  local token
  for token in maven-project javaVersion groupId com.example artifactId baseDir; do
    if grep -Fq -- "$token" "$COMMAND"; then
      fail_test "T-CMD-1 fixed Initializr default [$token] must live only in the script"
    fi
  done
  for dep in web validation data-jpa postgresql flyway security oauth2-resource-server actuator; do
    if grep -Fq -- "$dep" "$COMMAND"; then
      fail_test "T-CMD-1 dependency id [$dep] must not appear in the command"
    fi
  done
  return 0
}

test_command_prompts() {
  [ -f "$COMMAND" ] || fail_test "T-CMD-2 command file missing: $COMMAND"
  assert_file_contains "$COMMAND" 'If `name` is missing' "T-CMD-2 asks for missing name"
  assert_file_contains "$COMMAND" 'If `packageName` is missing' "T-CMD-2 asks for missing packageName"
  assert_file_contains "$COMMAND" '`question` tool' "T-CMD-2 question tool fallback"
  assert_file_matches "$COMMAND" 'never (derive|guess|default).*packageName' "T-CMD-2 never derives packageName"
  assert_file_matches "$COMMAND" 'empty answer.*ask again' "T-CMD-2 re-asks on empty answer"
  assert_file_matches "$COMMAND" 'cancels?.*without invoking' "T-CMD-2 aborts on cancel"
  assert_file_matches "$COMMAND" 'invalid.*report' "T-CMD-2 reports invalid supplied values"
  assert_file_matches "$COMMAND" 'more than two positional' "T-CMD-2 rejects extra positionals"
  assert_file_matches "$COMMAND" 'unknown flag' "T-CMD-2 rejects unknown flags"
  assert_file_matches "$COMMAND" 'both --kafka and --no-kafka' "T-CMD-2 rejects both kafka flags"
  assert_file_contains "$COMMAND" '--help' "T-CMD-2 documents --help"
  assert_file_contains "$COMMAND" '-h' "T-CMD-2 documents -h"
  assert_file_matches "$COMMAND" '--help.*stop without prompting' "T-CMD-2 help stops without prompting"
  assert_file_contains "$COMMAND" 'Include Kafka?' "T-CMD-2 Kafka prompt text"
  assert_file_matches "$COMMAND" 'default No' "T-CMD-2 Kafka defaults to No"
  assert_file_matches "$COMMAND" 'yes.*--kafka' "T-CMD-2 yes selects --kafka"
  assert_file_matches "$COMMAND" 'no.*--no-kafka' "T-CMD-2 no selects --no-kafka"
  local without_prompting
  without_prompting="$(grep -Eci -- 'without prompting' "$COMMAND" || true)"
  [ "$without_prompting" -ge 2 ] || \
    fail_test "T-CMD-2 expected supplied --kafka and --no-kafka to skip prompting (found $without_prompting mentions)"
  return 0
}

test_command_delegation() {
  [ -f "$COMMAND" ] || fail_test "T-CMD-3 command file missing: $COMMAND"
  assert_file_contains "$COMMAND" 'bash .opencode/scripts/bootstrap-sb.sh' "T-CMD-3 invokes helper with bash"
  assert_file_contains "$COMMAND" "--name '<name>' --package-name '<packageName>'" "T-CMD-3 single-quoted script arguments"
  assert_file_contains "$COMMAND" 'single-quoted' "T-CMD-3 instructs single quoting"
  assert_file_matches "$COMMAND" 'invoke the helper script once' "T-CMD-3 invokes script once"
  assert_file_matches "$COMMAND" 'never interpolate raw input' "T-CMD-3 forbids raw interpolation"
  assert_file_matches "$COMMAND" 'do not call download or archive tools directly' "T-CMD-3 forbids direct download/extract tools"
  assert_file_matches "$COMMAND" 'do not construct Initializr requests' "T-CMD-3 forbids request construction"
  assert_file_matches "$COMMAND" 'report the failure' "T-CMD-3 reports failure"
  assert_file_matches "$COMMAND" 'do not claim' "T-CMD-3 never claims success on failure"
  assert_file_matches "$COMMAND" 'non-zero' "T-CMD-3 handles non-zero exit"
  assert_file_matches "$COMMAND" 'exit code' "T-CMD-3 reports exit code"
  assert_file_matches "$COMMAND" 'on success.*report.*stdout' "T-CMD-3 reports stdout on success"
  return 0
}

# Script static and CLI contract tests
test_script_syntax() {
  [ -f "$SCRIPT" ] || fail_test "T-SCRIPT-SYNTAX script missing: $SCRIPT"
  local shebang
  shebang="$(sed -n '1p' "$SCRIPT")"
  assert_eq "$shebang" '#!/usr/bin/env bash' "T-SCRIPT-SYNTAX shebang"
  bash -n "$SCRIPT" || fail_test "T-SCRIPT-SYNTAX bash -n failed"
  if grep -Eq '(^|[^[:alnum:]_])mapfile([^[:alnum:]_]|$)' "$SCRIPT"; then
    fail_test "T-SCRIPT-SYNTAX forbidden Bash 4 mapfile construct"
  fi
  if grep -Eq 'declare[[:space:]]+-A' "$SCRIPT"; then
    fail_test "T-SCRIPT-SYNTAX forbidden Bash 4 associative array construct"
  fi
  if grep -Eq '(^|[[:space:]])-T([[:space:]]|$)' "$SCRIPT"; then
    fail_test "T-SCRIPT-SYNTAX forbidden GNU-only -T option"
  fi
  if grep -Eq 'readlink[[:space:]]+-f([[:space:]]|$)' "$SCRIPT"; then
    fail_test "T-SCRIPT-SYNTAX forbidden readlink -f construct"
  fi
  return 0
}

test_help() {
  local flag
  for flag in --help -h; do
    setup_case
    run_script "$flag"
    assert_status 0 "T-HELP $flag"
    assert_contains "$STDOUT" 'Usage: bootstrap-sb.sh' "T-HELP $flag usage line"
    assert_contains "$STDOUT" '--name <name>' "T-HELP $flag name option"
    assert_contains "$STDOUT" '--package-name <packageName>' "T-HELP $flag package option"
    assert_contains "$STDOUT" '--kafka' "T-HELP $flag kafka option"
    assert_contains "$STDOUT" '--no-kafka' "T-HELP $flag no-kafka option"
    assert_contains "$STDOUT" '--help' "T-HELP $flag help option"
    assert_empty "$STDERR" "T-HELP $flag stderr"
    assert_stub_calls curl 0 "T-HELP $flag"
    assert_stub_calls tar 0 "T-HELP $flag"
    assert_cwd_empty "T-HELP $flag"
    assert_no_leftovers "T-HELP $flag"
  done
  return 0
}

assert_invalid_exit() {
  local label="$1"
  assert_status 2 "$label"
  assert_stderr_error "$label"
  assert_stub_calls curl 0 "$label"
  assert_stub_calls tar 0 "$label"
  assert_cwd_empty "$label"
  assert_no_leftovers "$label"
}

run_invalid_case() {
  local label="$1"
  shift
  setup_case
  run_script "$@"
  assert_invalid_exit "$label"
}

test_validation_negative() {
  run_invalid_case "T-VALIDATION-NEG missing --name" --package-name com.example.app
  run_invalid_case "T-VALIDATION-NEG missing --package-name" --name app
  run_invalid_case "T-VALIDATION-NEG missing --name value" --name
  run_invalid_case "T-VALIDATION-NEG missing --package-name value" --package-name
  run_invalid_case "T-VALIDATION-NEG unknown option" --bogus --name app --package-name com.example.app
  run_invalid_case "T-VALIDATION-NEG unexpected positional" --name app --package-name com.example.app extra
  run_invalid_case "T-VALIDATION-NEG both kafka flags" --name app --package-name com.example.app --kafka --no-kafka
  run_invalid_case "T-VALIDATION-NEG no arguments"
  run_invalid_case "T-VALIDATION-NEG empty name" --name "" --package-name com.example.app
  run_invalid_case "T-VALIDATION-NEG empty packageName" --name app --package-name ""

  local bad_name bad_pkg
  for bad_name in '../evil' 'Business-App' 'has space' '-lead' '1app' 'app.dot' 'app/slash' 'app@evil'; do
    run_invalid_case "T-VALIDATION-NEG invalid name [$bad_name]" --name "$bad_name" --package-name com.example.app
  done
  for bad_pkg in 'com.example..bad' 'com.1bad' 'com.example;rm' '1com.example' 'com.example.' '.com.example' 'com.example bad'; do
    run_invalid_case "T-VALIDATION-NEG invalid packageName [$bad_pkg]" --name app --package-name "$bad_pkg"
  done
  run_invalid_case "T-VALIDATION-NEG newline in name" --name $'evil\nname' --package-name com.example.app
  run_invalid_case "T-VALIDATION-NEG newline in packageName" --name app --package-name $'com.example\nbad'
  run_invalid_case "T-VALIDATION-NEG option-like name value" --name --kafka --package-name com.example.app

  setup_case
  run_script --name '../evil' --package-name com.example.app
  assert_invalid_exit "T-VALIDATION-NEG path traversal name"
  assert_path_absent "$CASE_ROOT/evil" "T-VALIDATION-NEG path traversal must not create parent file"

  local sentinel payload
  setup_case
  sentinel="$CASE_ROOT/pwned-semicolon"
  run_script --name "foo;touch $sentinel" --package-name com.example.app
  assert_invalid_exit "T-VALIDATION-NEG semicolon injection in name"
  assert_path_absent "$sentinel" "T-VALIDATION-NEG semicolon payload executed"

  setup_case
  sentinel="$CASE_ROOT/pwned-subst"
  payload="foo\$(touch $sentinel)"
  run_script --name "$payload" --package-name com.example.app
  assert_invalid_exit "T-VALIDATION-NEG command substitution in name"
  assert_path_absent "$sentinel" "T-VALIDATION-NEG command substitution payload executed"

  setup_case
  run_script --name "foo'bar" --package-name com.example.app
  assert_invalid_exit "T-VALIDATION-NEG single quote in name"

  setup_case
  sentinel="$CASE_ROOT/absolute-app"
  run_script --name "$sentinel" --package-name com.example.app
  assert_invalid_exit "T-VALIDATION-NEG absolute path name"
  assert_path_absent "$sentinel" "T-VALIDATION-NEG absolute path created"

  setup_case
  sentinel="$CASE_ROOT/pwned-package"
  run_script --name app --package-name "com.example;touch $sentinel"
  assert_invalid_exit "T-VALIDATION-NEG shell metacharacters in packageName"
  assert_path_absent "$sentinel" "T-VALIDATION-NEG package payload executed"
  return 0
}

assert_preflight_rejected() {
  local label="$1"
  assert_status 3 "$label"
  assert_stderr_error "$label"
  assert_contains_ci "$STDERR" "exist" "$label stderr explains existence"
  assert_stub_calls curl 0 "$label"
  assert_stub_calls tar 0 "$label"
  assert_no_leftovers "$label"
}

test_preflight_exists() {
  # Empty existing directory.
  setup_case
  mkdir "$CWD/app"
  run_script --name app --package-name com.example.app
  assert_preflight_rejected "T-PREFLIGHT-EXISTS empty directory"
  assert_dir_exists "$CWD/app" "T-PREFLIGHT-EXISTS empty directory retained"
  assert_eq "$(ls -A "$CWD")" "app" "T-PREFLIGHT-EXISTS empty directory cwd contents"

  # Non-empty existing directory, content must be unchanged.
  setup_case
  mkdir -p "$CWD/app/sub"
  printf 'keep\n' > "$CWD/app/sub/file.txt"
  run_script --name app --package-name com.example.app
  assert_preflight_rejected "T-PREFLIGHT-EXISTS non-empty directory"
  assert_file_content "$CWD/app/sub/file.txt" "keep" "T-PREFLIGHT-EXISTS directory content unchanged"
  assert_eq "$(ls -A "$CWD")" "app" "T-PREFLIGHT-EXISTS non-empty directory cwd contents"

  # Existing regular file, content must be unchanged.
  setup_case
  printf 'keep-file\n' > "$CWD/app"
  run_script --name app --package-name com.example.app
  assert_preflight_rejected "T-PREFLIGHT-EXISTS file"
  assert_file_content "$CWD/app" "keep-file" "T-PREFLIGHT-EXISTS file content unchanged"
  assert_eq "$(ls -A "$CWD")" "app" "T-PREFLIGHT-EXISTS file cwd contents"

  # Existing valid symlink to a directory.
  setup_case
  mkdir "$CASE_ROOT/real-dir"
  printf 'real\n' > "$CASE_ROOT/real-dir/data.txt"
  ln -s "$CASE_ROOT/real-dir" "$CWD/app"
  run_script --name app --package-name com.example.app
  assert_preflight_rejected "T-PREFLIGHT-EXISTS symlink"
  [ -L "$CWD/app" ] || fail_test "T-PREFLIGHT-EXISTS symlink was replaced"
  assert_eq "$(readlink "$CWD/app")" "$CASE_ROOT/real-dir" "T-PREFLIGHT-EXISTS symlink target unchanged"
  assert_file_content "$CASE_ROOT/real-dir/data.txt" "real" "T-PREFLIGHT-EXISTS symlink destination unchanged"

  # Existing broken symlink (not caught by test -e, must be caught by test -L).
  setup_case
  ln -s "$CASE_ROOT/missing-dir" "$CWD/app"
  run_script --name app --package-name com.example.app
  assert_preflight_rejected "T-PREFLIGHT-EXISTS broken symlink"
  [ -L "$CWD/app" ] || fail_test "T-PREFLIGHT-EXISTS broken symlink was replaced"
  assert_eq "$(readlink "$CWD/app")" "$CASE_ROOT/missing-dir" "T-PREFLIGHT-EXISTS broken symlink target unchanged"
  assert_path_absent "$CASE_ROOT/missing-dir" "T-PREFLIGHT-EXISTS broken symlink destination untouched"
  return 0
}

test_request_default() {
  setup_case
  local name="app" pkg="com.example.app" out_path tar_archive staging_path arg url_count=0
  export FAKE_APP_NAME="$name"
  run_script --name "$name" --package-name "$pkg"
  assert_status 0 "T-REQUEST-DEFAULT"
  assert_empty "$STDERR" "T-REQUEST-DEFAULT stderr"
  assert_contains "$STDOUT" "$CWD/$name" "T-REQUEST-DEFAULT success path"
  assert_stub_calls curl 1 "T-REQUEST-DEFAULT"
  assert_stub_calls tar 1 "T-REQUEST-DEFAULT"

  load_args "$STUB_CURL_LOG"
  assert_has_pair --proto '=https' "T-REQUEST-DEFAULT"
  assert_has_pair --proto-redir '=https' "T-REQUEST-DEFAULT"
  assert_has_arg --tlsv1.2 "T-REQUEST-DEFAULT"
  assert_has_arg -f "T-REQUEST-DEFAULT"
  assert_has_arg -fsSL "T-REQUEST-DEFAULT"
  assert_no_arg -k "T-REQUEST-DEFAULT"
  assert_no_arg --insecure "T-REQUEST-DEFAULT"
  assert_arg_count 'https://start.spring.io/starter.tgz' 1 "T-REQUEST-DEFAULT endpoint"

  for arg in "${ARGS[@]}"; do
    case "$arg" in
      http://*)
        fail_test "T-REQUEST-DEFAULT insecure http URL argument: $arg"
        ;;
      https://*)
        url_count=$((url_count + 1))
        [ "$arg" = 'https://start.spring.io/starter.tgz' ] || \
          fail_test "T-REQUEST-DEFAULT unexpected URL argument: $arg"
        ;;
    esac
  done
  assert_eq "$url_count" 1 "T-REQUEST-DEFAULT exactly one HTTPS URL"

  assert_data_field 'type=maven-project' "T-REQUEST-DEFAULT type"
  assert_data_field 'language=java' "T-REQUEST-DEFAULT language"
  assert_data_field 'javaVersion=21' "T-REQUEST-DEFAULT javaVersion"
  assert_data_field "baseDir=$name" "T-REQUEST-DEFAULT baseDir"
  assert_data_field 'groupId=com.example' "T-REQUEST-DEFAULT groupId"
  assert_data_field "artifactId=$name" "T-REQUEST-DEFAULT artifactId"
  assert_data_field "name=$name" "T-REQUEST-DEFAULT name"
  assert_data_field "packageName=$pkg" "T-REQUEST-DEFAULT packageName"
  assert_data_field "dependencies=$BASE_DEPS" "T-REQUEST-DEFAULT dependencies"
  assert_arg_count --data-urlencode 9 "T-REQUEST-DEFAULT only nine form fields"
  if grep -qi -- 'kafka' "$STUB_CURL_LOG"; then
    fail_test "T-REQUEST-DEFAULT request unexpectedly includes kafka"
  fi

  out_path="$(value_after -o)" || fail_test "T-REQUEST-DEFAULT curl missing -o output path"
  case "$out_path" in
    "$TMPDIR"/bootstrap-sb.*) : ;;
    *) fail_test "T-REQUEST-DEFAULT archive not in private temp dir: $out_path" ;;
  esac
  case "$out_path" in
    */starter.tgz) : ;;
    *) fail_test "T-REQUEST-DEFAULT archive path should end in /starter.tgz: $out_path" ;;
  esac

  load_args "$STUB_TAR_LOG"
  assert_has_arg -xzf "T-REQUEST-DEFAULT tar"
  tar_archive="$(value_after -xzf)" || fail_test "T-REQUEST-DEFAULT tar missing archive argument"
  assert_eq "$tar_archive" "$out_path" "T-REQUEST-DEFAULT tar extracts curl output archive"
  staging_path="$(value_after -C)" || fail_test "T-REQUEST-DEFAULT tar missing -C staging argument"
  case "$staging_path" in
    "$CWD"/.bootstrap-sb.*) : ;;
    *) fail_test "T-REQUEST-DEFAULT staging dir not under cwd: $staging_path" ;;
  esac

  assert_dir_exists "$CWD/$name" "T-REQUEST-DEFAULT target directory"
  assert_file_content "$CWD/$name/pom.xml" "staged-app" "T-REQUEST-DEFAULT staged pom.xml"
  assert_file_content "$CWD/$name/src/main/java/Marker.java" "marker" "T-REQUEST-DEFAULT staged nested file"
  assert_eq "$(ls -A "$CWD")" "$name" "T-REQUEST-DEFAULT cwd contains only published target"
  assert_no_leftovers "T-REQUEST-DEFAULT"
  return 0
}

assert_dependency_request() {
  local label="$1" expected_dependencies="$2"
  assert_status 0 "$label"
  assert_stub_calls curl 1 "$label"
  load_args "$STUB_CURL_LOG"
  assert_data_field "dependencies=$expected_dependencies" "$label dependencies"
  assert_arg_count --data-urlencode 9 "$label nine form fields"
}

test_request_kafka() {
  setup_case
  export FAKE_APP_NAME=app
  run_script --name app --package-name com.example.app
  assert_dependency_request "T-REQUEST-KAFKA default" "$BASE_DEPS"
  if grep -qi -- 'kafka' "$STUB_CURL_LOG"; then
    fail_test "T-REQUEST-KAFKA default request unexpectedly includes kafka"
  fi
  assert_no_leftovers "T-REQUEST-KAFKA default"

  setup_case
  export FAKE_APP_NAME=app
  run_script --name app --package-name com.example.app --no-kafka
  assert_dependency_request "T-REQUEST-KAFKA --no-kafka" "$BASE_DEPS"
  if grep -qi -- 'kafka' "$STUB_CURL_LOG"; then
    fail_test "T-REQUEST-KAFKA --no-kafka request unexpectedly includes kafka"
  fi
  assert_no_leftovers "T-REQUEST-KAFKA --no-kafka"

  setup_case
  export FAKE_APP_NAME=app
  run_script --name app --package-name com.example.app --kafka
  assert_dependency_request "T-REQUEST-KAFKA --kafka" "$KAFKA_DEPS"
  assert_no_leftovers "T-REQUEST-KAFKA --kafka"
  return 0
}

test_request_encoding() {
  setup_case
  local name="my_app-2" pkg="com.Example_2._inner" arg
  export FAKE_APP_NAME="$name"
  run_script --name "$name" --package-name "$pkg"
  assert_status 0 "T-REQUEST-ENCODING"
  assert_stub_calls curl 1 "T-REQUEST-ENCODING"
  load_args "$STUB_CURL_LOG"
  assert_data_field "baseDir=$name" "T-REQUEST-ENCODING baseDir"
  assert_data_field "artifactId=$name" "T-REQUEST-ENCODING artifactId"
  assert_data_field "name=$name" "T-REQUEST-ENCODING name"
  assert_data_field "packageName=$pkg" "T-REQUEST-ENCODING packageName"
  assert_data_field "dependencies=$BASE_DEPS" "T-REQUEST-ENCODING dependencies"
  assert_arg_count --data-urlencode 9 "T-REQUEST-ENCODING nine form fields"
  assert_arg_count 'https://start.spring.io/starter.tgz' 1 "T-REQUEST-ENCODING endpoint"
  for arg in "${ARGS[@]}"; do
    case "$arg" in
      http://*)
        fail_test "T-REQUEST-ENCODING insecure URL argument: $arg"
        ;;
      https://*)
        [ "$arg" = 'https://start.spring.io/starter.tgz' ] || \
          fail_test "T-REQUEST-ENCODING URL assembled from user values: $arg"
        ;;
    esac
  done
  assert_dir_exists "$CWD/$name" "T-REQUEST-ENCODING target directory"
  assert_file_content "$CWD/$name/pom.xml" "staged-app" "T-REQUEST-ENCODING staged content"
  assert_eq "$(ls -A "$CWD")" "$name" "T-REQUEST-ENCODING cwd contains only target"
  assert_no_leftovers "T-REQUEST-ENCODING"
  return 0
}

test_download_fail() {
  setup_case
  export FAKE_APP_NAME=app
  export FAKE_CURL_EXIT=22
  run_script --name app --package-name com.example.app
  assert_status 4 "T-DOWNLOAD-FAIL curl exit"
  assert_stderr_error "T-DOWNLOAD-FAIL curl exit"
  assert_contains_ci "$STDERR" 'download|archive' "T-DOWNLOAD-FAIL curl exit reason"
  assert_stub_calls curl 1 "T-DOWNLOAD-FAIL curl exit"
  assert_stub_calls tar 0 "T-DOWNLOAD-FAIL curl exit"
  assert_path_absent "$CWD/app" "T-DOWNLOAD-FAIL curl exit target"
  assert_cwd_empty "T-DOWNLOAD-FAIL curl exit"
  assert_no_leftovers "T-DOWNLOAD-FAIL curl exit"

  setup_case
  export FAKE_APP_NAME=app
  export FAKE_CURL_EMPTY=1
  run_script --name app --package-name com.example.app
  assert_status 4 "T-DOWNLOAD-FAIL empty archive"
  assert_stderr_error "T-DOWNLOAD-FAIL empty archive"
  assert_contains_ci "$STDERR" 'download|archive' "T-DOWNLOAD-FAIL empty archive reason"
  assert_stub_calls curl 1 "T-DOWNLOAD-FAIL empty archive"
  assert_stub_calls tar 0 "T-DOWNLOAD-FAIL empty archive"
  assert_path_absent "$CWD/app" "T-DOWNLOAD-FAIL empty archive target"
  assert_cwd_empty "T-DOWNLOAD-FAIL empty archive"
  assert_no_leftovers "T-DOWNLOAD-FAIL empty archive"
  return 0
}

test_extract_fail() {
  setup_case
  export FAKE_APP_NAME=app
  export FAKE_TAR_EXIT=1
  run_script --name app --package-name com.example.app
  assert_status 5 "T-EXTRACT-FAIL tar exit"
  assert_stderr_error "T-EXTRACT-FAIL tar exit"
  assert_contains_ci "$STDERR" 'extract|archive|directory' "T-EXTRACT-FAIL tar exit reason"
  assert_stub_calls curl 1 "T-EXTRACT-FAIL tar exit"
  assert_stub_calls tar 1 "T-EXTRACT-FAIL tar exit"
  assert_path_absent "$CWD/app" "T-EXTRACT-FAIL tar exit target"
  assert_cwd_empty "T-EXTRACT-FAIL tar exit"
  assert_no_leftovers "T-EXTRACT-FAIL tar exit"

  setup_case
  export FAKE_APP_NAME=app
  export FAKE_MISSING_ROOT=1
  run_script --name app --package-name com.example.app
  assert_status 5 "T-EXTRACT-FAIL missing root"
  assert_stderr_error "T-EXTRACT-FAIL missing root"
  assert_contains_ci "$STDERR" 'extract|archive|directory|expected' "T-EXTRACT-FAIL missing root reason"
  assert_stub_calls curl 1 "T-EXTRACT-FAIL missing root"
  assert_stub_calls tar 1 "T-EXTRACT-FAIL missing root"
  assert_path_absent "$CWD/app" "T-EXTRACT-FAIL missing root target"
  assert_cwd_empty "T-EXTRACT-FAIL missing root"
  assert_no_leftovers "T-EXTRACT-FAIL missing root"
  return 0
}

test_cleanup_interrupt() {
  local signal
  for signal in TERM INT; do
    setup_case
    export FAKE_APP_NAME=app
    export FAKE_CURL_SIGNAL="$signal"
    run_script --name app --package-name com.example.app
    [ "$LAST_STATUS" -ne 0 ] || fail_test "T-CLEANUP-INTERRUPT $signal download expected non-zero exit"
    assert_stub_calls curl 1 "T-CLEANUP-INTERRUPT $signal download"
    assert_stub_calls tar 0 "T-CLEANUP-INTERRUPT $signal download"
    assert_path_absent "$CWD/app" "T-CLEANUP-INTERRUPT $signal download target"
    assert_cwd_empty "T-CLEANUP-INTERRUPT $signal download"
    assert_no_leftovers "T-CLEANUP-INTERRUPT $signal download"
  done

  setup_case
  export FAKE_APP_NAME=app
  export FAKE_TAR_SIGNAL=TERM
  run_script --name app --package-name com.example.app
  [ "$LAST_STATUS" -ne 0 ] || fail_test "T-CLEANUP-INTERRUPT TERM extraction expected non-zero exit"
  assert_stub_calls curl 1 "T-CLEANUP-INTERRUPT TERM extraction"
  assert_stub_calls tar 1 "T-CLEANUP-INTERRUPT TERM extraction"
  assert_path_absent "$CWD/app" "T-CLEANUP-INTERRUPT TERM extraction target"
  assert_cwd_empty "T-CLEANUP-INTERRUPT TERM extraction"
  assert_no_leftovers "T-CLEANUP-INTERRUPT TERM extraction"
  return 0
}

test_followup_success() {
  setup_case
  export FAKE_APP_NAME=app
  export FAKE_CURL_EXIT=22
  run_script --name app --package-name com.example.app
  assert_status 4 "T-FOLLOWUP-SUCCESS first run failure"
  assert_path_absent "$CWD/app" "T-FOLLOWUP-SUCCESS target absent after failure"
  assert_cwd_empty "T-FOLLOWUP-SUCCESS first run"
  assert_no_leftovers "T-FOLLOWUP-SUCCESS first run"

  unset FAKE_CURL_EXIT
  run_script --name app --package-name com.example.app
  assert_status 0 "T-FOLLOWUP-SUCCESS second run"
  assert_dir_exists "$CWD/app" "T-FOLLOWUP-SUCCESS target after retry"
  assert_file_content "$CWD/app/pom.xml" "staged-app" "T-FOLLOWUP-SUCCESS staged content"
  assert_stub_calls curl 2 "T-FOLLOWUP-SUCCESS second run"
  assert_stub_calls tar 1 "T-FOLLOWUP-SUCCESS second run"
  assert_no_leftovers "T-FOLLOWUP-SUCCESS second run"

  run_script --name app --package-name com.example.app
  assert_status 3 "T-FOLLOWUP-SUCCESS rerun blocked by target"
  assert_stderr_error "T-FOLLOWUP-SUCCESS rerun"
  assert_stub_calls curl 2 "T-FOLLOWUP-SUCCESS rerun no network"
  assert_stub_calls tar 1 "T-FOLLOWUP-SUCCESS rerun no extraction"
  assert_file_content "$CWD/app/pom.xml" "staged-app" "T-FOLLOWUP-SUCCESS rerun preserves target"
  assert_no_leftovers "T-FOLLOWUP-SUCCESS rerun"
  return 0
}

write_unrelated_files() {
  mkdir -p "$CWD/other"
  printf 'notes-content\n' > "$CWD/notes.txt"
  printf 'keep\n' > "$CWD/other/keep.txt"
  printf 'hidden\n' > "$CWD/.env"
}

assert_unrelated_files_intact() {
  local label="$1"
  assert_file_content "$CWD/notes.txt" "notes-content" "$label notes.txt"
  assert_file_content "$CWD/other/keep.txt" "keep" "$label other/keep.txt"
  assert_file_content "$CWD/.env" "hidden" "$label .env"
}

test_unrelated_files() {
  local files

  setup_case
  write_unrelated_files
  export FAKE_APP_NAME=app
  run_script --name app --package-name com.example.app
  assert_status 0 "T-UNRELATED-FILES success run"
  assert_unrelated_files_intact "T-UNRELATED-FILES success run"
  files="$(cd "$CWD" && find . -type f | LC_ALL=C sort | tr '\n' ' ')"
  assert_eq "$files" "./.env ./app/pom.xml ./app/src/main/java/Marker.java ./notes.txt ./other/keep.txt " \
    "T-UNRELATED-FILES success file set"
  assert_no_leftovers "T-UNRELATED-FILES success run"

  setup_case
  write_unrelated_files
  export FAKE_APP_NAME=app
  export FAKE_CURL_EXIT=22
  run_script --name app --package-name com.example.app
  assert_status 4 "T-UNRELATED-FILES failure run"
  assert_unrelated_files_intact "T-UNRELATED-FILES failure run"
  assert_path_absent "$CWD/app" "T-UNRELATED-FILES failure target absent"
  files="$(cd "$CWD" && find . -type f | LC_ALL=C sort | tr '\n' ' ')"
  assert_eq "$files" "./.env ./notes.txt ./other/keep.txt " "T-UNRELATED-FILES failure file set"
  assert_no_leftovers "T-UNRELATED-FILES failure run"
  return 0
}

test_workdir() {
  setup_case
  local name="nested-app" nested="$CASE_ROOT/nested/deep/work"
  mkdir -p "$nested"
  CWD="$nested"
  export FAKE_APP_NAME="$name"
  run_script --name "$name" --package-name com.example.app
  assert_status 0 "T-WORKDIR"
  assert_dir_exists "$nested/$name" "T-WORKDIR target in nested cwd"
  assert_file_content "$nested/$name/pom.xml" "staged-app" "T-WORKDIR staged content"
  assert_contains "$STDOUT" "$nested/$name" "T-WORKDIR success path"
  assert_path_absent "$CASE_ROOT/$name" "T-WORKDIR not created at case root"
  assert_path_absent "$CASE_ROOT/nested/$name" "T-WORKDIR not created above nested cwd"
  assert_path_absent "$ROOT/$name" "T-WORKDIR not created in repository root"
  assert_no_leftovers "T-WORKDIR"
  return 0
}

test_success_output() {
  setup_case
  export FAKE_APP_NAME=app
  run_script --name app --package-name com.example.app
  assert_status 0 "T-SUCCESS-OUTPUT success"
  assert_contains "$STDOUT" "$CWD/app" "T-SUCCESS-OUTPUT stdout target path"
  assert_contains "$STDOUT" "bootstrap-sb:" "T-SUCCESS-OUTPUT stdout prefix"
  assert_empty "$STDERR" "T-SUCCESS-OUTPUT success stderr"
  assert_no_leftovers "T-SUCCESS-OUTPUT success"

  setup_case
  run_script --name Bad --package-name com.example.app
  assert_status 2 "T-SUCCESS-OUTPUT validation error"
  assert_empty "$STDOUT" "T-SUCCESS-OUTPUT validation stdout"
  assert_stderr_error "T-SUCCESS-OUTPUT validation error"

  setup_case
  export FAKE_APP_NAME=app
  export FAKE_CURL_EXIT=22
  run_script --name app --package-name com.example.app
  assert_status 4 "T-SUCCESS-OUTPUT download error"
  assert_empty "$STDOUT" "T-SUCCESS-OUTPUT download stdout"
  assert_stderr_error "T-SUCCESS-OUTPUT download error"
  assert_no_leftovers "T-SUCCESS-OUTPUT download error"
  return 0
}

test_regression() {
  local f changed existing_scripts
  for f in \
    "$ROOT/.opencode/README.md" \
    "$ROOT/.opencode/commands/deliver.md" \
    "$ROOT/.opencode/opencode.json" \
    "$ROOT/.opencode/agents/analyst-designer.md" \
    "$ROOT/.opencode/agents/coordinator.md" \
    "$ROOT/.opencode/agents/implementer.md" \
    "$ROOT/.opencode/agents/reviewer.md" \
    "$ROOT/.opencode/agents/tester.md"; do
    assert_file_exists "$f" "T-REGRESSION existing file"
  done
  assert_file_contains "$ROOT/.opencode/commands/deliver.md" 'agent: coordinator' "T-REGRESSION deliver agent"
  assert_file_contains "$ROOT/.opencode/commands/deliver.md" '$ARGUMENTS' "T-REGRESSION deliver arguments"
  assert_file_matches "$ROOT/.opencode/opencode.json" '"default_agent"[[:space:]]*:[[:space:]]*"coordinator"' "T-REGRESSION default agent"
  assert_file_contains "$ROOT/.opencode/README.md" 'coordinator' "T-REGRESSION README workflow"

  existing_scripts="bootstrap-tools.sh dev-factory.sh backend/install-skill.sh data-platform/install-skill.sh frontend/installSkill.sh"
  for f in $existing_scripts; do
    if [ -f "$ROOT/$f" ]; then
      bash -n "$ROOT/$f" || fail_test "T-REGRESSION existing script syntax broken: $f"
    fi
  done

  if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --verify HEAD >/dev/null 2>&1; then
    changed="$(git -C "$ROOT" diff --name-only HEAD -- \
      .opencode/README.md \
      .opencode/commands/deliver.md \
      .opencode/opencode.json \
      .opencode/agents \
      bootstrap-tools.sh \
      dev-factory.sh \
      backend/install-skill.sh \
      data-platform/install-skill.sh \
      frontend/installSkill.sh 2>/dev/null || true)"
    [ -z "$changed" ] || fail_test "T-REGRESSION existing tracked files modified: $changed"
  fi
  return 0
}

run_test() {
  local name="$1"
  shift
  local output
  if output="$("$@" 2>&1)"; then
    PASS=$((PASS + 1))
    printf 'ok - %s\n' "$name"
  else
    FAIL=$((FAIL + 1))
    printf 'not ok - %s\n' "$name"
    if [ -n "$output" ]; then
      printf '%s\n' "$output" | sed 's/^/  # /'
    fi
  fi
}

run_test 'T-CMD-1 [FR-1,NFR-4] command frontmatter/script ref/no curl/tar/deps' test_command_static
run_test 'T-CMD-2 [FR-2,FR-3] command prompt/validation/kafka/help instructions' test_command_prompts
run_test 'T-CMD-3 [FR-1,NFR-1] command quoting/delegation/failure reporting' test_command_delegation
run_test 'T-SCRIPT-SYNTAX [NFR-3] bash -n and portability constructs' test_script_syntax
run_test 'T-HELP [FR-7,NFR-3] --help and -h no side effects' test_help
run_test 'T-VALIDATION-NEG [FR-5,NFR-1,FR-7] invalid CLI/malicious values exit 2' test_validation_negative
run_test 'T-PREFLIGHT-EXISTS [FR-5,NFR-2] existing dir/file/symlink exit 3' test_preflight_exists
run_test 'T-REQUEST-DEFAULT [FR-4,FR-3,NFR-1] default request contract without Kafka' test_request_default
run_test 'T-REQUEST-KAFKA [FR-3,FR-4] --kafka/--no-kafka/default dependency selection' test_request_kafka
run_test 'T-REQUEST-ENCODING [FR-4,NFR-1] unusual valid values encoded as separate args' test_request_encoding
run_test 'T-DOWNLOAD-FAIL [FR-6,FR-7,NFR-2] curl failure/empty archive exit 4 cleanup' test_download_fail
run_test 'T-EXTRACT-FAIL [FR-6,FR-7,NFR-2] tar failure/missing root exit 5 cleanup' test_extract_fail
run_test 'T-CLEANUP-INTERRUPT [FR-6,NFR-2] TERM/INT cleanup without publish' test_cleanup_interrupt
run_test 'T-FOLLOWUP-SUCCESS [NFR-2] retry after failure then target-exists block' test_followup_success
run_test 'T-UNRELATED-FILES [FR-6,NFR-2] unrelated files unchanged' test_unrelated_files
run_test 'T-WORKDIR [NFR-3] nested working directory target placement' test_workdir
run_test 'T-SUCCESS-OUTPUT [FR-7] success stdout and errors stderr-only' test_success_output
run_test 'T-REGRESSION [FR-1,NFR-3] existing commands/agents/config/scripts intact' test_regression

if [ "$FAIL" -ne 0 ]; then
  printf '%d passed, %d failed\n' "$PASS" "$FAIL"
  exit 1
fi
printf 'All %d tests passed\n' "$PASS"
exit 0

#!/usr/bin/env bash
# Bootstrap a Spring Boot application from start.spring.io.
set -euo pipefail

ENDPOINT="https://start.spring.io/starter.tgz"
PROJECT_TYPE="maven-project"
LANGUAGE="java"
JAVA_VERSION="21"
GROUP_ID="com.example"
BASE_DEPENDENCIES="web,validation,data-jpa,postgresql,flyway,security,oauth2-resource-server,actuator"

usage() {
  cat <<'EOF'
Usage: bootstrap-sb.sh --name <name> --package-name <packageName> [--kafka | --no-kafka]
       bootstrap-sb.sh --help

Options:
  --name <name>           Application name (required); used as name, artifactId, baseDir, and target directory
  --package-name <pkg>    Java package name (required)
  --kafka                 Include the Kafka dependency
  --no-kafka              Exclude the Kafka dependency (default)
  -h, --help              Show this help and exit
EOF
}

die() {
  code="$1"
  shift
  printf 'bootstrap-sb: %s\n' "$*" >&2
  exit "$code"
}

name=""
package_name=""
kafka_flag=0
no_kafka_flag=0
include_kafka=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --name)
      if [ "$#" -lt 2 ]; then
        die 2 "option --name requires a value"
      fi
      name="$2"
      shift 2
      ;;
    --package-name)
      if [ "$#" -lt 2 ]; then
        die 2 "option --package-name requires a value"
      fi
      package_name="$2"
      shift 2
      ;;
    --kafka)
      kafka_flag=1
      shift
      ;;
    --no-kafka)
      no_kafka_flag=1
      shift
      ;;
    --*|-*)
      die 2 "unknown option: $1"
      ;;
    *)
      die 2 "unexpected argument: $1"
      ;;
  esac
done

if [ "$kafka_flag" -eq 1 ] && [ "$no_kafka_flag" -eq 1 ]; then
  die 2 "--kafka and --no-kafka are mutually exclusive"
fi

if [ "$kafka_flag" -eq 1 ]; then
  include_kafka=1
fi

if [ -z "$name" ]; then
  die 2 "missing required option: --name"
fi

if [ -z "$package_name" ]; then
  die 2 "missing required option: --package-name"
fi

if [[ ! "$name" =~ ^[a-z][a-z0-9_-]*$ ]]; then
  die 2 "invalid --name value: must match ^[a-z][a-z0-9_-]*$"
fi

if [[ ! "$package_name" =~ ^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$ ]]; then
  die 2 "invalid --package-name value: must match ^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$"
fi

target_dir="$PWD/$name"
if [ -e "$target_dir" ] || [ -L "$target_dir" ]; then
  die 3 "target already exists: $target_dir"
fi

tmp_dir=""
staging_dir=""

cleanup() {
  if [ -n "$staging_dir" ]; then
    rm -rf "$staging_dir" 2>/dev/null || true
  fi
  if [ -n "$tmp_dir" ]; then
    rm -rf "$tmp_dir" 2>/dev/null || true
  fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/bootstrap-sb.XXXXXX")"; then
  die 4 "failed to create temporary directory"
fi

if ! staging_dir="$(mktemp -d "$PWD/.bootstrap-sb.XXXXXX")"; then
  die 5 "failed to create staging directory"
fi

archive="$tmp_dir/starter.tgz"

dependencies="$BASE_DEPENDENCIES"
if [ "$include_kafka" -eq 1 ]; then
  dependencies="$dependencies,kafka"
fi

if ! curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL -f \
  -o "$archive" \
  --data-urlencode "type=$PROJECT_TYPE" \
  --data-urlencode "language=$LANGUAGE" \
  --data-urlencode "javaVersion=$JAVA_VERSION" \
  --data-urlencode "baseDir=$name" \
  --data-urlencode "groupId=$GROUP_ID" \
  --data-urlencode "artifactId=$name" \
  --data-urlencode "name=$name" \
  --data-urlencode "packageName=$package_name" \
  --data-urlencode "dependencies=$dependencies" \
  "$ENDPOINT"; then
  die 4 "download failed: could not retrieve the application archive"
fi

if [ ! -s "$archive" ]; then
  die 4 "download failed: received an empty archive"
fi

if ! tar -xzf "$archive" -C "$staging_dir"; then
  die 5 "extraction failed: could not extract the application archive"
fi

if [ ! -d "$staging_dir/$name" ]; then
  die 5 "extraction failed: archive does not contain expected directory '$name/'"
fi

if ! mv "$staging_dir/$name" "$target_dir"; then
  die 5 "failed to publish application to $target_dir"
fi

printf 'bootstrap-sb: created Spring Boot application at %s\n' "$target_dir"

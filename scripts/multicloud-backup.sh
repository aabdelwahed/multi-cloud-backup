#!/usr/bin/env bash
# No tracing or environment dumps: credentials must never be logged.
set +x
set -Eeuo pipefail
umask 077
usage() {
  echo 'Usage: multicloud-backup.sh backup|snapshots|check|deep-check|retention-preview'
  echo '       multicloud-backup.sh init aws|azure|gcs'
  echo '       multicloud-backup.sh restore aws|azure|gcs SNAPSHOT NEW_TARGET'
  echo '       multicloud-backup.sh retention-apply aws|azure|gcs --confirm'
}
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
cmd=${1:-}; [[ -n $cmd ]] || { usage; exit 2; }
[[ $cmd != --help && $cmd != -h ]] || { usage; exit 0; }
case "$cmd" in
  backup|snapshots|check|deep-check|retention-preview) [[ $# == 1 ]] || fail 'Unexpected arguments';;
  init) [[ $# == 2 ]] || fail 'Specify one provider';;
  restore) [[ $# == 4 ]] || fail 'Specify provider, snapshot and new target';;
  retention-apply) [[ $# == 3 && $3 == --confirm ]] || fail 'Explicit --confirm required';;
  *) usage; exit 2;;
esac
for bin in restic flock stat; do command -v "$bin" >/dev/null || fail "Missing dependency: $bin"; done
CONFIG=${MCB_CONFIG:-$HOME/.config/multi-cloud-backup/config.sh}
private_file() {
  [[ -f $1 && ! -L $1 && -O $1 && $(stat -c %a -- "$1") == 600 ]] || fail 'Config/credential file must be owned by the current user, regular, non-symlink and mode 600'
}
private_file "$CONFIG"
# shellcheck source=/dev/null
source "$CONFIG"
set +x
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/multi-cloud-backup
mkdir -p "$STATE"
chmod 700 "$STATE"
exec 9>"$STATE/run.lock"
flock -n 9 || fail 'Another local backup operation is running'
BACKUP_HOST=${BACKUP_HOST:-$(hostname)}
POLICY=(--keep-last 7 --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --keep-yearly 3)
run_provider() (
  local provider=$1 repo pass; shift
  case "$provider" in
    aws) repo=${AWS_REPO:-}; pass=${AWS_PASSWORD_FILE:-};;
    azure) repo=${AZURE_REPO:-}; pass=${AZURE_PASSWORD_FILE:-};;
    gcs) repo=${GCS_REPO:-}; pass=${GCS_PASSWORD_FILE:-};;
    *) fail 'Unknown provider';;
  esac
  [[ -n $repo && $repo != *CHANGE_ME* ]] || fail 'Repository not configured'
  case "$provider:$repo" in aws:s3:*|azure:azure:*|gcs:gs:*) ;; *) fail 'Wrong backend type';; esac
  private_file "$pass"
  [[ -s $pass ]] || fail 'Empty password file'
  unset RESTIC_PASSWORD RESTIC_PASSWORD_COMMAND RESTIC_REPOSITORY RESTIC_REPOSITORY_FILE
  export RESTIC_PASSWORD_FILE="$pass"
  # Keep credentials for unrelated clouds out of the Restic child process.
  case "$provider" in
    aws) unset AZURE_ACCOUNT_NAME AZURE_ACCOUNT_KEY GOOGLE_PROJECT_ID GOOGLE_APPLICATION_CREDENTIALS;;
    azure) unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN GOOGLE_PROJECT_ID GOOGLE_APPLICATION_CREDENTIALS;;
    gcs) unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AZURE_ACCOUNT_NAME AZURE_ACCOUNT_KEY;;
  esac
  restic -r "$repo" "$@"
)
all_providers() {
  local provider rc=0
  for provider in aws azure gcs; do
    printf '[%s] %s\n' "$(date -Is)" "$provider"
    if run_provider "$provider" "$@"; then
      printf '%s: OK\n' "$provider"
    else
      printf '%s: FAILED\n' "$provider" >&2
      rc=1
    fi
  done
  return "$rc"
}
case "$cmd" in
  backup)
    declare -p SOURCES >/dev/null 2>&1 || fail 'Set SOURCES array'
    ((${#SOURCES[@]} > 0)) || fail 'No backup paths'
    for path in "${SOURCES[@]}"; do [[ $path == /* && -e $path ]] || fail 'Source must be an existing absolute path'; done
    all_providers backup --host "$BACKUP_HOST" --tag multicloud -- "${SOURCES[@]}";;
  snapshots) all_providers snapshots;;
  check) all_providers check;;
  deep-check) all_providers check --read-data-subset=10%;;
  init) run_provider "$2" init;;
  retention-preview) all_providers forget --host "$BACKUP_HOST" --tag multicloud "${POLICY[@]}" --dry-run;;
  retention-apply) run_provider "$2" forget --host "$BACKUP_HOST" --tag multicloud "${POLICY[@]}" --prune;;
  restore)
    [[ $3 == latest || $3 =~ ^[a-fA-F0-9]{8,64}$ ]] || fail 'Invalid snapshot ID'
    [[ $4 == /* && ! -e $4 && ! -L $4 ]] || fail 'Restore target must be a new absolute path'
    mkdir -m 700 -- "$4"
    run_provider "$2" restore "$3" --host "$BACKUP_HOST" --tag multicloud --target "$4";;
esac

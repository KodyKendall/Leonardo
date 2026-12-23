#!/usr/bin/env bash
#
# test/backup_no_container_log.sh — the volume backup must not write its stream to disk.
#
#  The defect: step 2 streams each volume through `docker run ... tar czf -`. Docker's
#  default json-file driver ALSO saves a container's stdout, so the whole archive was
#  written to a log file on the host. On a box with a large uploads volume that log
#  reached 64 GB, filled the disk and stopped Postgres (2026-12-22).
#
# Runs the real script with stub docker/aws commands. No S3, no docker, no live app.
# Run: bash test/backup_no_container_log.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/bin/backups/cloud/2_backup_docker_volumes_to_s3.sh"
[ -f "$SCRIPT" ] || { echo "FATAL: $SCRIPT not found"; exit 2; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/bin"
export CALLS="$WORK/calls"; : > "$CALLS"
cat > "$WORK/bin/docker" <<'STUB'
#!/usr/bin/env bash
[ "$1" = run ] && echo "$*" >> "$CALLS"
[ "$1" = compose ] && echo /rails/storage   # where the app says it keeps uploads
exit 0
STUB
cat > "$WORK/bin/aws" <<'STUB'
#!/usr/bin/env bash
[ "${3:-}" = - ] && cat > /dev/null
exit 0
STUB
chmod +x "$WORK/bin/docker" "$WORK/bin/aws"

(cd "$WORK" && AWS_ACCESS_KEY_ID=stub PATH="$WORK/bin:$PATH" \
    bash "$SCRIPT" test-box s3://stub 20260101-000000) > "$WORK/out" 2>&1 \
    || { echo "FATAL: the script failed"; cat "$WORK/out"; exit 2; }

streams="$(grep -c -- 'tar czf -' "$CALLS")"
unlogged="$(grep -- 'tar czf -' "$CALLS" | grep -c -- '--log-driver none')"
echo "streaming containers: $streams, with logging off: $unlogged"
if [ "$streams" -eq 4 ] && [ "$unlogged" -eq 4 ]; then
    echo "ALL PASS"
else
    echo "FAILED: every streaming backup container needs --log-driver none"; cat "$CALLS"; exit 1
fi

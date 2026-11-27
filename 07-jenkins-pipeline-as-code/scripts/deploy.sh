#!/bin/sh
# Replace the staging container with a new image and roll back if it does not become ready.
# Usage: deploy.sh <image:tag>
#
# The previous image is read from the running container, so a rollback always returns
# to what was actually serving, not to what a file claims was serving.
set -eu
NEW_IMAGE="$1"
NAME="${STAGING_NAME:-deploylog-staging}"
PORT="${STAGING_PORT:-8090}"

ready() {
  i=0
  while [ "$i" -lt 30 ]; do
    if docker exec "$NAME" python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/readyz', timeout=2)" 2>/dev/null; then
      return 0
    fi
    i=$((i + 1))
    sleep 1
  done
  return 1
}

start() {
  docker rm -f "$NAME" >/dev/null 2>&1 || true
  docker run -d --name "$NAME" --restart unless-stopped \
    -p "127.0.0.1:${PORT}:8000" \
    -v deploylog-staging-data:/data \
    -e DATABASE_URL=sqlite:////data/deploylog.db \
    "$1" >/dev/null
}

PREVIOUS="$(docker inspect --format '{{.Config.Image}}' "$NAME" 2>/dev/null || true)"
echo "previous release: ${PREVIOUS:-none}"
echo "deploying:        $NEW_IMAGE"

start "$NEW_IMAGE"
if ready; then
  echo "deploy OK: $NEW_IMAGE is serving on port $PORT"
  exit 0
fi

echo "new release did not become ready, container log follows" >&2
docker logs --tail 50 "$NAME" >&2 || true

if [ -n "$PREVIOUS" ] && [ "$PREVIOUS" != "$NEW_IMAGE" ]; then
  echo "rolling back to $PREVIOUS" >&2
  start "$PREVIOUS"
  if ready; then
    echo "rollback OK: $PREVIOUS is serving again" >&2
  else
    echo "ROLLBACK FAILED: staging is down, manual action needed" >&2
  fi
else
  echo "no previous release to roll back to" >&2
fi
exit 1

#!/bin/sh
# Start the image, wait for /readyz from inside the container, then remove it.
# Usage: smoke_test.sh <image> <container-name>
set -eu
IMAGE="$1"; NAME="$2"

cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
cleanup

docker run -d --name "$NAME" -e DATABASE_URL=sqlite:////tmp/smoke.db "$IMAGE" >/dev/null

# The check runs inside the container, so it works whether Jenkins itself is in a container or not.
i=0
while [ "$i" -lt 20 ]; do
  if docker exec "$NAME" python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/readyz', timeout=2)" 2>/dev/null; then
    echo "smoke test passed"
    exit 0
  fi
  i=$((i + 1))
  sleep 1
done

echo "smoke test failed, container log follows" >&2
docker logs "$NAME" >&2
exit 1

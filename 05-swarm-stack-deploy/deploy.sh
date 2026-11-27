#!/usr/bin/env bash
# One entry point for the stack. Usage: ./deploy.sh <command>
set -Eeuo pipefail
cd "$(dirname "$0")"

ENV_FILE="${ENV_FILE:-.env.swarm}"
IMAGES_DIR="${IMAGES_DIR:-images}"

die() { echo "error: $*" >&2; exit 1; }

load_env() {
  [[ -f "$ENV_FILE" ]] || die "$ENV_FILE not found. Copy .env.swarm.example and edit it."
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
  APP_IMAGE="${APP_IMAGE:-swarm-demo:latest}"
  STACK_NAME="${STACK_NAME:-demo}"
  : "${DATA_DIR:?set DATA_DIR in $ENV_FILE}"
}

init_swarm_if_needed() {
  local state
  state="$(docker info --format '{{.Swarm.LocalNodeState}}' 2>/dev/null || echo inactive)"
  [[ "$state" == "active" ]] && return 0
  docker swarm init --advertise-addr "${SWARM_ADVERTISE_ADDR:-127.0.0.1}"
}

prepare_host() {
  # Bind mounts must exist and belong to the uid each image runs as:
  # postgres alpine = 70, pgadmin = 5050. Wrong ownership is the most common first-deploy failure.
  sudo mkdir -p "$DATA_DIR/postgres" "$DATA_DIR/pgadmin"
  sudo chown -R 70:70 "$DATA_DIR/postgres"
  sudo chown -R 5050:5050 "$DATA_DIR/pgadmin"
  docker node update --label-add demo.data=true "$(docker info --format '{{.Swarm.NodeID}}')" >/dev/null
}

build() { docker build -t "$APP_IMAGE" .; }

save_images() {
  mkdir -p "$IMAGES_DIR"
  docker pull postgres:18-alpine && docker pull dpage/pgadmin4:9
  docker save "$APP_IMAGE" postgres:18-alpine dpage/pgadmin4:9 | gzip > "$IMAGES_DIR/stack-images.tar.gz"
  sha256sum "$IMAGES_DIR/stack-images.tar.gz" > "$IMAGES_DIR/stack-images.tar.gz.sha256"
  echo "saved $IMAGES_DIR/stack-images.tar.gz"
}

load_images() {
  [[ -f "$IMAGES_DIR/stack-images.tar.gz" ]] || die "no archive in $IMAGES_DIR; run save-images on a machine with internet"
  sha256sum -c "$IMAGES_DIR/stack-images.tar.gz.sha256"
  gunzip -c "$IMAGES_DIR/stack-images.tar.gz" | docker load
}

stack_deploy() { docker stack deploy ${RESOLVE_IMAGE:+--resolve-image "$RESOLVE_IMAGE"} -c stack.yml "$STACK_NAME"; }

wait_healthy() {
  local i want have
  for i in $(seq 1 40); do
    read -r have want < <(docker service ls --filter "name=${STACK_NAME}_app" --format "{{.Replicas}}" | tr "/" " ") || true
    if [[ -n "${want:-}" && "$have" == "$want" ]]; then echo "app is up ($have/$want)"; return 0; fi
    sleep 5
  done
  docker service ps --no-trunc "${STACK_NAME}_app" || true
  die "app did not become healthy in time"
}

cmd="${1:-help}"
case "$cmd" in
  deploy)          load_env; init_swarm_if_needed; prepare_host; build; stack_deploy; wait_healthy ;;
  deploy-offline)  load_env; init_swarm_if_needed; prepare_host; load_images; RESOLVE_IMAGE=never stack_deploy; wait_healthy ;;
  save-images)     load_env; build; save_images ;;
  update-app)      load_env; build
                   docker service update --image "$APP_IMAGE" --env-add "APP_VERSION=${APP_VERSION:-1}" "${STACK_NAME}_app"
                   wait_healthy ;;
  rollback)        load_env; docker service rollback "${STACK_NAME}_app" ;;
  status)          load_env; docker stack services "$STACK_NAME"; docker stack ps "$STACK_NAME" ;;
  logs)            load_env; docker service logs --tail 100 -f "${STACK_NAME}_${2:-app}" ;;
  remove)          load_env; docker stack rm "$STACK_NAME"; echo "data kept in $DATA_DIR" ;;
  *) cat <<USAGE
Usage: ./deploy.sh <command>
  deploy          build the image, prepare data folders, deploy the stack
  deploy-offline  same, but load images from $IMAGES_DIR (no registry or internet needed)
  save-images     build and export all images to $IMAGES_DIR with a checksum
  update-app      rebuild and roll the app service (start-first, rollback on failure)
  rollback        return the app service to its previous spec
  status          services and tasks
  logs [service]  follow logs (default: app)
  remove          remove the stack, keep the data
USAGE
  ;;
esac

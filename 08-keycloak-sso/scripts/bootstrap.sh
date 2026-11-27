#!/bin/sh
# One-time setup after the first "docker compose up -d".
# Sets the client secret and creates three demo users, all from values in .env,
# so no password or secret is stored in the realm file that goes to Git.
set -eu
cd "$(dirname "$0")/.."
[ -f .env ] || { echo "ERROR: .env not found (cp .env.example .env)" >&2; exit 1; }
# shellcheck source=/dev/null
set -a; . ./.env; set +a

: "${KC_ADMIN_PASSWORD:?}" "${GRAFANA_OAUTH_SECRET:?}" "${DEMO_USER_PASSWORD:?}"
for v in "$KC_ADMIN_PASSWORD" "$GRAFANA_OAUTH_SECRET" "$DEMO_USER_PASSWORD"; do
  [ "$v" != "change-me" ] || { echo "ERROR: replace every change-me value in .env first" >&2; exit 1; }
done

kc() { docker compose exec -T keycloak /opt/keycloak/bin/kcadm.sh "$@"; }

echo "waiting for Keycloak"
i=0
until kc config credentials --server http://localhost:8080 --realm master \
        --user "${KC_ADMIN:-admin}" --password "$KC_ADMIN_PASSWORD" >/dev/null 2>&1; do
  i=$((i + 1))
  [ "$i" -lt 60 ] || { echo "ERROR: Keycloak did not accept the admin login within 2 minutes" >&2; exit 1; }
  sleep 2
done

echo "setting the secret of client grafana"
CLIENT_ID="$(kc get clients -r demo -q clientId=grafana --fields id --format csv --noquotes | tr -d '\r')"
[ -n "$CLIENT_ID" ] || { echo "ERROR: client grafana not found, was the realm imported?" >&2; exit 1; }
kc update "clients/$CLIENT_ID" -r demo -s "secret=$GRAFANA_OAUTH_SECRET"

create_user() {  # username, first name, role
  if [ -n "$(kc get users -r demo -q "username=$1" -q exact=true --fields id --format csv --noquotes | tr -d '\r')" ]; then
    echo "user $1 already exists, left unchanged"
    return
  fi
  kc create users -r demo -s "username=$1" -s enabled=true \
     -s "email=$1@example.com" -s emailVerified=true -s "firstName=$2" -s lastName=Demo >/dev/null
  kc set-password -r demo --username "$1" --new-password "$DEMO_USER_PASSWORD" --temporary
  kc add-roles -r demo --uusername "$1" --rolename "$3"
  echo "created $1 with role $3"
}

create_user alice Alice grafana-admin
create_user bob   Bob   grafana-editor
create_user carol Carol grafana-viewer

echo
echo "Done. Open http://localhost:3000 and choose \"Sign in with Keycloak\"."
echo "Each demo user must set a new password at first login."

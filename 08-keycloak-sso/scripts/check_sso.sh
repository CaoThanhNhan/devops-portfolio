#!/bin/sh
# Smoke checks that need no browser. Exit code 1 if any check fails.
set -u
FAILED=0
ok()   { echo "OK    $*"; }
fail() { echo "FAIL  $*"; FAILED=1; }

DISCOVERY="$(curl -fsS --max-time 5 http://localhost:8080/realms/demo/.well-known/openid-configuration 2>/dev/null || true)"
if [ -n "$DISCOVERY" ]; then ok "Keycloak realm demo publishes its OpenID configuration"
else fail "Keycloak realm demo is not reachable on localhost:8080"; fi

case "$DISCOVERY" in
  *'"issuer":"http://localhost:8080/realms/demo"'*) ok "issuer is the public address" ;;
  *) fail "issuer is not http://localhost:8080/realms/demo (check KC_HOSTNAME)" ;;
esac

if curl -fsS --max-time 5 http://localhost:3000/api/health >/dev/null 2>&1; then ok "Grafana is healthy"
else fail "Grafana is not reachable on localhost:3000"; fi

# Grafana must send the browser to Keycloak with the right client and redirect URI.
LOCATION="$(curl -sS --max-time 5 -o /dev/null -w '%{redirect_url}' http://localhost:3000/login/generic_oauth 2>/dev/null || true)"
case "$LOCATION" in
  http://localhost:8080/realms/demo/protocol/openid-connect/auth*client_id=grafana*) ok "Grafana redirects the login to Keycloak" ;;
  *) fail "Grafana login does not redirect to Keycloak (got: ${LOCATION:-nothing})" ;;
esac
case "$LOCATION" in
  *code_challenge_method=S256*) ok "PKCE is in use" ;;
  *) fail "PKCE challenge missing from the login redirect" ;;
esac

exit "$FAILED"

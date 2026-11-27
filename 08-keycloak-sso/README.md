# 08. Single sign-on with Keycloak

Keycloak as the identity provider for Grafana, using OpenID Connect. Users sign in once at Keycloak, and their Keycloak role decides whether they are an Admin, Editor or Viewer in Grafana. A user without one of the three roles is refused.

Internal tools tend to collect their own local accounts: one password per tool, and nobody removes them when a person leaves. Central login fixes that, and it is a common request in on-premises environments.

## What it shows

| Area | Implementation |
|---|---|
| Identity provider | Keycloak 26 with PostgreSQL, realm imported from a file at start-up |
| Protocol | OpenID Connect authorization code flow with PKCE, confidential client |
| Role mapping | Realm roles `grafana-admin`, `grafana-editor`, `grafana-viewer` sent in a `roles` claim and mapped to Grafana roles; strict mode refuses everyone else |
| Realm hardening | Brute-force protection, 12-character password policy, self-registration off, 5-minute access tokens, login and admin events recorded |
| Secrets | Client secret and user passwords come from `.env` through `scripts/bootstrap.sh`; the realm file in Git contains neither |
| Operations | `scripts/check_sso.sh` verifies the discovery document, issuer, Grafana health, login redirect and PKCE without a browser |
| Fallback | Grafana keeps one local admin for the case where Keycloak is down |

## Login flow

```
Browser                    Grafana :3000                   Keycloak :8080
   | 1. open Grafana            |                               |
   |--------------------------->|                               |
   | 2. redirect to Keycloak (client_id, code_challenge)        |
   |<---------------------------|                               |
   | 3. sign in ----------------------------------------------->|
   | 4. redirect back with a one-time code                      |
   |<-----------------------------------------------------------|
   | 5. code ------------------>| 6. code + secret + verifier ->|
   |                            |<-- 7. ID token, access token -|
   |                            | 8. read "roles", pick Admin, Editor or Viewer
   | 9. session cookie          |
   |<---------------------------|
```

Steps 2 to 4 go through the browser, so they use the public address `localhost:8080`. Steps 6 and 7 are server to server and use the compose network name `keycloak:8080`. Getting these two addresses right is the usual first obstacle, and it is why `KC_HOSTNAME` is fixed while back-channel requests are allowed to use the internal name.

## Run it

Needs Docker Engine or Docker Desktop. Ports 3000 and 8080 must be free (stop project 07 first, it also uses 8080).

```bash
cp .env.example .env            # replace every change-me value
docker compose up -d
sh scripts/bootstrap.sh         # sets the client secret, creates alice, bob and carol
sh scripts/check_sso.sh
```

Open http://localhost:3000 and choose **Sign in with Keycloak**.

| User | Keycloak role | Grafana role |
|---|---|---|
| alice | grafana-admin | Admin |
| bob | grafana-editor | Editor |
| carol | grafana-viewer | Viewer |

All three start with the password from `DEMO_USER_PASSWORD` and must change it at first login. The Keycloak admin console is at http://localhost:8080.

## Drills

| Drill | How | Expected result |
|---|---|---|
| Change a role | In Keycloak, give carol `grafana-editor`, sign out and in again | Carol is an Editor; nothing was changed in Grafana |
| Offboarding | Disable bob in Keycloak | Bob cannot sign in again; his Grafana session ends when it next refreshes |
| No role | Create a user without any `grafana-*` role and sign in | Grafana refuses the login |
| Brute force | Enter a wrong password for alice six times | Keycloak locks the account temporarily; the attempts appear under Events |
| Identity provider down | `docker compose stop keycloak` | SSO login fails; the local Grafana admin from `.env` still works |
| Wrong redirect URI | Change `redirectUris` in the client to port 3001 | Keycloak shows "Invalid parameter: redirect_uri", the most common SSO error |

## Design decisions

- **Roles live in Keycloak, not in Grafana.** Access is granted and removed in one place, and the same roles can later serve other tools.
- **Strict role mapping.** Without it, any user of the realm would become a Viewer. Access should be something a person is given.
- **PKCE even for a confidential client.** It costs nothing and protects the authorization code if it is intercepted.
- **No secrets in the realm export.** A realm file with user passwords or a client secret is a credential leak once it reaches Git.
- **A local break-glass admin.** When the identity provider is down, someone must still be able to reach the dashboards that explain why.

## From lab to production

This lab uses `start-dev` over HTTP. A production setup changes the following:

- `start` instead of `start-dev`, with TLS at Keycloak or at a reverse proxy, and `KC_PROXY_HEADERS` set to match the proxy.
- A real hostname in `KC_HOSTNAME`, the same one in every redirect URI.
- At least two Keycloak nodes and a database with backups; the realm configuration managed by Terraform or `keycloak-config-cli` instead of a one-time import.
- Multi-factor authentication for admin roles, and login through the company directory (LDAP or another identity provider) instead of local users.
- Client secret in a secret store, rotated on a schedule.
- The Keycloak admin console not reachable from the internet.

## Results to record

- Screenshots: Keycloak login page, Grafana showing each of the three roles, the refused login
- Time to onboard a new tool behind the same realm (for example Jenkins from project 07): [X] minutes
- Number of drills run with a written note of what happened: [N]

## Verification status

Checked: `docker compose config` accepts the compose file, the realm file is valid JSON, both scripts pass a shell syntax check.

Not yet run: the stack itself. The Keycloak hostname settings, the role claim mapping and the `kcadm.sh` commands in `bootstrap.sh` are written from the documented behaviour of Keycloak 26 and Grafana 11 and still have to be proven by a real login. Run `scripts/check_sso.sh` and the six drills before describing this project in an interview.

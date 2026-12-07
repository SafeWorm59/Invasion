#!/usr/bin/env bash
set -euo pipefail
ROOT=/c/Users/Mae/Downloads/Invasion/builds/validation/rollback-harness/workspace
WEB=/c/Users/Mae/Downloads/Invasion/builds/web
export INVASION_DEPLOY_DIR=/c/Users/Mae/Downloads/Invasion/builds/validation/rollback-harness/state
export INVASION_HTTP_PORT=18082
export TMPDIR=/c/Users/Mae/Downloads/Invasion/builds/validation/rollback-harness/tmp
A=1111111111111111111111111111111111111111
B=2222222222222222222222222222222222222222
C=3333333333333333333333333333333333333333
for SHA in "$A" "$B" "$C"; do
  if docker image inspect "invasion-web:$SHA" >/dev/null 2>&1; then echo "Refusing to replace existing validation image $SHA" >&2; exit 87; fi
done
for SHA in "$A" "$B" "$C"; do
  if docker image inspect "invasion-web:$SHA" >/dev/null 2>&1; then echo "Existing tag conflict: $SHA" >&2; exit 87; fi
done
bash "$ROOT/scripts/deploy/deploy.sh" "$A" "$WEB"
H1=$(curl --fail --silent http://127.0.0.1:18082/health)
test "$H1" = "revision=$A"
bash "$ROOT/scripts/deploy/deploy.sh" "$B" "$WEB"
H2=$(curl --fail --silent http://127.0.0.1:18082/health)
test "$H2" = "revision=$B"
bash "$ROOT/scripts/deploy/rollback.sh" "$A"
H3=$(curl --fail --silent http://127.0.0.1:18082/health)
test "$H3" = "revision=$A"
cp "$ROOT/deploy/nginx.conf" "$ROOT/deploy/nginx.conf.good"
printf 'server { invalid_directive; }\n' > "$ROOT/deploy/nginx.conf"
set +e
bash "$ROOT/scripts/deploy/deploy.sh" "$C" "$WEB"
BAD_STATUS=$?
set -e
mv "$ROOT/deploy/nginx.conf.good" "$ROOT/deploy/nginx.conf"
H4=$(curl --fail --silent http://127.0.0.1:18082/health)
CURRENT=$(cat "$INVASION_DEPLOY_DIR/.current-image")
printf 'DEPLOY_A_HEALTH=%s\nDEPLOY_B_HEALTH=%s\nMANUAL_ROLLBACK_HEALTH=%s\nFAILED_DEPLOY_EXIT=%s\nFAILED_DEPLOY_RESTORED_HEALTH=%s\nRECORDED_CURRENT_SHA=%s\n' "$H1" "$H2" "$H3" "$BAD_STATUS" "$H4" "$CURRENT"
test "$BAD_STATUS" -eq 1
test "$H4" = "revision=$A"
test "$CURRENT" = "$A"
export IMAGE_TAG="$A"
docker compose --project-name invasion-rollback-test --project-directory "$INVASION_DEPLOY_DIR" -f "$INVASION_DEPLOY_DIR/compose.yaml" down --remove-orphans
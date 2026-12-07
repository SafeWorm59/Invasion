#!/usr/bin/env bash
set -euo pipefail

TARGET_SHA="${1:?usage: rollback.sh COMMIT_SHA}"
DEPLOY_DIR="${INVASION_DEPLOY_DIR:-$HOME/invasion-deploy}"
HTTP_PORT="${INVASION_HTTP_PORT:-8080}"
CURRENT_IMAGE_FILE="$DEPLOY_DIR/.current-image"
STARTED_AT="$(date +%s)"

if [[ ! "$TARGET_SHA" =~ ^[0-9a-f]{40}$ ]]; then
	printf 'Expected a full lowercase Git commit SHA, got: %s\n' "$TARGET_SHA" >&2
	exit 2
fi
if [[ ! -s "$CURRENT_IMAGE_FILE" ]]; then
	printf 'No current deployment SHA is recorded in %s\n' "$CURRENT_IMAGE_FILE" >&2
	exit 2
fi
PREVIOUS_SHA="$(cat "$CURRENT_IMAGE_FILE")"
if ! docker image inspect "invasion-web:$TARGET_SHA" >/dev/null 2>&1; then
	printf 'Image invasion-web:%s is not present on this server.\n' "$TARGET_SHA" >&2
	exit 2
fi

export INVASION_HTTP_PORT="$HTTP_PORT"
export IMAGE_TAG="$TARGET_SHA"
docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" up -d --force-recreate

healthy=false
for attempt in $(seq 1 3); do
	if curl --fail --silent "http://127.0.0.1:$HTTP_PORT/health" >/dev/null; then
		healthy=true
		break
	fi
	sleep 1
done
if [[ "$healthy" != true ]]; then
	printf 'Rollback health check failed; restoring prior deployment %s.\n' "$PREVIOUS_SHA" >&2
	export IMAGE_TAG="$PREVIOUS_SHA"
	docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" up -d --force-recreate
	exit 1
fi

printf '%s\n' "$TARGET_SHA" > "$CURRENT_IMAGE_FILE"
printf 'ROLLBACK_DEPLOYED_SHA=%s\n' "$TARGET_SHA"
printf 'ROLLBACK_DURATION_SECONDS=%s\n' "$(( $(date +%s) - STARTED_AT ))"

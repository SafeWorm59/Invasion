#!/usr/bin/env bash
set -euo pipefail

COMMIT_SHA="${1:?usage: deploy.sh COMMIT_SHA WEB_EXPORT_DIRECTORY}"
WEB_EXPORT_DIR="${2:?usage: deploy.sh COMMIT_SHA WEB_EXPORT_DIRECTORY}"
DEPLOY_DIR="${INVASION_DEPLOY_DIR:-$HOME/invasion-deploy}"
HTTP_PORT="${INVASION_HTTP_PORT:-8080}"
IMAGE_NAME="invasion-web"
NEW_IMAGE="$IMAGE_NAME:$COMMIT_SHA"
CURRENT_IMAGE_FILE="$DEPLOY_DIR/.current-image"
DEPLOY_STARTED_AT="$(date +%s)"

if [[ ! "$COMMIT_SHA" =~ ^[0-9a-f]{40}$ ]]; then
	printf 'Expected a full lowercase Git commit SHA, got: %s\n' "$COMMIT_SHA" >&2
	exit 2
fi
if [[ ! -s "$WEB_EXPORT_DIR/index.html" ]]; then
	printf 'Web export is missing index.html: %s\n' "$WEB_EXPORT_DIR" >&2
	exit 2
fi
command -v docker >/dev/null
docker compose version >/dev/null

BUILD_CONTEXT="$(mktemp -d)"
trap 'rm -rf "$BUILD_CONTEXT"' EXIT
mkdir -p "$BUILD_CONTEXT/web" "$DEPLOY_DIR"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$SCRIPT_DIR/../../deploy/Dockerfile" "$BUILD_CONTEXT/Dockerfile"
cp "$SCRIPT_DIR/../../deploy/nginx.conf" "$BUILD_CONTEXT/nginx.conf"
cp -a "$WEB_EXPORT_DIR/." "$BUILD_CONTEXT/web/"
printf 'revision=%s\n' "$COMMIT_SHA" > "$BUILD_CONTEXT/health.txt"
install -m 0644 "$SCRIPT_DIR/../../deploy/compose.yaml" "$DEPLOY_DIR/compose.yaml"

PREVIOUS_SHA=""
if [[ -s "$CURRENT_IMAGE_FILE" ]]; then
	PREVIOUS_SHA="$(cat "$CURRENT_IMAGE_FILE")"
	if [[ ! "$PREVIOUS_SHA" =~ ^[0-9a-f]{40}$ ]]; then
		printf 'Invalid previous commit SHA in %s\n' "$CURRENT_IMAGE_FILE" >&2
		exit 2
	fi
fi

docker build \
	--build-arg "INVASION_REVISION=$COMMIT_SHA" \
	--label "org.opencontainers.image.revision=$COMMIT_SHA" \
	--label "org.opencontainers.image.source=https://github.com/SafeWorm59/Invasion" \
	-t "$NEW_IMAGE" \
	-f "$BUILD_CONTEXT/Dockerfile" \
	"$BUILD_CONTEXT"

export INVASION_HTTP_PORT="$HTTP_PORT"
export IMAGE_TAG="$COMMIT_SHA"
if ! docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" up -d --force-recreate; then
	if [[ -n "$PREVIOUS_SHA" ]]; then
		export IMAGE_TAG="$PREVIOUS_SHA"
		docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" up -d --force-recreate || true
	else
		docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" down || true
	fi
	exit 1
fi

healthy=false
for attempt in $(seq 1 3); do
	if curl --fail --silent --show-error "http://127.0.0.1:$HTTP_PORT/health" >/dev/null; then
		healthy=true
		break
	fi
	sleep 1
done

if [[ "$healthy" != true ]]; then
	printf 'Health check failed for %s; restoring previous image.\n' "$NEW_IMAGE" >&2
	if [[ -n "$PREVIOUS_SHA" ]]; then
		export IMAGE_TAG="$PREVIOUS_SHA"
		docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" up -d --force-recreate
	else
		docker compose --project-name invasion-rollback-test --project-directory "$DEPLOY_DIR" -f "$DEPLOY_DIR/compose.yaml" down
	fi
	exit 1
fi

printf '%s\n' "$COMMIT_SHA" > "$CURRENT_IMAGE_FILE"
printf 'DEPLOYED_IMAGE=%s\n' "$NEW_IMAGE"
printf 'DEPLOYED_COMMIT=%s\n' "$(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$NEW_IMAGE")"
printf 'HEALTH_URL=http://127.0.0.1:%s/health\n' "$HTTP_PORT"
printf 'DEPLOYMENT_DURATION_SECONDS=%s\n' "$(( $(date +%s) - DEPLOY_STARTED_AT ))"

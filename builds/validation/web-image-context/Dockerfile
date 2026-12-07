FROM nginx/nginx-unprivileged:1-alpine3.24@sha256:2f67b750ab262c5821e067286dd0dc1adaee0ee8418fbe4956e751ac614b668a

ARG INVASION_REVISION=local-diagnostic

LABEL org.opencontainers.image.title="Invasion Web" \
      org.opencontainers.image.description="Godot Web export for Invasion" \
      org.opencontainers.image.revision="${INVASION_REVISION}"

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY web/ /usr/share/nginx/html/
COPY health.txt /usr/share/nginx/html/health.txt

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/health || exit 1

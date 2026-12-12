# Mirror of docker.io/nginxinc/nginx-unprivileged (no changes; runs as uid 101 on port 8080). Serves the portal page of
# platform-infra (.charts/portal). Bump VERSION, merge, CI pushes and opens the infra tag PR.
ARG VERSION=1.31.7-alpine-slim
FROM docker.io/nginxinc/nginx-unprivileged:${VERSION}
LABEL org.opencontainers.image.source="https://github.com/Pepper178/platform-images"

#!/bin/bash
# Dubyx — bring the running server up to date with origin/main.
# Run as root on the EC2 host. GitHub Actions calls it through AWS SSM on every
# push to main; it can also be run by hand:
#
#   sudo bash /opt/dubyx/deploy/update.sh          # only what changed
#   sudo FORCE=1 bash /opt/dubyx/deploy/update.sh  # rebuild everything
#
# deploy/.env, deploy/portal/ and the Docker volumes (database, uploads) are
# never touched.
set -euo pipefail

APP_DIR="${APP_DIR:-/opt/dubyx}"
cd "$APP_DIR"

OLD=$(git rev-parse HEAD)
git fetch --quiet origin main
git reset --quiet --hard origin/main
NEW=$(git rev-parse HEAD)
echo "==> $OLD -> $NEW"

changed() {
  [ "${FORCE:-}" = 1 ] && return 0
  [ "$OLD" != "$NEW" ] && ! git diff --quiet "$OLD" "$NEW" -- "$@"
}

cd deploy
set -a; . ./.env; set +a

if changed admin-portal deploy/Dockerfile.portal || [ ! -f portal/index.html ]; then
  echo "==> Building the admin portal and staff web app"
  rm -rf portal.new && mkdir -p portal.new
  docker build -q -f Dockerfile.portal --target export \
    --output "type=local,dest=$APP_DIR/deploy/portal.new" \
    --build-arg "VITE_API_URL=/api" "$APP_DIR"
  # Caddy bind-mounts ./portal, so swap the contents, not the directory
  mkdir -p portal
  find portal -mindepth 1 -delete
  cp -a portal.new/. portal/
  rm -rf portal.new
fi

if changed backend deploy/Dockerfile deploy/docker-compose.yml; then
  echo "==> Rebuilding and restarting the API (schema changes apply on start)"
  docker compose up -d --build api
fi

if changed deploy/Caddyfile deploy/docker-compose.yml; then
  echo "==> Reloading Caddy"
  docker compose up -d caddy
  docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile || docker compose restart caddy
fi

echo "==> Waiting for https://$DOMAIN/health"
for i in $(seq 1 40); do
  if curl -fsS -m 5 "https://$DOMAIN/health" >/dev/null 2>&1; then
    echo "==> Healthy. Deployed $(git -C "$APP_DIR" log -1 --format='%h %s')"
    docker image prune -f >/dev/null 2>&1 || true
    exit 0
  fi
  sleep 5
done
echo "!! API did not become healthy. Last API log lines:"
docker compose logs --tail 40 api
exit 1

#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Database URL required}"
: "${MIGRATION_DATABASE_URL:?Migration URL required}"
: "${JWT_SECRET:?JWT secret required}"
: "${ANALYTICS_SHARED_SECRET:?Internal service secret required}"
export PORT="${PORT:-10000}" REDIS_HOST=127.0.0.1 REDIS_PORT=6379
export CORS_ORIGIN="${RENDER_EXTERNAL_URL:-http://localhost:10000}"
export BACKEND_API_URL=http://127.0.0.1:4002/api/v1 ANALYTICS_SERVICE_URL=http://127.0.0.1:8002
export NODE_OPTIONS="${NODE_OPTIONS:---max-old-space-size=96}"
DATABASE_URL="$MIGRATION_DATABASE_URL" node_modules/.bin/prisma migrate deploy --schema=backend/prisma/schema.prisma
unset MIGRATION_DATABASE_URL
# Only seed a new, empty synthetic database. Never rotate existing user passwords on a restart.
if [[ "${ALLOW_DEMO_SEED:-false}" == true ]]; then
    users=$(node --input-type=module -e 'import { PrismaClient } from "@prisma/client"; const p=new PrismaClient(); try { console.log(await p.user.count()); } finally { await p.$disconnect(); }')
    if [[ "$users" == 0 ]]; then CLOUD_DEMO=true node_modules/.bin/tsx backend/prisma/seed.ts; fi
fi
unset DEMO_PASSWORD ALLOW_DEMO_SEED
pids=()
cleanup(){ trap - EXIT; for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; wait || true; }
trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT
redis-server --bind 127.0.0.1 --save "" --appendonly no --maxmemory 24mb --maxmemory-policy noeviction & pids+=($!)
/opt/python/bin/uvicorn analytics.main:app --host 127.0.0.1 --port 8002 & pids+=($!)
/opt/python/bin/python -m analytics.worker_daemon & pids+=($!)
(cd backend && PORT=4002 HOST=127.0.0.1 node dist/server.js) & pids+=($!)
(cd frontend && node ../node_modules/next/dist/bin/next start --hostname 127.0.0.1 --port 3002) & pids+=($!)
for uri in http://127.0.0.1:8002/health/live http://127.0.0.1:4002/api/v1/health/ready http://127.0.0.1:4002/api/v1/openapi.json http://127.0.0.1:4002/docs/ http://127.0.0.1:3002/; do
  ready=false
  for i in $(seq 1 90); do
    if curl -fsS --max-time 5 "$uri" >/dev/null; then ready=true; break; fi
    sleep 1
  done
  [[ "$ready" == true ]] || exit 1
done
caddy run --config docker/Caddyfile.render --adapter caddyfile & pids+=($!)
wait -n "${pids[@]}"
exit 1

#!/bin/sh
# Container start-up: build connection URLs from host:port pairs when given (Render private
# services), apply migrations (retrying while MySQL starts), optionally seed demo data, start.
set -eu

if [ -n "${DATABASE_HOSTPORT:-}" ]; then
  export DATABASE_URL="$(node -e '
    const [host, port] = process.env.DATABASE_HOSTPORT.split(":");
    const url = new URL("mysql://localhost");
    url.username = process.env.DATABASE_USER;
    url.password = process.env.DATABASE_PASSWORD;
    url.hostname = host;
    url.port = port;
    url.pathname = `/${process.env.DATABASE_NAME}`;
    process.stdout.write(url.toString());
  ')"
fi

if [ -n "${AI_SERVICE_HOSTPORT:-}" ]; then
  export AI_SERVICE_URL="http://${AI_SERVICE_HOSTPORT}"
fi

attempt=1
until npx prisma migrate deploy; do
  if [ "$attempt" -ge 30 ]; then
    echo "Database migrations failed after 30 attempts" >&2
    exit 1
  fi
  attempt=$((attempt + 1))
  sleep 2
done

if [ "${SEED_DEMO_DATA:-false}" = "true" ]; then
  # Give the AI service up to a minute so the demo startups get real rubric assessments.
  i=0
  until wget -q -O /dev/null "${AI_SERVICE_URL:-http://localhost:8000}/health" || [ "$i" -ge 30 ]; do
    i=$((i + 1)); sleep 2
  done
  ALLOW_DEMO_SEED=true SEED_IF_EMPTY=true node dist-seed/prisma/seed.js || echo "Demo seed failed; continuing without it" >&2
fi

exec node dist/server.js

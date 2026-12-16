#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
cleanup() {
  docker logs web || true
  docker logs backend || true
  docker rm -f web backend || true
  docker network rm omypic-ci || true
  rm -rf "$tmp"
}
trap cleanup EXIT
cat > "$tmp/env" <<'EOF'
AWS_ACCESS_KEY_ID=ci-placeholder
AWS_SECRET_ACCESS_KEY=ci-placeholder
AWS_REGION=ap-northeast-2
AWS_S3_BUCKET_NAME=ci-test
AWS_EC2_METADATA_DISABLED=true
CORS_ORIGINS=http://localhost:5173
FRONTEND_URL=http://localhost:5173
NAVER_REDIRECT_URI=http://localhost:8000/naver/callback
GOOGLE_REDIRECT_URI=http://localhost:8000/google/callback
GEMINI_API_KEYS=ci-placeholder
REDIS_URL=redis://localhost:6379/0
CELERY_RESULT_BACKEND=redis://localhost:6379/1
WIT_AI_API_KEY=test_key
MONGODB_URL=mongodb://localhost:27017
EOF
docker network create omypic-ci
docker run --rm omypic-api:ci sh -ec 'test "$(id -u)" != 0; ffmpeg -version; celery --version; ! command -v pip'
docker run --rm omypic-web:ci sh -ec 'test ! -e /app/node_modules; ! command -v nginx; caddy validate --config /etc/caddy/Caddyfile'
docker run --rm omypic-api:ci python -c '
from pydub import AudioSegment
import io
buf = io.BytesIO()
AudioSegment.silent(duration=500).export(buf, format="mp3", bitrate="64k")
buf.seek(0)
assert len(AudioSegment.from_file(buf)) >= 400
'
# Bypass database initialization and the scheduled user reset during CI.
docker run --rm --env-file "$tmp/env" omypic-api:ci python -c 'import main, tasks.audio_tasks, services.ai_script, services.ai_test; main.app.openapi()'
docker run -d --network omypic-ci --name backend --env-file "$tmp/env" omypic-api:ci \
  uvicorn main:app --host 0.0.0.0 --port 8000 --lifespan off
docker run -d --network omypic-ci --name web -p 127.0.0.1:8080:80 omypic-web:ci
set -x
url=http://127.0.0.1:8080
curl -fsS --retry 20 --retry-all-errors --retry-delay 2 "$url/openapi.json" -o "$tmp/api"
jq -e '.paths | keys | any(startswith("/api/"))' "$tmp/api"
curl -fsS "$url/" -o "$tmp/index"
curl -fsS -D "$tmp/headers" "$url/auth/login" -o "$tmp/login"
cmp "$tmp/index" "$tmp/login"
grep -qi '^cache-control: no-cache' "$tmp/headers"
asset=$(grep -oE '/assets/[^"]+\.js' "$tmp/index" | head -1)
curl -fsS "$url$asset" -o "$tmp/app.js"
test -s "$tmp/app.js"
test "$(curl -sS -o /dev/null -w '%{http_code}' "$url/assets/missing.js")" = 404

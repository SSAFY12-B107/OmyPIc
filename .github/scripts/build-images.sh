#!/usr/bin/env bash
set -euo pipefail

labels=(
  --label "org.opencontainers.image.source=$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"
  --label "org.opencontainers.image.revision=$GITHUB_SHA"
)
docker build "${labels[@]}" -t omypic-web:ci Frontend
docker build "${labels[@]}" -t omypic-api:ci Backend
bash .github/scripts/smoke-images.sh

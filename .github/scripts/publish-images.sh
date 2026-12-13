#!/usr/bin/env bash
set -euo pipefail

export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -rf "$DOCKER_CONFIG"' EXIT
printf '%s' "$GHCR_TOKEN" | docker login ghcr.io -u "$GITHUB_ACTOR" --password-stdin
unset GHCR_TOKEN

publish() {
  local source=$1 repo="ghcr.io/${GITHUB_REPOSITORY_OWNER,,}/omypic-$2"
  local tag="$repo:$GITHUB_SHA" expected digest
  expected=$(docker image inspect --format '{{.Id}}' "$source")
  test "$(docker image inspect --format '{{.Architecture}}' "$source")" = arm64
  docker tag "$source" "$tag"
  docker push "$tag"
  docker image rm "$tag" "$source"
  docker pull --platform linux/arm64 "$tag"
  test "$(docker image inspect --format '{{.Id}}' "$tag")" = "$expected"
  digest=$(docker image inspect --format '{{index .RepoDigests 0}}' "$tag")
  [[ "$digest" == "$repo"@sha256:* ]]
  echo "Verified $digest"
  echo "- `$digest`" >> "$GITHUB_STEP_SUMMARY"
}

publish omypic-web:ci frontend
publish omypic-api:ci backend

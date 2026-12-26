#!/bin/sh
# Runs a command in the dart:stable container as your user. Usage: scripts/dart.sh dart test
# Set DART_IMAGE to test another SDK, for example DART_IMAGE=dart:3.5 scripts/dart.sh dart test
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$root/.dart_tool/home" "$root/.dart_tool/pub-cache"
exec docker run --rm --cpus=4 --memory=4g \
  --user "$(id -u):$(id -g)" \
  -e HOME=/app/.dart_tool/home -e PUB_CACHE=/app/.dart_tool/pub-cache \
  -v "$root":/app -w /app "${DART_IMAGE:-dart:stable}" "$@"

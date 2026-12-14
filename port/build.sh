#!/bin/bash
# Entry point: build the port inside an arm64 Debian bookworm container.
# Usage: port/build.sh [gl4es|test|mygui|openmw|all]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="morrowind-dds-build"

ENGINE="${CONTAINER_ENGINE:-$(command -v podman >/dev/null && echo podman || echo docker)}"
"$ENGINE" build --platform linux/arm64 -f "$ROOT/port/Containerfile" -t "$IMAGE" "$ROOT/port"
# Run as the calling user, so build output in the mounted checkout stays
# theirs (the image's default 501:20 only matches a typical Mac account).
"$ENGINE" run --rm --platform linux/arm64 \
    --user "$(id -u):$(id -g)" \
    -v "$ROOT":/src \
    -w /src \
    -e OPENMW_JOBS="${OPENMW_JOBS:-4}" \
    "$IMAGE" \
    /src/port/scripts/build-in-container.sh "${1:-all}"

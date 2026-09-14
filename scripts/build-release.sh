#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-dev}"
PLATFORM="${LIBMPV_PLATFORM:-linux/amd64}"
ARCHIVE_ARCH="${PLATFORM##*/}"
ARTIFACT_NAME="lzc-libmpv-linux-${ARCHIVE_ARCH}-${VERSION}"
TEMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "${TEMP_DIR}"
}
trap cleanup EXIT

mkdir -p "${ROOT_DIR}/dist"

cache_args=()
if [[ -n "${BUILDX_CACHE_FROM:-}" ]]; then
    cache_args+=(--cache-from "${BUILDX_CACHE_FROM}")
fi
if [[ -n "${BUILDX_CACHE_TO:-}" ]]; then
    cache_args+=(--cache-to "${BUILDX_CACHE_TO}")
fi

docker buildx build \
    --platform "${PLATFORM}" \
    --target artifact \
    --output "type=local,dest=${TEMP_DIR}/output" \
    "${cache_args[@]}" \
    "${ROOT_DIR}"

libmpv_soname="$(find "${TEMP_DIR}/output/lzc-libmpv-linux-${ARCHIVE_ARCH}/lib" \
    -name 'libmpv.so.2' -print -quit)"
test -n "${libmpv_soname}"
test -e "${libmpv_soname}"
tar --zstd -C "${TEMP_DIR}/output" -cf "${ROOT_DIR}/dist/${ARTIFACT_NAME}.tar.zst" \
    "lzc-libmpv-linux-${ARCHIVE_ARCH}"

(
    cd "${ROOT_DIR}/dist"
    sha256sum "${ARTIFACT_NAME}.tar.zst" > "${ARTIFACT_NAME}.tar.zst.sha256"
)

printf 'Created %s\n' "${ROOT_DIR}/dist/${ARTIFACT_NAME}.tar.zst"

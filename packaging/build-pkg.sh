#!/bin/bash
# Build a binary Arch Linux package for krustyvman from the current working
# tree (including uncommitted changes).
#
# Usage: packaging/build-pkg.sh [extra makepkg args]
#   e.g. packaging/build-pkg.sh --nocheck     # skip the test suite
#        packaging/build-pkg.sh -i            # build, then install with pacman
#
# Run from anywhere; the script locates the repo root automatically.

set -euo pipefail

NAME="krustyvman"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${REPO_ROOT}/packaging/build"

# Single source of truth for the version: the app crate's Cargo.toml.
VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "${REPO_ROOT}/crates/krustyvman-app/Cargo.toml" | head -1)"
if [[ -z "${VERSION}" ]]; then
    echo "error: could not read version from crates/krustyvman-app/Cargo.toml" >&2
    exit 1
fi

mkdir -p "${BUILD_DIR}"
rm -f "${BUILD_DIR}/${NAME}-"*.tar.gz

echo "==> Creating source tarball for ${NAME} ${VERSION} (excluding .git and target/)"
tar -czf "${BUILD_DIR}/${NAME}-${VERSION}.tar.gz" \
    --exclude='./.git' \
    --exclude='./target' \
    --exclude='./packaging/build' \
    --transform "s,^\.,${NAME}-${VERSION}," \
    -C "${REPO_ROOT}" .

echo "==> Writing PKGBUILD (pkgver=${VERSION})"
sed "s/^pkgver=.*/pkgver=${VERSION}/" "${REPO_ROOT}/packaging/PKGBUILD" > "${BUILD_DIR}/PKGBUILD"

echo "==> Running makepkg"
cd "${BUILD_DIR}"
makepkg -sf "$@"

PKG="$(find "${BUILD_DIR}" -maxdepth 1 -name "${NAME}-${VERSION}-*.pkg.tar.*" ! -name '*-debug-*' | sort | tail -1)"
echo ""
echo "==> Done! Package: ${PKG}"
echo ""
echo "==> To install, run:"
echo "sudo pacman -U ${PKG}"

#!/usr/bin/env bash
set -euo pipefail

# Rebuild the release sources with the fixed Go standard library and x/net.
# renovate: datasource=github-releases depName=git-lfs/git-lfs
GIT_LFS_VERSION="3.8.1"
# renovate: datasource=github-releases depName=docker/buildx
BUILDX_VERSION="0.39.1"
# renovate: datasource=github-releases depName=docker/compose
COMPOSE_VERSION="5.8.1"

export CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS=-mod=mod
mkdir -p /out

checkout() {
  git clone --quiet --depth=1 --branch "v$2" "https://github.com/$1.git" "/src/$1"
  cd "/src/$1"
  # Keep newer upstream requirements when a release already includes the fix.
  local current
  current=$(go list -m -f '{{.Version}}' golang.org/x/net)
  if dpkg --compare-versions "${current#v}" lt 0.64.0; then
    go get golang.org/x/net@v0.64.0
  fi
}

checkout git-lfs/git-lfs "$GIT_LFS_VERSION"
make "bin/git-lfs-linux-$TARGETARCH" GIT_LFS_SHA="$(git rev-parse --short HEAD)"
install "bin/git-lfs-linux-$TARGETARCH" /out/git-lfs

checkout docker/buildx "$BUILDX_VERSION"
pkg=github.com/docker/buildx/version
GOARCH="$TARGETARCH" go build -trimpath -ldflags "-s -w -X $pkg.Version=v$BUILDX_VERSION -X $pkg.Revision=$(git rev-parse HEAD) -X $pkg.Package=github.com/docker/buildx" -o /out/docker-buildx ./cmd/buildx

checkout docker/compose "$COMPOSE_VERSION"
GOARCH="$TARGETARCH" make build VERSION="v$COMPOSE_VERSION" DESTDIR=/out

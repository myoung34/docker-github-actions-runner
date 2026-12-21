#!/usr/bin/env bash
set -euo pipefail

# Pinned tool versions, bumped by Renovate via the "# renovate:" comments.
# renovate: datasource=github-tags depName=aws/aws-cli
AWS_CLI_VERSION="2.43.3"
# renovate: datasource=github-releases depName=cli/cli
GH_CLI_VERSION="2.108.0"
# renovate: datasource=github-releases depName=PowerShell/PowerShell
PWSH_VERSION="7.7.1"
# renovate: datasource=github-releases depName=mikefarah/yq
YQ_VERSION="4.55.1"

function install_git() {
  ( apt-get install -y --no-install-recommends git \
   || apt-get install -t stable -y --no-install-recommends git )
}

# Ubuntu ships Pebble directly in the base layer, outside of apt.
function upgrade_base_pebble() {
  [[ -x /usr/bin/pebble ]] || return 0
  local current arch checksum archive
  current=$(/usr/bin/pebble version --client)
  dpkg --compare-versions "${current#v}" lt 1.33.5 || return 0
  arch=$(dpkg --print-architecture)
  case "$arch" in
    amd64) checksum=8cfb6d9cb44f63f30af5bbe662e0d5362f1c7911085e2e351c868fac11ca96f3 ;;
    arm64) checksum=2154f42de8dc8932ec483f53d9cdfb1365dff94d0be0447b419e6a275cb7a5b6 ;;
    *) echo "No verified Pebble release for $arch" >&2; return 1 ;;
  esac
  archive=/tmp/pebble.tar.gz
  curl -fsSL "https://github.com/canonical/pebble/releases/download/v1.33.5/pebble_v1.33.5_linux_${arch}.tar.gz" -o "$archive"
  echo "$checksum  $archive" | sha256sum -c -
  tar -xzf "$archive" -C /usr/bin pebble
}

function install_liblttng-ust() {
  if [[ $(apt-cache search -n liblttng-ust0 | awk '{print $1}') == "liblttng-ust0" ]]; then
    apt-get install -y --no-install-recommends liblttng-ust0
  fi

  if [[ $(apt-cache search -n liblttng-ust1 | awk '{print $1}') == "liblttng-ust1" ]]; then
    apt-get install -y --no-install-recommends liblttng-ust1
  fi
}

function install_aws-cli() {
  ( curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m)-${AWS_CLI_VERSION}.zip" -o "awscliv2.zip" \
    && unzip -q awscliv2.zip -d /tmp/ \
    && /tmp/aws/install \
    && rm awscliv2.zip \
  ) \
    || pip3 install --no-cache-dir awscli
}

function install_git-lfs() {
  install /opt/patched-tools/git-lfs /usr/local/bin/git-lfs
  git lfs install
}

function install_docker-cli() {
  apt-get install -y docker-ce-cli --no-install-recommends --allow-unauthenticated
}

function install_docker() {
  apt-get install -y docker-ce docker-ce-cli containerd.io --no-install-recommends --allow-unauthenticated
  install -D /opt/patched-tools/docker-buildx /usr/libexec/docker/cli-plugins/docker-buildx
  install -D /opt/patched-tools/docker-compose /usr/libexec/docker/cli-plugins/docker-compose

  echo -e '#!/bin/sh\ndocker compose --compatibility "$@"' > /usr/local/bin/docker-compose
  chmod +x /usr/local/bin/docker-compose

  sed -i 's/ulimit -Hn/# ulimit -Hn/g' /etc/init.d/docker
}

function install_container-tools() {
  if apt-get install -y --no-install-recommends podman buildah skopeo; then
    return 0
  fi

  apt-get -o Acquire::http::No-Cache=true update --error-on=any
  apt-get -o Acquire::http::No-Cache=true install -y --no-install-recommends podman buildah skopeo
}

function install_github-cli() {
  local DPKG_ARCH

  DPKG_ARCH="$(dpkg --print-architecture)"

  curl -fsSLo /tmp/ghcli.deb "https://github.com/cli/cli/releases/download/v${GH_CLI_VERSION}/gh_${GH_CLI_VERSION}_linux_${DPKG_ARCH}.deb"
  apt-get -y install /tmp/ghcli.deb
  rm /tmp/ghcli.deb
}

function install_yq() {
  local DPKG_ARCH

  DPKG_ARCH="$(dpkg --print-architecture)"

  curl -fsSL "https://github.com/mikefarah/yq/releases/download/v${YQ_VERSION}/yq_linux_${DPKG_ARCH}.tar.gz" -o /tmp/yq.tar.gz
  tar -xzf /tmp/yq.tar.gz -C /tmp
  mv "/tmp/yq_linux_${DPKG_ARCH}" /usr/local/bin/yq
}

function install_powershell() {
  local DPKG_ARCH

  DPKG_ARCH="$(dpkg --print-architecture)"

  curl -fsSL -o /tmp/powershell.tar.gz "https://github.com/PowerShell/PowerShell/releases/download/v${PWSH_VERSION}/powershell-${PWSH_VERSION}-linux-${DPKG_ARCH//amd64/x64}.tar.gz"
  mkdir -p /opt/powershell
  tar zxf /tmp/powershell.tar.gz -C /opt/powershell
  chmod +x /opt/powershell/pwsh
  ln -s /opt/powershell/pwsh /usr/bin/pwsh
}

function install_tools() {
  local function_name
  # shellcheck source=/dev/null
  source "$(dirname "${BASH_SOURCE[0]}")/config.sh"

  script_packages | while read -r package; do
    function_name="install_${package}"
    if declare -f "${function_name}" > /dev/null; then
      "${function_name}"
    else
      echo "No install script found for package: ${package}"
      exit 1
    fi
  done
}

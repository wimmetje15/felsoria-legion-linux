#!/usr/bin/env bash
# Install the build/runtime dependencies on Debian 12/13 or Ubuntu 24.04+.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y build-essential cmake git pkg-config \
  libboost-all-dev libssl-dev default-libmysqlclient-dev \
  zlib1g-dev libbz2-dev libreadline-dev libncurses-dev liblzma-dev \
  mariadb-server tmux curl unzip patch
echo "Dependencies installed. Next: scripts/build.sh [prefix]"

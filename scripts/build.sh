#!/usr/bin/env bash
# Configure, build and install the patched source.
#   usage: scripts/build.sh [install-prefix] [jobs]
# Run from the patched source root (the directory containing CMakeLists.txt).
set -euo pipefail
PREFIX="${1:-/opt/felsoria}"
JOBS="${2:-$(nproc)}"

[ -f CMakeLists.txt ] || { echo "Run this from the FelsoriaPlayerbot source root." >&2; exit 1; }
# The port renames Json/features.h -> Json/json_features.h; that file only exists once patched.
if [ ! -f src/server/game/Server/Json/json_features.h ]; then
  echo "ERROR: the Linux patch does not look applied." >&2
  echo "       Run: git apply -3 patches/felsoria-linux-debian13.patch" >&2
  exit 1
fi

mkdir -p build && cd build
cmake .. \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DTOOLS=0 \
  -DWITH_WARNINGS=0 \
  -DUSE_SCRIPTPCH=1 \
  -DUSE_COREPCH=1
make -j"$JOBS"
make install
echo
echo "Installed to $PREFIX (bin/, etc/). Next: scripts/install-data.sh <data-dir> <sql-dir>"

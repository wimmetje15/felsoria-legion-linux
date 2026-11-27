#!/usr/bin/env bash
# Configure, build and install the patched source.
#   usage: scripts/build.sh [install-prefix] [jobs]
# Run from the patched source root (the directory containing CMakeLists.txt).
set -euo pipefail
PREFIX="${1:-/opt/felsoria}"
JOBS="${2:-$(nproc)}"

[ -f CMakeLists.txt ] || { echo "Run this from the FelsoriaPlayerbot source root." >&2; exit 1; }
grep -q "felsoria-legion-linux" .linux-port-marker 2>/dev/null || {
  echo "WARNING: patches/felsoria-linux-debian13.patch does not look applied." >&2
  echo "         Apply it first: patch -p1 < patches/felsoria-linux-debian13.patch" >&2
}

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

#!/usr/bin/env bash
# Copy the extracted 7.3.5 (build 26972) game data and fix the bot-chat data layout.
#   usage: scripts/install-data.sh <Server/Data dir> [prefix]
set -euo pipefail
DATA_SRC="${1:?usage: $0 <Server/Data dir> [prefix]}"
PREFIX="${2:-/opt/felsoria}"

[ -d "$DATA_SRC/maps" ] || { echo "$DATA_SRC does not look like a Data directory (no maps/)" >&2; exit 1; }

mkdir -p "$PREFIX"
echo "Copying game data (this is ~12 GB, takes a few minutes)…"
rsync -a --info=progress2 "$DATA_SRC"/ "$PREFIX/data"/ || cp -a "$DATA_SRC"/. "$PREFIX/data"/

# The server resolves Felsoria.BotChat.DialogueFile relative to the bin directory.
ln -sfn "$PREFIX/data" "$PREFIX/bin/Data"

# BotTexts-V3.tsv ships next to the binaries after "make install"; the server expects it in data/.
if [ -f "$PREFIX/bin/Felsoria/BotTexts-V3.tsv" ]; then
  mkdir -p "$PREFIX/data/Felsoria"
  cp -n "$PREFIX/bin/Felsoria/BotTexts-V3.tsv" "$PREFIX/data/Felsoria/" || true
fi
echo "Game data installed. Next: scripts/install-service.sh <sql-dir>"

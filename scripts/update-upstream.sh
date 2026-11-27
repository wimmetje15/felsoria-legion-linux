#!/usr/bin/env bash
# Move this port to a newer upstream commit and regenerate the patch.
#
#   scripts/update-upstream.sh <new-upstream-commit|ref>     # try the move
#   scripts/update-upstream.sh --finish                      # after resolving conflicts
#
# The work tree lives in .work/upstream (gitignored) so conflicts can be resolved by hand.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
PATCH="$REPO_ROOT/patches/felsoria-linux-debian13.patch"
PIN="$REPO_ROOT/UPSTREAM"
WORK="$REPO_ROOT/.work/upstream"
UPSTREAM_URL=https://github.com/Felsoria/FelsoriaPlayerbot.git
BASE=$(awk -F= '/^commit=/{print $2}' "$PIN")

pin_update() { # $1 = new commit
  python3 - "$PIN" "$1" <<'PY'
import sys, datetime
path, new = sys.argv[1], sys.argv[2]
out, seen = [], False
for line in open(path):
    if line.startswith('commit='):
        out.append(f'commit={new}\n'); seen = True
    elif line.startswith('validated='):
        out.append(f'validated={datetime.date.today().isoformat()}\n')
    else:
        out.append(line)
open(path, 'w').writelines(out)
print(f'UPSTREAM: commit={new}')
PY
}

if [ "${1:-}" = "--finish" ]; then
  cd "$WORK"
  eval "$(git -C "$WORK" rev-parse --parseopt -- 2>/dev/null || true)" # no-op, keeps shellcheck quiet
  if [ -n "$(git -C "$WORK" diff --name-only --diff-filter=U)" ]; then
    echo "Nog onopgeloste conflicten:"; git -C "$WORK" diff --name-only --diff-filter=U; exit 1
  fi
  git -C "$WORK" add -A
  git -C "$WORK" -c user.name="${GIT_AUTHOR_NAME:-Felsoria Linux port}" \
                 -c user.email="${GIT_AUTHOR_EMAIL:-port@localhost}" \
                 commit -qm "Linux port on top of $(git -C "$WORK" rev-parse --short HEAD~1)"
  NEW=$(git -C "$WORK" rev-parse HEAD~1)
  git -C "$WORK" diff "$NEW" HEAD > "$PATCH"
  pin_update "$NEW"
  echo "Patch herschreven: $(git -C "$WORK" diff --shortstat "$NEW" HEAD)"
  echo "Controleer:  cd $WORK && git diff \"$NEW\" HEAD --stat | tail -1"
  echo "Daarna: bump de SQL/README, commit in deze repo en tag een nieuwe versie."
  exit 0
fi

NEW=${1:?usage: $0 <new-upstream-commit|ref>   (of --finish na het oplossen van conflicten)}
mkdir -p "$REPO_ROOT/.work"
if [ -d "$WORK/.git" ]; then
  git -C "$WORK" fetch -q origin "+refs/heads/*:refs/remotes/origin/*" --tags 2>/dev/null || true
else
  git clone -q "$UPSTREAM_URL" "$WORK"
fi
git -C "$WORK" fetch -q origin "$NEW" 2>/dev/null || true
git -C "$WORK" checkout -q --detach "$NEW"
TARGET=$(git -C "$WORK" rev-parse HEAD)
echo "Upstream: $BASE"
echo "Doel     : $TARGET ($(git -C "$WORK" log -1 --format='%ad %s' --date=short))"
if git -C "$WORK" merge-base --is-ancestor "$BASE" "$TARGET"; then echo "Fast-forward vanaf de gepinde commit: ja"; else echo "WAARSCHUWING: geen fast-forward (upstream is gerebased/geforceerd)"; fi

git -C "$WORK" switch -q -C linux-port "$TARGET"
if git -C "$WORK" apply -3 --whitespace=nowarn "$PATCH"; then
  echo "Patch toegepast zonder conflicten."
  git -C "$WORK" add -A
  git -C "$WORK" -c user.name="${GIT_AUTHOR_NAME:-Felsoria Linux port}" \
                 -c user.email="${GIT_AUTHOR_EMAIL:-port@localhost}" \
                 commit -qm "Linux port on top of ${TARGET:0:12}"
  git -C "$WORK" diff "$TARGET" HEAD > "$PATCH"
  pin_update "$TARGET"
  echo "Nieuwe patch: $(git -C "$WORK" diff --shortstat "$TARGET" HEAD)"
  echo "Volgende stappen:"
  echo "  1) controleer of de upstream-SQL-release bij $TARGET hoort (database-manifest.json)"
  echo "  2) werk UPSTREAM/sql_zip + README-testmatrix bij"
  echo "  3) bouw en test (scripts/build.sh) — pas daarna committen en taggen"
else
  echo
  echo "CONFLICTEN — los ze op in: $WORK"
  echo "  git -C \"$WORK\" status"
  echo "daarna: $0 --finish"
  exit 1
fi

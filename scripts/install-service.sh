#!/usr/bin/env bash
# Import the four databases, write the configs, and install a systemd unit.
#   usage: scripts/install-service.sh <sql-dir> [prefix]
# <sql-dir> must contain auth.sql, characters.sql, world.sql and hotfixes.sql
# from the upstream release matching your source commit.
set -euo pipefail
SQL_DIR="${1:?usage: $0 <sql-dir> [prefix]}"
PREFIX="${2:-/opt/felsoria}"
DB_USER=felsoria
PW_FILE="$PREFIX/.db_pass"
IP="$(hostname -I | awk '{print $1}')"

for f in auth characters world hotfixes; do
  [ -f "$SQL_DIR/$f.sql" ] || { echo "missing $SQL_DIR/$f.sql" >&2; exit 1; }
done

if [ ! -f "$PW_FILE" ]; then
  umask 077; openssl rand -hex 12 > "$PW_FILE"
fi
PW="$(cat "$PW_FILE")"

echo "Creating databases and the '$DB_USER' user (socket auth as root)…"
for db in auth characters world hotfixes; do
  mariadb -e "CREATE DATABASE IF NOT EXISTS \`$db\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;"
  mariadb -e "CREATE USER IF NOT EXISTS '$DB_USER'@'localhost' IDENTIFIED BY '$PW';
              GRANT ALL PRIVILEGES ON \`$db\`.* TO '$DB_USER'@'localhost';"
done
mariadb -e "FLUSH PRIVILEGES;"

for db in auth characters hotfixes world; do
  echo "Importing $db.sql ($(date +%H:%M:%S))…"
  mariadb --default-character-set=utf8mb4 "$db" < "$SQL_DIR/$db.sql"
done

echo "Writing configs…"
mkdir -p "$PREFIX/logs"
[ -f "$PREFIX/etc/worldserver.conf" ] || cp "$PREFIX/etc/worldserver.conf.dist" "$PREFIX/etc/worldserver.conf"
[ -f "$PREFIX/etc/bnetserver.conf" ] || cp "$PREFIX/etc/bnetserver.conf.dist" "$PREFIX/etc/bnetserver.conf"

python3 - "$PREFIX" "$PW" "$IP" <<'PY'
import re, sys
prefix, pw, ip = sys.argv[1], sys.argv[2], sys.argv[3]
w = f"{prefix}/etc/worldserver.conf"
s = open(w, newline='').read()
for pat, rep in [
    (r'^DataDir\s*=.*$', f'DataDir = "{prefix}/data"'),
    (r'^LogsDir\s*=.*$', f'LogsDir = "{prefix}/logs"'),
    (r'^LoginDatabaseInfo\s*=.*$', f'LoginDatabaseInfo = "127.0.0.1;3306;felsoria;{pw};auth"'),
    (r'^CharacterDatabaseInfo\s*=.*$', f'CharacterDatabaseInfo = "127.0.0.1;3306;felsoria;{pw};characters"'),
    (r'^HotfixDatabaseInfo\s*=.*$', f'HotfixDatabaseInfo = "127.0.0.1;3306;felsoria;{pw};hotfixes"'),
    (r'^WorldDatabaseInfo\s*=.*$', f'WorldDatabaseInfo = "127.0.0.1;3306;felsoria;{pw};world"'),
    (r'^BindIP\s*=.*$', 'BindIP = "0.0.0.0"'),
    (r'^Updates\.EnableDatabases\s*=.*$', 'Updates.EnableDatabases = 0'),
]:
    s = re.sub(pat, rep, s, flags=re.M)
open(w, 'w', newline='').write(s)

b = f"{prefix}/etc/bnetserver.conf"
s = open(b, newline='').read()
for pat, rep in [
    (r'^LogsDir\s*=.*$', f'LogsDir = "{prefix}/logs"'),
    (r'^LoginREST\.ExternalAddress\s*=.*$', f'LoginREST.ExternalAddress = "{ip}"'),
    (r'^LoginREST\.LocalAddress\s*=.*$', f'LoginREST.LocalAddress = "{ip}"'),
    (r'^BindIP\s*=.*$', 'BindIP = "0.0.0.0"'),
    (r'^LoginDatabaseInfo\s*=.*$', f'LoginDatabaseInfo = "127.0.0.1;3306;felsoria;{pw};auth"'),
]:
    s = re.sub(pat, rep, s, flags=re.M)
open(b, 'w', newline='').write(s)
print(f"configs written (LAN IP {ip})")
PY

mariadb -e "UPDATE auth.realmlist SET address='$IP', localAddress='$IP' WHERE id=1;"

echo "Installing systemd unit…"
cat > "$PREFIX/start-felsoria.sh" <<'SH'
#!/bin/bash
cd /opt/felsoria/bin || exit 1
tmux kill-session -t fbnet 2>/dev/null
tmux kill-session -t fworld 2>/dev/null
tmux new-session -d -s fbnet "./bnetserver -c /opt/felsoria/etc/bnetserver.conf"
sleep 3
tmux new-session -d -s fworld "./worldserver -c /opt/felsoria/etc/worldserver.conf"
SH
cat > "$PREFIX/stop-felsoria.sh" <<'SH'
#!/bin/bash
tmux send-keys -t fworld "server shutdown 5" Enter 2>/dev/null
sleep 8
tmux kill-session -t fworld 2>/dev/null
tmux kill-session -t fbnet 2>/dev/null
pkill -x worldserver 2>/dev/null; pkill -x bnetserver 2>/dev/null
exit 0
SH
chmod +x "$PREFIX/start-felsoria.sh" "$PREFIX/stop-felsoria.sh"

cat > /etc/systemd/system/felsoria.service <<'UNIT'
[Unit]
Description=Felsoria Legion 7.3.5 playerbot server
After=network-online.target mariadb.service
Wants=network-online.target
Requires=mariadb.service

[Service]
Type=forking
RemainAfterExit=yes
ExecStart=/opt/felsoria/start-felsoria.sh
ExecStop=/opt/felsoria/stop-felsoria.sh
TimeoutStartSec=90

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable felsoria
echo "Done. Start with: systemctl start felsoria && tmux attach -t fworld"

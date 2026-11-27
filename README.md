# FelsoriaPlayerbot — Linux server port (Legion 7.3.5, build 26972)

Upstream [Felsoria/FelsoriaPlayerbot](https://github.com/Felsoria/FelsoriaPlayerbot) is a
LegionCore 7.3.5 server with playerbots in the core, but it is **Windows/MSVC-only**: its CMake
PCH module only works with MSVC, headers rely on MSVC's transitive includes, and the code uses
plenty of MSVC-only idioms. The repo's own docs and CI are Windows-only.

This repository is the **Linux port**: a single patch series against the upstream source plus
scripted build/install steps. It has been built and started end-to-end on Debian 13.

| Component | Validated |
|---|---|
| OS | Debian 13 (trixie), gcc 14.2 |
| Boost | 1.83 (distro) |
| OpenSSL | 3.5.9 (distro) |
| MySQL client | MariaDB Connector/C 11.8 (`default-libmysqlclient-dev`) |
| Server DB | MariaDB 11.8 (MySQL 5.7-style dumps import cleanly) |
| Build | 100%, 0 errors, 0 warnings (`make -j6`, ~1.5–2 h on 6 cores) |
| Runtime | `World initialized in 0 minutes 18 seconds`, ports 1119/8081/8085, RSS ≈ 5.8 GB |
| Client login | **not tested** (needs the patched 7.3.5 build 26972 client) |

## What this patch does

`patches/felsoria-linux-debian13.patch` touches 1,243 files (~6,400 added lines):

* **CMake**: fix the broken `_BUILD_DIRECTIVE` quoting in `cmake/compiler/gcc/settings.cmake`,
  require `-std=c++17` (the core uses `std::remove_pointer_t`), and emulate MSVC's `/FI<pch>` by
  force-including the PCH header per target (the upstream PCH module is half Windows-only).
* **Real Linux bugs**: `src/server/game/Server/Json/features.h` shadows glibc's `<features.h>`
  (renamed to `json_features.h`), `AppenderConsole.cpp` tests `PLATFORM == TC_PLATFORM_WINDOWS`
  without including `CompilerDefs.h`, `PathfindingMgr.cpp` uses `GetSystemInfo()` (→
  `std::thread::hardware_concurrency()`) and an unguarded `<windows.h>`.
* **MSVC leakage**: ~1,200 files were missing standard `#include`s that MSVC pulls in transitively
  (`functional`, `atomic`, `mutex`, `chrono`, `vector`, `algorithm`, …), plus project headers
  (`Duration.h`, `ObjectDefines.h`).
* **MSVC extensions**: `Type& x = <temporary>` used ~50× (GCC rejects it), `sprintf_s`/`itoa`,
  backslash `#include` paths, `#include <json/…>` paths, `extern struct` definitions.

See [docs/PITFALLS.md](docs/PITFALLS.md) for the full list and the reasoning behind each fix.

## What you still need (not in this repo)

1. **Source**: upstream at the commit that matches your SQL release — check
   `database-manifest.json` inside the SQL ZIP (`source_commit`). For `felsoria-v2` that is
   `563e6a1ad9b934549d7afc79f1f2c5b082e58c44`.
2. **SQL**: `Felsoria-Developer-V2-SQL-<commit>.zip` from the upstream releases
   (`auth`, `characters`, `world` ≈ 545 MB, `hotfixes` ≈ 177 MB).
3. **Game data**: extracted `dbc`, `gt`, `maps`, `vmaps`, `mmaps` for 7.3.5 build 26972
   (≈ 12.6 GB). The upstream repack ships them inside `Felsoria-Repack-V1.rar` — note that this
   archive uses RAR5 `v6` compression, so **only real `unrar` ≥ 7 can extract it**; p7zip,
   bsdtar and unar all fail on it.
4. **Client**: Legion 7.3.5 build **26972**, patched (the server's TLS certificate is self-signed).
   Set `SET portal "<server-ip>"` in `WTF/Config.wtf`.

## Quick start

```bash
git clone https://github.com/Felsoria/FelsoriaPlayerbot.git felsoria
cd felsoria && git checkout 563e6a1ad9b934549d7afc79f1f2c5b082e58c44
patch -p1 < /path/to/patches/felsoria-linux-debian13.patch

sudo ../scripts/00-deps.sh                     # Debian/Ubuntu packages
../scripts/build.sh /opt/felsoria              # cmake + make -j$(nproc) + install
sudo ../scripts/install-data.sh /path/to/Server/Data /path/to/sql-dir
sudo ../scripts/install-service.sh             # MariaDB import, configs, systemd unit
```

Then:

```bash
systemctl start felsoria
tail -f /opt/felsoria/logs/Startup.log        # wait for "Project Felsoria (worldserver) ready..."
tmux attach -t fworld                          # server console: account create <email> <password>
```

## Two silent data requirements

The server starts without these, but bot chat stays broken:

* `data/Felsoria/BotTexts-V3.tsv` must exist (after `make install` it sits in `bin/Felsoria/`).
* `Felsoria.BotChat.DialogueFile` defaults to `./Data/Felsoria/BotChat-V5.tsv`, relative to the
  **bin** directory → `ln -s /opt/felsoria/data /opt/felsoria/bin/Data`.

## Licence

The patch and scripts are derivative work of GPL-2.0 code (FelsoriaPlayerbot / LegionCore) and are
released under the **GPL-2.0** as well. Upstream credits: NormalZero's LegionPlayerBot, LegionCore
and TrinityCore contributors.

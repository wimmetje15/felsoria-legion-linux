# Linux port: every pitfall and why it exists

The upstream project is developed with MSVC and `/FI<PCH header>`, which hides several classes of
errors. On GCC they surface one by one; this is the complete list as encountered.

## 1. Build system

* **`_BUILD_DIRECTIVE` quoting.** `cmake/compiler/gcc/settings.cmake` contained
  `add_definitions(-D_BUILD_DIRECTIVE='"${CMAKE_BUILD_TYPE}"')`, which reaches the compiler as
  `-D_BUILD_DIRECTIVE='"Release"'` — the macro expands to garbage and `GitRevision.cpp` fails with
  `expected ';' before '\x61736522'`. Fix: `add_compile_definitions(_BUILD_DIRECTIVE="${CMAKE_BUILD_TYPE}")`.
* **C++ standard.** The file also forced `-std=c++11`, but the core uses `std::remove_pointer_t`
  (C++14). Fix: `-std=c++17`.
* **PCH emulation.** The PCH module only adds the PCH translation unit for MSVC
  (`if (MSVC) list(INSERT PRIVATE_SOURCES 0 …PCH.cpp)`), but the GCC path still injects
  `-include <build-dir>/<name>PCH.h` where that file never exists → `fatal error: …PCH.h: No such
  file`. Two-part fix: force-include the *source* PCH header per target
  (`target_compile_options(<t> PRIVATE "-include" "${CMAKE_CURRENT_SOURCE_DIR}/${PRIVATE_PCH_HEADER}")`),
  which also restores the include order MSVC got from `/FI`.

## 2. Headers that only work on Windows

* **`src/server/game/Server/Json/features.h`** — a project header whose name collides with glibc's
  `<features.h>`. Once `src/server/game` is on the include path, glibc's own
  `bits/os_defines.h` picks up the *project* file, `__GLIBC_PREREQ` is never defined, and every
  translation unit explodes with ~47,000 `missing binary operator before token "("` errors. Fix:
  rename it to `json_features.h` and update the two includers.
* **`AppenderConsole.cpp`** used `#if PLATFORM == TC_PLATFORM_WINDOWS` without including
  `CompilerDefs.h`. On Linux both sides are 0/undefined, the comparison is true, and it tries to
  `#include <windows.h>`.
* **`<corecrt_math_defines.h>`** (MSVC CRT) in 6 files → `<cmath>` on Linux.
* **`<windows.h>`** in `PathfindingMgr.cpp` (needed `GetSystemInfo` and `CreateThread`:
  replaced by `std::thread` / `std::thread::hardware_concurrency()`).
* **`#include <json/reader.h>`** — the project's JSON library lives in `Server/Json`, and MSVC's
  case-insensitive lookup made `<json/x.h>` work. Fix: quote-includes relative to that directory.
* **Backslash includes** (`#include "..\..\src\server\game\Maps\MapManager.h"`) — 17 of them.

## 3. MSVC transitive includes

MSVC's standard library headers include much more than libstdc++'s. After the PCH emulation, ~1,200
files still missed includes for types they used (`std::function`, `std::atomic`, `std::mutex`,
`std::chrono`, `std::vector`, `std::set`, `std::for_each`, …) or project headers
(`Duration.h` for `Seconds`/`Minutes`, `ObjectDefines.h` for `MAKE_PAIR64`). Fix: insert the
matching `#include` after the first existing include (or after the include guard for fragment
headers).

> Beware of automated "case-insensitive include" fixes: rewriting `Common.h` to `common.h` because
> a file of that name exists somewhere in `dep/` breaks ~1,200 files. Only rewrite an include when
> the exact basename does not exist anywhere.

## 4. MSVC language extensions

* `Type& x = <temporary>;` — MSVC accepts binding a non-const reference to an rvalue; GCC does not.
  Occurred ~50× with `Position`, `ObjectGuid`, `NearUnitVec`, `PLAYERS::iterator`, …
* Functions taking `Position&` and then being called with `Position(...)` — the parameter became
  `Position const&`, and where the body needed a mutable object it now copies into a local.
* `sprintf_s(buffer, size, fmt, …)` → `snprintf(...)`, `itoa(v, buf, 10)` →
  `snprintf(buf, sizeof(buf), "%d", v)`.
* `extern struct X { … };` (definition with storage class) → `struct X { … };`.
* `nullptr` passed to a `bool` parameter (`isInLineOfSight(..., nullptr)`) → `false`.
* Taking the address of a temporary (`&player->GetPosition()`) → hoist into a local `Position`.

## 5. Runtime (non-build) gotchas

* **RAR5 `v6` archive**: the upstream repack cannot be extracted with p7zip ("Unsupported
  Method"), bsdtar ("Block checksum error") or unar ("Attempted to read more data than was
  available"). Build real `unrar` from `rarlab.com/rar/unrarsrc-7.1.10.tar.gz`.
* **The repack ships no SQL**: `Database/data` is a physical MySQL data directory (`.ibd`/`.frm`),
  not dumps. Use the SQL ZIP from the upstream release that matches your source commit.
* **Bot text files**: see README ("Two silent data requirements").
* **MariaDB is fine**: the dumps are MySQL 5.7 dumps without `utf8mb4_0900_*` collations, so no
  MySQL 8 exclusives are needed.

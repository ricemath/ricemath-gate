#!/bin/bash
# Build AdaCore gnatcheck 24.0 from source and install it in /opt/gnatcheck. There is no apt package and no Alire crate.
# Release 24.0 is the last one whose LKQL interpreter is pure Ada; later releases need the GraalVM worker.
# patch_libadalang.py corrects the lookup of runtime subunits such as s-dorepr.adb.
set -euo pipefail
W=/build/gnatcheck
O=/opt/gnatcheck
J=${J:-$(nproc)}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/src" "$O/bin" "$O/share"
cd "$W/src"
git clone -q --depth 1 -b 24.0 https://github.com/AdaCore/langkit.git langkit
git clone -q --depth 1 -b 24.0 https://github.com/AdaCore/langkit-query-language.git lkql
cd "$W"
uv venv -q -p 3.11 venv
uv pip install -q -p venv/bin/python -e src/langkit Mako==1.1.2 funcy==1.14 docutils==0.16
export ALIRE_SETTINGS_DIR="$W/alire"
alr -n toolchain --select gnat_native=14.2.1 gprbuild
alr -n init --lib gcdeps >/dev/null
cd gcdeps
alr -n with libadalang=24.0.0 langkit_support=24.0.0 libgpr2=24.0.0 gnatcoll=24.0.0 gnat_native=14.2.1
cd "$W"
# AdaSAT reads BUILD_MODE first, and its prod mode makes LTO-only objects that do not link.
unset BUILD_MODE
export LIBRARY_TYPE=static ADASAT_LIBRARY_TYPE=static ADASAT_BUILD_MODE=prof LIBADALANG_BUILD_MODE=prod \
  LANGKIT_SUPPORT_BUILD_MODE=prod LIBLKQLLANG_BUILD_MODE=prod LKQL_CHECKER_BUILD_MODE=prod
(cd src/lkql/lkql && "$W/venv/bin/python" manage.py generate --library-types=static --pass-off="emit railroad diagrams")
(cd gcdeps && alr -n build --stop-after=pre-build)
# Alire keeps the source two times (cache/releases and cache/builds). The compiler reads cache/builds, so patch each copy.
mapfile -t providers < <(find / -name libadalang-project_provider.adb -not -path '/proc/*' 2>/dev/null)
[ "${#providers[@]}" -gt 0 ] || { echo "libadalang 24.0.0 source not found" >&2; exit 1; }
for provider in "${providers[@]}"; do python3 "$HERE/patch_libadalang.py" "$provider"; done
(cd gcdeps && alr -n exec -- bash -c "export GPR_PROJECT_PATH=$W/src/lkql/lkql/build:\$GPR_PROJECT_PATH; \
  gprbuild -j$J -p -P $W/src/lkql/lkql_checker/lalcheck.gpr")
C=$W/src/lkql/lkql_checker
install -m 755 "$C/bin/gnatcheck" "$O/bin/gnatcheck"
strip "$O/bin/gnatcheck"
cp -a "$C/share/lkql" "$O/share/"
cp "$W/src/lkql/LICENSE"* "$O/" 2>/dev/null || true

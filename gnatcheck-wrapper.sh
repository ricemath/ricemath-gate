#!/bin/sh
# gnatcheck 24.0 wrapper. The binary finds share/lkql from its own path, so a symlink does not work.
# GNATCHECK_WORKER=gnatcheck selects its own Ada LKQL interpreter; the default worker needs GraalVM.
# GPR2 24 reads the GNAT version from the gcc beside gnatls. When the default gcc and gnat differ in version, that finds
# no Ada runtime. Then this process gets a folder first on PATH that joins gnatls, gcc-N and the real runtime.
O=/opt/gnatcheck
gl=$(command -v gnatls 2>/dev/null)
if [ -n "$gl" ]; then
  d=$(dirname "$gl")
  m=$("$gl" --version 2>/dev/null | sed -n '1s/^GNATLS \([0-9][0-9]*\).*/\1/p')
  g=$("$d/gcc" -dumpversion 2>/dev/null | cut -d. -f1)
  if [ -n "$m" ] && [ "$m" != "$g" ] && [ -x "$d/gcc-$m" ]; then
    t=$("$d/gcc-$m" -dumpmachine 2>/dev/null)
    r="$d/../lib/gcc/$t/$m"
    if [ -n "$t" ] && [ -d "$r/adalib" ]; then
      s="$O/gnat-shim/$m"
      mkdir -p "$s/bin" "$s/lib/gcc/$t" 2>/dev/null
      for l in "$s/bin/gnatls:$gl" "$s/bin/gcc:$d/gcc-$m" "$s/lib/gcc/$t/$m:$r"; do
        [ "$(readlink "${l%%:*}")" = "${l#*:}" ] || ln -sfn "${l#*:}" "${l%%:*}"
      done
      PATH="$s/bin:$PATH"; export PATH
    fi
  fi
fi
GNATCHECK_WORKER=gnatcheck exec "$O/bin/gnatcheck" "$@"

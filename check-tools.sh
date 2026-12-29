#!/bin/sh
# Print one version line for each tool a library gate needs; exit 1 and name every missing tool.
missing=""
check() {
  tool="$1"
  shift
  if command -v "$tool" >/dev/null 2>&1; then
    v=$("$tool" "$@" 2>&1 | head -n 1) || true
    printf '%s: %s\n' "$tool" "$v"
  else
    missing="$missing $tool"
  fi
}
for t in git curl unzip make file python3 gcc g++ gfortran clang clang-tidy cppcheck mvn perl cpanm xmllint; do
  check "$t" --version
done
check javac -version
check kotlinc -version
check swift --version
check php --version
php -m | grep -qx mbstring || missing="$missing php-mbstring"
check blood --version
check dotnet --version
check R --version
check octave --version
check mkoctfile --version
check cobc --version
check gprbuild --version
check gnatprove --version
check gnatcheck --version
check pyright --version
check mypy --version
check gnatformat --version
check alr --version
check fpm --version
check cargo --version
check rustfmt --version
check cargo-clippy --version
check go version
check gofumpt --version
check goimports -h
check staticcheck -version
check golangci-lint --version
check node --version
check eslint --version
check prettier --version
check tsc --version
check ruff --version
check maturin --version
check perlcritic --version
check perltidy --version
check mh_lint --version
check mh_style --version
check wine --version
check qemu-aarch64 --version
check aarch64-linux-gnu-gcc --version
check x86_64-w64-mingw32-gcc --version
# gnatcheck must find the runtime subunit s-dorepr.adb: without the libadalang patch this ends with "cannot find".
ada=$(mktemp -d)
mkdir "$ada/obj"
echo 'project T is for Object_Dir use "obj"; end T;' > "$ada/t.gpr"
cat > "$ada/p.ads" <<'ADA'
with System.Double_Real;
package P is
   package D is new System.Double_Real (Long_Float);
   function F (X, Y : Long_Float) return D.Double_T is (D.Two_Prod (X, Y));
end P;
ADA
if ! (cd "$ada" && gnatcheck -q -P t.gpr -rules +RRecursive_Subprograms) > "$ada/out" 2>&1; then
  cat "$ada/out"
  missing="$missing gnatcheck-runtime-subunits"
fi
rm -rf "$ada"
for m in setuptools wheel pytest yaml; do
  python3 -c "import $m" >/dev/null 2>&1 || missing="$missing python-$m"
done
Rscript -e 'library(testthat)' >/dev/null 2>&1 || missing="$missing R-testthat"
python3 -m venv --system-site-packages /tmp/venv-check && /tmp/venv-check/bin/python -c 'import pytest, setuptools, wheel' >/dev/null 2>&1 || missing="$missing python-in-venv"
rm -rf /tmp/venv-check
# PHP needs the FFI extension, version 8.2 or later.
if ! php -r 'exit(extension_loaded("ffi") && version_compare(PHP_VERSION, "8.2.0", ">=") ? 0 : 1);' >/dev/null 2>&1; then
  missing="$missing php-ffi"
fi
if [ -n "$missing" ]; then
  echo "MISSING TOOLS:$missing" >&2
  exit 1
fi
echo "all tools present"

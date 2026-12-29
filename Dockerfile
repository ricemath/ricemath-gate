# Gate image: public tools only, no ricemath source. Every non-apt version comes from versions.env.
FROM ubuntu:26.04 AS base
ENV DEBIAN_FRONTEND=noninteractive \
    RUSTUP_HOME=/opt/rustup \
    CARGO_HOME=/opt/cargo \
    GOROOT=/usr/local/go \
    GOPATH=/opt/go \
    GOBIN=/opt/go/bin \
    PERL5LIB=/opt/perl5/lib/perl5 \
    PERL_LOCAL_LIB_ROOT=/opt/perl5 \
    RICEMATH_JS_TOOLS=/opt/js-tools \
    PATH=/opt/kotlinc/bin:/opt/cargo/bin:/usr/local/go/bin:/opt/go/bin:/opt/js-tools/node_modules/.bin:/opt/node/bin:/opt/venv/bin:/opt/perl5/bin:/opt/alr/bin:/opt/fpm:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

RUN apt-get update && apt-get install -y --no-install-recommends \
    git curl ca-certificates unzip xz-utils make file python3 python3-venv python3-dev \
    gcc g++ gfortran clang clang-tidy cppcheck gnucobol gnat gprbuild libaunit-dev \
    openjdk-25-jdk maven dotnet-sdk-10.0 r-base-dev octave octave-dev mingw-w64 wine \
    qemu-user gcc-aarch64-linux-gnu libc6-dev-arm64-cross libffi-dev libxml2-utils perl cpanminus \
    swiftlang php-cli php-mbstring php-xml \
    && rm -rf /var/lib/apt/lists/*

COPY versions.env /opt/versions.env

# Rust: main toolchain with targets, plus a minimal older one; all under /opt.
RUN . /opt/versions.env && set -eu \
    && curl -fsSL https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile minimal --default-toolchain "$RUST_VERSION" \
    && /opt/cargo/bin/rustup component add clippy rustfmt \
    && /opt/cargo/bin/rustup target add thumbv7em-none-eabihf wasm32-unknown-unknown aarch64-unknown-linux-gnu riscv64gc-unknown-linux-gnu x86_64-pc-windows-gnu \
    && /opt/cargo/bin/rustup toolchain install "$RUST_MIN_VERSION" --profile minimal \
    && for alias in "stable:$RUST_VERSION" "1.85:$RUST_MIN_VERSION"; do \
         ln -s "/opt/rustup/toolchains/${alias#*:}-x86_64-unknown-linux-gnu" "/opt/rustup/toolchains/${alias%%:*}-x86_64-unknown-linux-gnu"; done \
    && chmod -R a+rX /opt/rustup /opt/cargo

# Kotlin compiler: checked by SHA-256; the lib folder stays beside bin (gates look for kotlin-stdlib.jar there).
RUN . /opt/versions.env && set -eu \
    && curl -fsSL -o /tmp/kotlinc.zip "https://github.com/JetBrains/kotlin/releases/download/v${KOTLIN_VERSION}/kotlin-compiler-${KOTLIN_VERSION}.zip" \
    && printf '%s  %s\n' "${KOTLIN_SHA256}" /tmp/kotlinc.zip | sha256sum -c - \
    && unzip -q /tmp/kotlinc.zip -d /opt && rm /tmp/kotlinc.zip \
    && chmod -R a+rX /opt/kotlinc

# Go and Go tools.
RUN . /opt/versions.env && set -eu \
    && curl -fsSL "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz" | tar -C /usr/local -xz \
    && go install "mvdan.cc/gofumpt@v${GOFUMPT_VERSION}" \
    && go install "golang.org/x/tools/cmd/goimports@v${GOIMPORTS_VERSION}" \
    && go install "honnef.co/go/tools/cmd/staticcheck@v${STATICCHECK_VERSION}" \
    && go install "github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v${GOLANGCI_LINT_VERSION}" \
    && chmod -R a+rX /opt/go

# Node and JavaScript tools.
RUN . /opt/versions.env && set -eu \
    && mkdir -p /opt/node /opt/js-tools \
    && curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" | tar -C /opt/node --strip-components=1 -xJ \
    && /opt/node/bin/npm install --no-audit --no-fund --prefix /opt/js-tools \
       "typescript@${TYPESCRIPT_VERSION}" "eslint@${ESLINT_VERSION}" "typescript-eslint@${TYPESCRIPT_ESLINT_VERSION}" \
       "prettier@${PRETTIER_VERSION}" "@types/node@${TYPES_NODE_VERSION}" "pyright@${PYRIGHT_VERSION}"

# Python tools in one virtual environment.
RUN . /opt/versions.env && set -eu \
    && python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir "ruff==${RUFF_VERSION}" "maturin==${MATURIN_VERSION}" \
       "PyYAML==${PYYAML_VERSION}" "pytest==${PYTEST_VERSION}" "pygments==${PYGMENTS_VERSION}" \
       "mpmath==${MPMATH_VERSION}" "numpy==${NUMPY_VERSION}" "miss_hit==${MISS_HIT_VERSION}" \
       "setuptools==${SETUPTOOLS_VERSION}" "wheel==${WHEEL_VERSION}" "mypy==${MYPY_VERSION}"

# Perl modules under /opt/perl5.
RUN . /opt/versions.env && set -eu \
    && cpanm --mirror https://cpan.metacpan.org --mirror-only --notest --local-lib /opt/perl5 \
       "Perl::Tidy@${PERLTIDY_VERSION}" "Perl::Critic@${PERLCRITIC_VERSION}" "https://cpan.metacpan.org/authors/id/P/PL/PLICEASE/FFI-Platypus-${FFI_PLATYPUS_VERSION}.tar.gz" Test2::Suite \
    && chmod -R a+rX /opt/perl5

# fpm (Fortran package manager) and alr (Alire) with the Ada tools.
RUN . /opt/versions.env && set -eu \
    && mkdir -p /opt/fpm /opt/alr \
    && curl -fsSL -o /opt/fpm/fpm "https://github.com/fortran-lang/fpm/releases/download/v${FPM_VERSION}/fpm-${FPM_VERSION}-linux-x86_64-gcc-14" \
    && chmod 755 /opt/fpm/fpm \
    && curl -fsSL -o /tmp/alr.zip "https://github.com/alire-project/alire/releases/download/v${ALR_VERSION}/alr-${ALR_VERSION}-bin-x86_64-linux.zip" \
    && unzip -q /tmp/alr.zip -d /opt/alr && rm /tmp/alr.zip \
    && export ALIRE_SETTINGS_DIR=/opt/alire PATH="/opt/alr/bin:$PATH" \
    && alr --non-interactive toolchain --select gnat_native gprbuild \
    && alr --non-interactive install gnatprove gnatformat_bin --prefix=/opt/alr \
    && chmod -R a+rX /opt/alire /opt/alr

# Blood compiler: checked by SHA-256. It uses the clang of the image.
RUN . /opt/versions.env && set -eu \
    && curl -fsSL -o /tmp/blood.tar.gz "https://github.com/anomalyco/blood/releases/download/v${BLOOD_VERSION}/blood-${BLOOD_VERSION}-linux-x86_64.tar.gz" \
    && printf '%s  %s\n' "${BLOOD_SHA256}" /tmp/blood.tar.gz | sha256sum -c - \
    && mkdir -p /opt/blood && tar -xzf /tmp/blood.tar.gz -C /opt/blood && rm /tmp/blood.tar.gz \
    && chmod -R a+rX /opt/blood && ln -s /opt/blood/blood /usr/local/bin/blood

# gnatcheck: built from source in its own stage, so the build files are not in the image.
FROM base AS gnatcheck-build
COPY build-gnatcheck.sh patch_libadalang.py /build/
RUN . /opt/versions.env && /opt/venv/bin/pip install --no-cache-dir "uv==${UV_VERSION}" && bash /build/build-gnatcheck.sh

FROM base
COPY --from=gnatcheck-build /opt/gnatcheck /opt/gnatcheck
COPY gnatcheck-wrapper.sh /usr/local/bin/gnatcheck
COPY wine-wrapper.sh /usr/local/bin/wine
RUN chmod 755 /usr/local/bin/gnatcheck /usr/local/bin/wine && mkdir -p /opt/gnatcheck/gnat-shim && chmod 1777 /opt/gnatcheck/gnat-shim
# A GitHub job runs as root in a checkout that another user owns; tests with their own HOME must still read it.
RUN git config --system --add safe.directory '*'

# R test package, ARM and RISC-V cross tools.
RUN apt-get update && apt-get install -y --no-install-recommends r-cran-testthat qemu-user qemu-user-binfmt gcc-riscv64-linux-gnu libc6-dev-riscv64-cross && rm -rf /var/lib/apt/lists/* \
    && { command -v qemu-aarch64-static || ln -s /usr/bin/qemu-aarch64 /usr/local/bin/qemu-aarch64-static; }
# Environments made with --system-site-packages must see the pinned Python packages of /opt/venv.
RUN /opt/venv/bin/python -c 'import site; print(site.getsitepackages()[0])' > "$(/usr/bin/python3 -c 'import sys; print(f"/usr/local/lib/python{sys.version_info.major}.{sys.version_info.minor}/dist-packages")')/opt-venv.pth"

# No first-use downloads: the gates run offline.
ENV DOTNET_NOLOGO=1 DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1 DOTNET_CLI_TELEMETRY_OPTOUT=1 COREPACK_ENABLE_DOWNLOAD_PROMPT=0 BLOOD_TOOLCHAIN_AUTO=0
COPY check-tools.sh /usr/local/bin/check-tools.sh
RUN chmod 755 /usr/local/bin/check-tools.sh

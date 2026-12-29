# Gate image

One container image with every tool that a library gate (`tools/gate.sh`) needs. It has public tools
only and no ricemath source.

## Build

    docker build -t ricemath-gate .
    docker run --rm ricemath-gate check-tools.sh

Or start the workflow `gate-image` (manual start only). It builds the image, runs `check-tools.sh` in it,
and only then pushes `ghcr.io/ricemath/ricemath-gate:<commit hash>`. The digest is in the job summary.

Kotlin (`kotlinc`, from the JetBrains release named in `versions.env`), Swift (`swift`, from apt `swiftlang`)
and PHP (`php`, from apt `php-cli`, with the FFI extension) are in the image too.

The Blood compiler (`blood`, from its GitHub release named in `versions.env`) is in the image. Blood is pre-alpha: raise its
version only together with the library that uses it.

## Build fixes

- Perl packages come from the MetaCPAN mirror (`https://cpan.metacpan.org`, `--mirror-only`): www.cpan.org gave 404 for PPI-1.297.tar.gz, which Perl::Critic needs.
- FFI::Platypus is fetched as its file from the mirror: the package index names only the newest release, so `FFI::Platypus@2.12` was not found.
- The Linux file of fpm 0.14.0 ends in `-gcc-14`, so the address names that file.

## Raise a version

The versions of prettier, eslint and Go must be the ones that the factory machines use: a file that one version of
prettier accepts can fail in another version.

Change the one line in `versions.env`. The Dockerfile reads each version from that file; never write a
version in the Dockerfile. Tools from apt follow the Ubuntu 26.04 release. If a tool is new, add it to
`check-tools.sh` too. Then run the workflow again.

## Use in a library

Use the digest, not the tag:

    jobs:
      gate:
        runs-on: ubuntu-24.04
        container: ghcr.io/ricemath/ricemath-gate@sha256:<digest>
        steps:
          - uses: actions/checkout@<40-character hash> # <version>
          - run: tools/gate.sh

The image sets PATH, RUSTUP_HOME, CARGO_HOME, PERL5LIB and RICEMATH_JS_TOOLS. Nothing is installed below
`$HOME`, because a container job changes HOME. gnatcheck is not in the image; the gates print SKIPPED.

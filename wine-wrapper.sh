#!/bin/sh
# Wine 10.0 stops with "free(): invalid pointer" when TMPDIR is set in this image. Programs under Wine read TEMP and TMP.
unset TMPDIR
exec /usr/bin/wine "$@"

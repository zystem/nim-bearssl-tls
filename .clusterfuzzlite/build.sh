#!/bin/sh
# The build step of ClusterFuzzLite wants a shell script; the work is in tools/fuzz.py.
set -eu
exec python3 -I "${SRC:?SRC is not set: this runs inside ClusterFuzzLite}/nim-bearssl-tls/tools/fuzz.py" cfl

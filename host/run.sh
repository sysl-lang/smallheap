#!/bin/sh
# Links the library in host.sysl into a C program as an archive and as a shared library, and runs both.
set -e
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$here"

sysl build-c . -o "$work/libhost.a" --header "$work/host.h"
cc -I "$work" client/main.c "$work/libhost.a" -lpthread -lm -o "$work/archive"
"$work/archive"

case $(uname) in Darwin) shared=libhost.dylib ;; *) shared=libhost.so ;; esac
mkdir "$work/shared"
sysl build-c . --shared -o "$work/shared/$shared" --header "$work/host.h"
cc -I "$work" client/main.c -L "$work/shared" -lhost -Wl,-rpath,"$work/shared" -lpthread -o "$work/dynamic"
"$work/dynamic"

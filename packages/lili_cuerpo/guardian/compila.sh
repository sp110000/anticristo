#!/usr/bin/env bash
# Compila el guardián como biblioteca para este equipo: guardian/build/libguardian.so|dylib
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
case "$(uname -s)" in Darwin) ext=dylib ;; *) ext=so ;; esac
cc -std=c99 -O2 -Wall -Wextra -Werror -fPIC -shared guardian.c -lm -o "build/libguardian.$ext"
echo "guardian/build/libguardian.$ext"

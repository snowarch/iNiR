#!/usr/bin/env bash
# The faces of the base and of every installed plugin (assets/fonts) linked where fontconfig looks, so apps, GTK and
# doctor have what the shell draws with; a removed plugin's link goes with it. inir-accel runs this path too.
set -euo pipefail
shell_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$shell_root/sdata/lib/native-cli.sh"
inir_native_cli integration bundled-fonts "$shell_root"

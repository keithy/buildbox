#!/usr/bin/env bash
#
# install.sh — install `bb` to a directory on your PATH.
#
# A thin wrapper over the setup-tool sub-suite, for people who would
# rather run a script than remember the sub-command:
#
#   ./install.sh                       # dry-run, into ~/.local/bin
#   ./install.sh --confirm             # do it
#   ./install.sh /usr/local/bin -Y     # somewhere else, for real
#
# The symlink is created by setup-tool's own self-install command, so
# the behaviour — the PATH check, the directory check, the --force
# flag — is the framework's and not this script's.

set -euo pipefail

my_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

# Default to the first user-writable directory on PATH. /usr/local/bin
# is usually root-owned on a workstation, and the framework's error
# for that case advises --force, which is not the actual problem.
install_dir="${HOME}/.local/bin"

args=()
for arg in "$@"; do
    case "$arg" in
        --confirm | -Y | --dry-run | -N | --force | -f) args+=("$arg") ;;
        /*) install_dir="$arg" ;;
        *) args+=("$arg") ;;
    esac
done

exec "${my_dir}/bb" setup self-install --link "$install_dir" "${args[@]+"${args[@]}"}"

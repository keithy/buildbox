#!/usr/bin/env bash
# `bb release` — destroy the build host.
#
# This is not optional and it is not best-effort. A build host that
# is not destroyed is a bill that keeps arriving, so the release runs
# even when the build failed — and both facts are reported. A build
# that failed and left a server running is the worst outcome, because
# it costs money and looks finished.
#
# With --keep the host is left running, for the next build. With
# --park it is snapshotted and stopped, to be reified later. Both say
# what the host is still costing.
#
# Usage:
#   bb release                  ; destroy the default host
#   bb release <name>           ; destroy this box
#   bb release --keep           ; leave it running
#   bb release --park           ; snapshot it and stop it
#   bb release --confirm        ; destroy it for real
#
# The session is terminated before the box goes. A two-way mutagen
# session that outlives its box fails on every scan, so the session
# is torn down first.

me "$BASH_SOURCE" #tradition

s_description="destroy the build host"
s_usage=\
"
$breadcrumbs              ; destroy the default host
$breadcrumbs <name>       ; destroy this box
$breadcrumbs --keep       ; leave it running
$breadcrumbs --park       ; snapshot it and stop it
$breadcrumbs --confirm    ; destroy it for real
"

$METADATAONLY && return

if ! command -v jq &>/dev/null; then
    echo "error: jq not found on PATH" >&2
    exit 1
fi

# shellcheck source=../remote-tool/lib/host.sh
source "${BUILDBOX_LIB:-${g_dir}/remote-tool/lib}/host.sh"

boxes_dir="${BUILDBOX_BOXES:-${g_dir}/boxes}"
boxes_dir="${boxes_dir/#\~/$HOME}"

default_host="${BB_HOST:-amd64.large.hetzner}"

KEEP=false
PARK=false
want=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --keep) KEEP=true ;;
        --park) PARK=true ;;
        --confirm|--dry-run|--help|-H) ;;
        -*) echo "error: unknown option: $1" >&2; exit 2 ;;
        *)  want="$1" ;;
    esac
    shift
done

host="${want:-$default_host}"
box_dir="${boxes_dir}/${host}"
# The box dir is absolute. A relative path that ends in a dotfile
# trips the mise shim for jq — "jq: open boxes/x/.box.json: no such
# file or directory", for a file that is there. The shim is not
# buildbox's to fix, so the path is made absolute rather than worked
# around.
[[ "$box_dir" != /* ]] && box_dir="$PWD/$box_dir"

if [[ ! -f "${box_dir}/.box.json" ]]; then
    echo "error: no build host named '$host'" >&2
    echo "  looked in $boxes_dir" >&2
    exit 1
fi

cost="$(jq -r '.meta.costNote // "?"' "${box_dir}/.box.json")"

echo "host:    $host"
echo "cost:    $cost"

# --keep: the host stays. The session stays too — that is what makes
# the next build fast, because the tree is already there.
if $KEEP; then
    echo "keep:    leaving the host running"
    echo "         it is still costing $cost"
    exit 0
fi

# --park: snapshot and stop. The snapshot is the host, stopped. It
# costs nothing while it is stopped, and it can be reified later.
#
# The snapshot command is provider-level — bashaform has no
# provider-neutral snapshot — so this one does name the provider.
if $PARK; then
    provider="$(jq -r '.box.provider // empty' "${box_dir}/.box.json")"
    echo "park:    snapshotting and stopping"
    cd "$box_dir" || exit 1
    bb bashaform "$provider" snapshot --stop --create --start --prune 1
    exit $?
fi

# The session first, then the box. A two-way session outliving its
# host fails on every scan, and the scan is what makes the failure
# visible long after the build is over.
echo
echo "session: terminating"
bb remote sync --terminate --confirm 2>/dev/null || true

echo
echo "destroy: the host"
cd "$box_dir" || exit 1

# The confirmation has to be passed on, not inherited: the framework
# consumes --confirm and resets $CONFIRM to false in every process,
# so a nested bb would do a dry run.
destroy_args=()
$CONFIRM && destroy_args+=(--confirm)
$DRYRUN && destroy_args+=(--dry-run)

# The terminate action is provider-neutral: bashaform's action command
# reads the provider out of the box and dispatches to it. On Hetzner
# the disk is the server's own, so the server and its disk go
# together — which is what a disposable build host wants.
#
# bashaform has no provider-neutral destroy, and it does not need
# one: terminate is the same act, and it is spelled the same way for
# every provider.
bb bashaform action --terminate "${destroy_args[@]}"
exit $?

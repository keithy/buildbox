#!/usr/bin/env bash
# `bb rent` — create a build host.
#
# A build host is disposable: it exists to run one build, and it is
# destroyed afterwards. Renting it is the first step of a build, and
# it is the step that costs money, so it is the step that says what
# it will cost before it does it.
#
# The host is a box — the same box.pkl model the estate uses — and
# the provider work is bashaform's: bb does not know how to launch a
# Hetzner server, it knows how to ask bashaform to.
#
# Usage:
#   bb rent                    ; rent $BB_HOST, or the default
#   bb rent <name>             ; rent this box
#   bb rent --dry-run          ; print what would happen
#   bb rent --confirm          ; rent it for real
#
# The project is $BB_PROJECT, or the current directory.

me "$BASH_SOURCE" #tradition

s_description="create a build host"
s_usage=\
"
$breadcrumbs              ; rent the default host
$breadcrumbs <name>       ; rent this box
$breadcrumbs --confirm     ; rent it for real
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

# The default host: the cheapest large x86 box. A build host that is
# not asked for is not chosen for its speed, only for its price.
default_host="${BB_HOST:-amd64.large.hetzner}"

want=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --confirm|--dry-run|--help|-H) ;;   # the framework handles these
        -*) echo "error: unknown option: $1" >&2; exit 2 ;;
        *)  want="$1" ;;
    esac
    shift
done

host="${want:-$default_host}"
box_dir="${boxes_dir}/${host}"

if [[ ! -f "${box_dir}/.box.json" ]]; then
    echo "error: no build host named '$host'" >&2
    echo "  looked in $boxes_dir" >&2
    echo "  available: $(cd "$boxes_dir" && ls -d */ 2>/dev/null | tr -d '/' | tr '\n' ' ')" >&2
    exit 1
fi

# The cost, before the cost. The box carries its own cost note, and
# the shape carries the price.
cost="$(jq -r '.meta.costNote // "?"' "${box_dir}/.box.json" 2>/dev/null)"
shape="$(jq -r '.box.instance.shape // "?"' "${box_dir}/.box.json" 2>/dev/null)"
region="$(jq -r '.box.location.location // "?"' "${box_dir}/.box.json" 2>/dev/null)"

echo "host:    $host"
echo "shape:   $shape  ($region)"
echo "cost:    $cost"
echo

# The launch itself. It runs in the box's directory, because that is
# where the box model lives and that is where bashaform reads it from.
#
# The command is provider-neutral: bashaform's own launch command
# reads the provider out of the box and dispatches to that provider's
# launch. So bb never names a provider — the box does, and a new
# provider is a box change and not a code change.
#
# bashaform's launch command is not idempotent: running it twice
# leaves two servers, both billing. So the check comes first — a
# server that already exists with this name is used, not duplicated.
status_out="$(cd "$box_dir" && bb bashaform status 2>&1 || true)"
if echo "$status_out" | grep -q "$host"; then
    echo "info: a server named '$host' already exists — using it" >&2
    echo "      (run 'bb release $host' to destroy it)" >&2
    exit 0
fi

cd "$box_dir" || exit 1
bb bashaform launch "$@"
exit $?

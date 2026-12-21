# remote sync — the two-way mutagen session with the build host.
#
# One session carries the build in both directions: the project's
# source goes out to the host, and the artefact comes home because
# the build writes into the synced tree.
#
# The session is the artefact's only way back, so it is started
# before the build and terminated with the host. A two-way session
# that outlives its box fails on every scan.
#
# The target is one host and one path. There are no tags and no host
# list, because a build has exactly one host: the box it was rented
# from. (The vendored original carried a tag/host indirection for
# serving many hosts from one tool; a build host is disposable and
# single, so that machinery was dropped.)
#
# Usage:
#   bb remote sync --confirm          ; start the session
#   bb remote sync --terminate        ; stop the session
#   bb remote sync --list             ; list active mutagen sessions
#   bb remote sync --show             ; show what would be started
#
# The configuration comes from REMOTE_TARGET, which the box model
# generates: 'root@<host>:<path>'.

me "$BASH_SOURCE" #tradition

command="sync"
s_description="two-way mutagen sync with the build host"
s_usage=\
"
$breadcrumbs --confirm          ; start the sync session
$breadcrumbs --terminate        ; stop the sync session
$breadcrumbs --list             ; list active mutagen sessions
$breadcrumbs --show             ; show the session that would be started
"

$METADATAONLY && return

$GDEBUG && echo "Command: '$command'"

TERMINATE=false
LIST_SESSIONS=false
SHOW_ONLY=false

for arg in "$@"; do
    case "$arg" in
        --terminate|--stop)  TERMINATE=true ;;
        --list)              LIST_SESSIONS=true ;;
        --show)              SHOW_ONLY=true ;;
        --*)                 ;;
        -*)                  ;;
    esac
done

if ! command -v mutagen &>/dev/null; then
    echo "error: mutagen not found on PATH" >&2
    exit 1
fi

# The target: 'root@<host>:<path>'. Split once, at the last colon,
# because the path may itself contain colons and the host never does.
remote_target="${REMOTE_TARGET:-}"
if [[ -z "$remote_target" ]]; then
    echo "error: no REMOTE_TARGET configured" >&2
    echo "  a build host is resolved first: bb host-select [name]" >&2
    exit 1
fi

remote_host="${remote_target%:*}"
remote_path="${remote_target#*:}"

# The session name carries the project and the host, so two projects
# sharing a host do not collide.
session_name="${REMOTE_SESSION:-buildbox-${remote_host}}"

if $LIST_SESSIONS; then
    mutagen sync list
    exit 0
fi

if $TERMINATE; then
    $LOUD && echo "terminating mutagen session: $session_name"
    $CONFIRM && mutagen sync terminate "$session_name" || true
    $DRYRUN && echo "${dim}dryrun:  --confirm required to proceed ${reset}"
    exit 0
fi

# The local end of the session: the project's directory. This is the
# payload — it is not the tool's own directory, and it is not a
# subdirectory of it.
local_dir="${REMOTE_LOCAL_DIR:-${REMOTE_PROJECT_DIR:-}}"
if [[ -z "$local_dir" ]]; then
    echo "error: no REMOTE_LOCAL_DIR configured" >&2
    echo "  the session syncs the project's directory, not the tool's" >&2
    exit 1
fi

$LOUD && echo "mutagen ${local_dir} <-> ${remote_host}:${remote_path}"

if $SHOW_ONLY; then
    echo "session: $session_name"
    echo "would:   mutagen sync create --name $session_name \\"
    echo "           --mode two-way-resolved --watch-mode portable \\"
    echo "           --ignore '.git,node_modules,*.tmp' \\"
    echo "           '${local_dir}/' '${remote_host}:${remote_path}/'"
    exit 0
fi

$CONFIRM && mutagen sync create \
    --name "$session_name" \
    --mode two-way-resolved \
    --watch-mode portable \
    --ignore '.git,node_modules,*.tmp' \
    "${local_dir}/" "${remote_host}:${remote_path}/" || true

$DRYRUN && echo "${dim}dryrun:  --confirm required to proceed ${reset}"

exit 0

#!/usr/bin/env bash
# remote-tool/lib/ssh.sh — how the build host is reached.
#
# A build host is disposable: it is rented, used, and destroyed. The
# provider reuses its address, so the next host comes back at the
# same IP with a different host key — and ssh refuses a changed key
# for a machine that was never the same machine twice.
#
# The estate already has a convention for this. Its
# ssh-tool/config/preparation.ssh_config carries:
#
#   Host prep^* reset^*
#       User root
#       UserKnownHostsFile /dev/null
#       StrictHostKeyChecking no
#       LogLevel QUIET
#
# and the nixbox unlock reaches a freshly created box as
# "prep^$host". The pattern is the right answer: there is nothing to
# protect in a host key for a box that is about to be deleted, and
# checking it only produces "REMOTE HOST IDENTIFICATION HAS CHANGED"
# for a host that was never the same machine twice.
#
# But bb cannot rely on that being installed. bb is a tool people
# install on their own machine, and the estate's ssh_config is not
# part of its installation. So bb passes the same options itself:
# they are the portable form of the pattern, and they work whatever
# the user's ~/.ssh/config happens to say.
#
# The options are set on the array named by the first argument, which
# is the caller's ssh_options.

# remote_ssh_options() — the ssh options for reaching a build host.
#
# Usage:
#   ssh_options=()
#   remote_ssh_options ssh_options "$REMOTE_KEY"
#
# The key is the box's own, from the Ssh orthogonal. It is checked
# first: a key that is not there is a mistake worth reporting, and
# ssh's own error for it ("Permission denied") does not say which key
# was missing.
remote_ssh_options ()
{
    local -n _opts="$1"
    local key="${2:-}"

    if [[ -n "$key" ]]; then
        if [[ ! -f "$key" ]]; then
            echo "error: the key for this host is not there: $key" >&2
            return 1
        fi
        _opts+=(-i "$key")
    fi

    # The host key is not checked, for the reasons above.
    _opts+=(-o StrictHostKeyChecking=no)
    _opts+=(-o UserKnownHostsFile=/dev/null)

    return 0
}

# remote_known_hosts() — the file buildbox keeps its host keys in.
#
# Usage:
#   known_hosts="$(remote_known_hosts)"
#
# buildbox has its own, and does not use the user's. A build host's
# key says nothing — the host is deleted and recreated, and the
# provider reuses the address — so recording it in the user's
# permanent known_hosts only leaves a stale entry behind that makes
# the next build fail.
#
# The user's file is left exactly as it was.
remote_known_hosts ()
{
    local dir="${BUILDBOX_KNOWN_HOSTS_DIR:-${g_dir:-.}/config}"

    mkdir -p "$dir" 2>/dev/null || true
    printf '%s' "$dir/known_hosts"
}

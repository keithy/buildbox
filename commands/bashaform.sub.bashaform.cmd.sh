# Dispatcher alias: `bb bashaform` -> the bashaform sub-suite.
#
# bashaform is the provider layer: it knows how to launch a Hetzner
# server, destroy one, take a snapshot, and find an instance's address.
# buildbox does not know any of that, and does not want to — it wants
# to rent a build host and destroy it afterwards.
#
# This is the estate's own embedding pattern, the same one `angel
# bashaform` uses: bashaform's comment on its provider dispatchers
# says it works "as a sub-suite of another groan tool ... without any
# cross-process state". bb is byte-identical to bf, so it embeds
# bashaform the same way angel embeds it.
#
# Two consequences worth stating:
#
#   * The bashaform used is THIS ONE — the submodule beside bb, not
#     the estate's ~/angelbox/bashaform. The estate's bf.conf points
#     PICKLELIB at $ANGEL/bashaform/picklebox/lib.sh, so reaching
#     the estate's copy would read the estate's box model instead of
#     bb's own.
#
#   * Nothing is shelled out to. bb bashaform hetzner launch runs in
#     bb's process, sharing bb's configuration and bb's environment.

me "$BASH_SOURCE" #tradition

s_description="bashaform infra-management (using boxes)"

g_subTool "${my_dir}/../bashaform" bashaform

$METADATAONLY && return

g_readConfig "$s_dest_path"

g_nextDispatch

# buildbox — a plan

`~/code/buildbox` — a remote build framework. `cd` into any project
that needs building, run `bb build`, and it builds on a disposable
cloud host and hands back the artefact.

Modelled on `~/code/talos-build`, which does this for one project
(Talos) on one provider (Hetzner) by hand. buildbox does it for any
project on any provider, and it picks the build host from the
environment rather than from a hand-written config.

## The problem it solves

A build needs more than a laptop gives you: RAM to link a kernel, disk
to hold a source tree, and hours of CPU. The pattern that works is rent
a box, build on it, take the artefact, destroy the box. The cost is the
rent — a Hetzner cax31 for thirty minutes is about two cents.

`talos-build` proves the pattern for one project. It has the right
pieces — a groan dispatcher, a sub-suite for remote work, a mutagen
sync for live-editing the source on the host, a `setup.sh` and a
`build.sh` per project — and it does not generalise:

- The host is wired in by hand. `config/builder.conf` names
  `root@build:/root/talos-build` — a fixed host, a fixed path, a fixed
  tag. There is no way for a project to ask for a different size.
- The host is assumed to already exist. `hetzner-build.md` drives the
  Hetzner REST API with `curl` and `python3`, and the runbook has to be
  copied per project. The host that `builder.conf` names does not
  resolve in `~/.ssh/config` today, and the only live Hetzner server
  is `micro.hetzner`, not a build host.
- The build host is long-lived. Nothing destroys it, so a forgotten
  build host is a bill that keeps arriving.
- The sync is manual and per-project. The mutagen session works, but it
  is invoked by hand and named per host, so it does not generalise to
  several projects on one host.

buildbox takes the provider out of the project, and the host out of the
project's config. A project says what it builds and where the artefact
goes. buildbox knows how to rent a box, get in, build, take the
result, and clean up.

## The shape

```
~/code/buildbox/
├── bb                   the dispatcher (groan framework)
├── bb.conf              its configuration
├── commands/            bb's own commands
│   ├── build.cmd.sh         the whole lifecycle
│   ├── rent.cmd.sh          create the build host
│   ├── release.cmd.sh       destroy the build host
│   ├── status.cmd.sh        where is the build now
│   ├── host-select.cmd.sh   choose the build host, write the config
│   ├── setup.sub.setup-tool.cmd.sh   `bb setup` -> ./setup-tool
│   ├── bashaform.sub.bashaform.cmd.sh  `bb bashaform` -> ./bashaform
│   ├── remote.sub.remote-tool.cmd.sh  `bb remote` -> ./remote-tool
│   └── prep.sub.prep-tool.cmd.sh       `bb prep` -> ./prep-tool
├── setup-tool/          the setup sub-suite  (vendored)
│   ├── setup-tool.conf
│   └── commands/            the seven setup-tool commands
├── prep-tool/           the build environment
│   ├── prep                 the sub-suite dispatcher (groan framework)
│   ├── prep-tool.conf
│   ├── lib/
│   │   └── project.sh        what kind of project is this?
│   ├── types/                one mise config per project type
│   │   ├── go.toml           rust.toml     node.toml
│   │   ├── python.toml       nim.toml      zig.toml
│   │   └── nix.toml          base.toml
│   └── commands/
│       └── _default.cmd.sh   the prep, and --print for the script
├── remote-tool/         the build host  (vendored, simplified)
│   ├── remote                the sub-suite dispatcher (groan framework)
│   ├── remote-tool.conf
│   ├── lib/
│   │   └── host.sh           the box-model adapter
│   └── commands/
│       ├── sync.cmd.sh          the mutagen session with the host
│       ├── exec.cmd.sh          run a command on the host
│       └── test.cmd.sh          check the host answers ssh
├── bashaform/           the providers and the box model  (submodule)
├── boxes/               the build host boxes  (in this repo)
│   ├── amd64.large.hetzner/  cx43 — 8 vCPU / 16GB, x86
│   ├── amd64.vlarge.hetzner/ cx53 — 16 vCPU / 32GB, x86
│   ├── arm.large.hetzner/    cax31 — 8 vCPU / 16GB, arm
│   ├── arm.vlarge.hetzner/   cax41 — 16 vCPU / 32GB, arm
│   ├── amd64.large.aws/      c8i.2xlarge — 8 vCPU / 16GB, x86
│   ├── amd64.vlarge.aws/     c8i.4xlarge — 16 vCPU / 32GB, x86
│   └── arm.large.aws/        c8g.2xlarge — 8 vCPU / 16GB, arm
└── mise/config.toml     the local toolchain
```

**One flat command and one sub-suite.** `bb host-select` chooses the
host: with no box named it lists them, with one named it resolves it
and writes the configuration. `bb remote` then reaches the host that
was chosen — the mutagen session, a command, a reachability check.
The seam between them is the configuration `host-select` writes.

**No project directories live here.** The project is elsewhere and
borrows the tool, so this tree holds only the tool: the dispatcher, the
build machinery, the host boxes, and the setup suite.

**The boxes live in this repo**, at `buildbox/boxes/`. They are not in
the estate proper, so `angel boxes` does not find them — buildbox
resolves a host name to `buildbox/boxes/<name>/` and works from there.
The cost of that choice is that the build hosts are not visible to the
estate's own tooling; the benefit is that buildbox is self-contained
and a build host is never accidentally mistaken for a real server.

### Where the project's code lives

The shape is **B: the project is elsewhere, and borrows the tool.**

The project is never inside the buildbox tree. It lives in its own
directory — `~/code/something-else` — and reaches buildbox through mise:

```toml
# ~/code/something-else/mise.toml
[env]
BB_HOST = "arm.large.hetzner"

[tasks.build]
run = "bb build --project=$PWD"
```

`bb` is on `$PATH`, and where it lives is already known: `BUILDBOX` is
in the global mise config, alongside `ANGEL`. A project does not say
where the tool is; it says what to build.

buildbox never copies the project into itself. The project's own
directory is the source of truth, and the mutagen session points at it
directly — so the local tree the developer edits is the tree that gets
replicated to the host, with no intermediate copy and no chance of the
two drifting.

This has one consequence worth stating plainly: **the artefact
arrives into the project's own directory**, not into a buildbox output
directory. The synced tree is the project's tree, so `_out/` and the
build log land next to the project's sources, in the project's
`.gitignore`, exactly as they do in `talos-build` today. buildbox
resolves the output path from the project rather than from its own
configuration.

The alternative — keeping the project in the buildbox tree — is
`A`, and it is not what this does. It would mean a copy step between
the developer's tree and the synced tree, and the copy is where the
two would start disagreeing.

### The host is picked from the environment

This is the change from talos-build. There is no `builder.conf` naming
a host. The build host is resolved from the environment, in this order:

1. `$BB_HOST` — an explicit box name, e.g. `arm.large.hetzner`.
2. The project's own declaration. A project that needs 16GB says so:
   ```toml
   # ~/code/something-else/mise.toml
   [env]
   BB_HOST = "arm.large.hetzner"
   ```
3. The project's requested **size** and **arch**, mapped to a host of
   that shape. The project declares what it needs; the provider comes
   from the project's own config (or `$BB_PROVIDER`).

The default is **one host per size+arch+provider**. Seven hosts are
defined: two sizes (16GB and 32GB), two arches (x86 and arm), on two
providers. This is the
cheaper arrangement — one running box rather than one per project — at
the cost of two projects of the same shape not being able to build at
the same time. A project that needs to run alongside another declares
its own `BB_HOST` and gets its own box.

The resolution ends with `cd boxes/$BB_HOST && bb bashaform launch
--confirm`, and everything about the cloud comes from bashaform, not
from buildbox.

### The host's lifetime is the project's choice

A build host is not always destroyed and not always kept. The project
decides, per build:

```
bb build                 # destroy the host afterwards (default)
bb build --keep          # leave it running for the next build
bb build --park          # snapshot it and stop it, so it can be reified later
```

`--keep` and `--park` are both overrides of the same default. A
project whose builds are frequent declares `--keep` in its `mise.toml`
task; a project that builds rarely and wants no standing cost uses the
default.

Whatever the choice, the release step is never skipped silently: at the
end of the build, `bb` reports the host's final state — destroyed,
parked, or still running — so "did I leave a box running?" is answered
by the build, not by the operator remembering.

### The provider-neutral interface

bashaform already owns the provider vocabulary, and it already speaks it
provider-neutrally: `bb bashaform launch` reads the box, takes the
provider out of it, and dispatches to that provider's own launch. The
same is true of `bb bashaform action` — `--terminate` is the destroy,
spelled the same way for every provider. A build host is just a box,
so buildbox builds one with bashaform and reuses all of it.

| Question | Answer |
| --- | --- |
| Which provider? | `bb bashaform launch --confirm` |
| Which shape? | the box's `instance` entry in the catalogue |
| How do I get in? | the box's `ssh` orthogonal and `box.ssh_config` |
| What does the build need installed? | the project's own `setup.sh` |
| How do I run the build? | the project's own `build.sh` |
| Where does the artefact land? | the project's declared output path |
| How do I clean up? | `bb bashaform action --terminate --confirm` |

### The build host is a box

The build host is described by a `box.pkl` like any other box, and
bashaform launches it. The box name is `<arch>.<size>.<provider>`.

Two build hosts are defined, both large and both ARM:

| Box | Shape | Arch | Spec | Where |
| --- | --- | --- | --- | --- |
| `amd64.large.hetzner` | `cx43` | x86 | 8 vCPU / 16GB / 160GB | nbg1 (Nuremberg) |
| `amd64.vlarge.hetzner` | `cx53` | x86 | 16 vCPU / 32GB / 320GB | nbg1 (Nuremberg) |
| `arm.large.hetzner` | `cax31` | arm64 | 8 vCPU / 16GB / 160GB | nbg1 (Nuremberg) |
| `arm.vlarge.hetzner` | `cax41` | arm64 | 16 vCPU / 32GB / 320GB | nbg1 (Nuremberg) |
| `amd64.large.aws` | `c8i.2xlarge` | x86 | 8 vCPU / 16GB / 40GB | eu-west-2 (London) |
| `amd64.vlarge.aws` | `c8i.4xlarge` | x86 | 16 vCPU / 32GB / 60GB | eu-west-2 (London) |
| `arm.large.aws` | `c8g.2xlarge` | arm64 | 8 vCPU / 16GB / 40GB | eu-west-2 (London) |

```pkl
// boxes/arm.large.hetzner/box.pkl
import "shape.pkl" as shape
import "../../bashaform/hetzner/_location/locations.pkl" as loc

box: shape.HostBox = new {
    name = "arm.large.hetzner"
    desc = "Hetzner cax31 ARM build host (8 vCPU / 16GB) — disposable"
    location = loc.nbg1
    instance = shape.cax31_ubuntu_24_04
}

ssh: shape.Ssh = new {
    user = "root"
    port = 22
    keyName = "buildbox-key"              // the name the cloud knows it by
    keyFile = "~/.ssh/buildbox-key.pem"   // the private half, here
}

meta = new Dynamic {
    costNote = "Hetzner cax31: ~€0.034/hr net (~€0.02 for a 30 min build)"
    purpose = "Disposable large ARM build host"

    // The size and arch the resolver matches on.
    size = "large"
    arch = "arm"
    provider = "hetzner"
}
```

A build box differs from a normal box in one respect: it must be big
enough to build, and it must be destroyed afterwards. The `meta.size`
and `meta.arch` fields are what the resolver matches on.

### Why ARM

The arch is in the name because it is a choice worth making, and the
pricing says it should be.

Hetzner's ARM line (cax) is much cheaper than its dedicated x86 line
at the same footprint. Live prices, net:

| Shape | Arch | vCPU | RAM | €/hr |
| --- | --- | --- | --- | --- |
| `cx43` | x86 shared | 8 | 16GB | **0.0256** |
| `cax31` | arm | 8 | 16GB | 0.0336 |
| `cpx42` | x86 dedicated | 8 | 16GB | 0.1114 |

`cx43` is the same 8 vCPU / 16GB as `cpx42` for **23% of the price**.
The plan originally named `cpx42` as the large host — it is the most
expensive option available, and the mistake was only visible by
looking at the live price list rather than the catalogue. `cx43` was
not in bashaform's catalogue either, and had to be added.

At the 32GB tier the ranking flips:

| Shape | Arch | vCPU | RAM | €/hr |
| --- | --- | --- | --- | --- |
| `cx53` | x86 shared | 16 | 32GB | **0.0473** |
| `cax41` | arm | 16 | 32GB | 0.0657 |

So the ARM line is not uniformly the cheaper one. It is close at 16GB
and dearer at 32GB.

A build host does not care about the instruction set, because the build
runs in a container whose base image is chosen for the architecture.
What it does care about is whether the *project's* build is
architecture-portable. Go, Rust and C toolchains are all first-class on
arm64; a project depending on a prebuilt x86 binary is not.

### Why two sizes

16GB is exactly the peak of the Talos kernel link step, with no
margin — the build either fits, or is killed by the OOM reaper at the
worst possible moment. The buildkit container sets no memory limit of
its own, so the host's RAM is the whole budget.

`vlarge` is 32GB. For a thirty minute build the difference is about
two cents, and it removes the failure mode.

### The available shapes

The Hetzner catalogue in bashaform had four entries, all x86:

| Shape | Spec | Notes |
| --- | --- | --- |
| `cx23` | 2 vCPU / 4GB / SSD | shared CPU. The smallest useful build host. |
| `cpx11` | 2 vCPU / 2GB / SSD | dedicated CPU. |
| `cpx12` | 2 vCPU / 4GB / NVMe | dedicated CPU. |
| `cpx42` | 8 vCPU / 16GB / NVMe | dedicated x86 — the most expensive option. |
| `cax31` | 8 vCPU / 16GB / NVMe | **arm** — added for the ARM build host. |

There is no `cx43` in the catalogue — `cpx42` replaced it upstream at
Hetzner. `cx43` still exists as a *server type* and is cheaper than
`cpx42`, so it is worth knowing about.

The AWS catalogue had only `t3.micro` and `t3.small`. The ARM entry
added for the build host is `c8g.2xlarge` (Graviton4), which pins an
**arm64 AMI** — the x86 AMIs the other shapes carry cannot boot an
arm64 instance, and the launch fails with an
incompatible-architecture error.

Both shapes were added to the bashaform repository, not to buildbox:
the catalogue is bashaform's, and a buildbox-local copy of it would
drift from the estate's.

### The boxes work

Both boxes were verified against bashaform's real launch path, dry-run:

```
$ cd boxes/arm.large.hetzner && bb bashaform launch
dry-run: hcloud server create '--name' 'arm.large.hetzner' '--type' 'cax31'
         '--image' 'ubuntu-24.04' '--location' 'nbg1' '--ssh-key' '134141507'

$ cd boxes/amd64.large.aws && bb bashaform launch
dry-run: aws ec2 run-instances '--instance-type' 'c8i.2xlarge'
         '--image-id' 'ami-0c673e387f09ed29b' '--subnet-id' 'subnet-004afdcc41afe537c'
         '--key-name' 'buildbox-key' '--block-device-mappings' '...VolumeSize=40}'
         '--region' 'eu-west-2' '--placement' 'AvailabilityZone=eu-west-2a'
```

Everything resolved: the shape, the region, the AMI, the subnet by its
name tag, the key pair, and the root volume size.

### The key

A build host needs a key, and the key has two halves in two places:
the public half is in the cloud account under a name, the private half
is a file on the machine.

Both halves come from the Ssh orthogonal, as two fields:

```pkl
ssh: shape.Ssh = new {
    keyName = "buildbox-key"              // the cloud-side name
    keyFile = "~/.ssh/buildbox-key.pem"   // the local-side file
}
```

`keyName` is one field across providers — on Hetzner the ssh-key
label, on AWS the EC2 key-pair name — so a box does not have to know
which vocabulary its provider uses.

The key is named **`buildbox-key`**, the same in every cloud. Hetzner
will not let one public key have two names (*"SSH key not unique"*),
so the key is named once per cloud account and every build host in
that account shares it.

The key lives on the box rather than on the instance shape, because a
shape describes hardware and two boxes on the same shape may use
different keys. See `boxes/KEYS.md` for how to provide one.

### The lifecycle

```
  bb build
       │
       ├─ 1. rent      bb bashaform launch --confirm
       ├─ 2. wait      bb remote test --wait      (the host answers ssh)
       ├─ 3. sync      mutagen sync create  (the tree goes out and comes back)
       ├─ 4. prep      bb prep --print | ssh host 'bash -s'   (the toolchain)
       ├─ 5. build     ssh host 'mise run build'  (in tmux; survives an ssh drop)
       ├─ 6. release  bb bashaform action --terminate --confirm   (unless --keep/--park)
       └─ 7. report   what was built, where it is, what it cost
```

The sync is started before the build, not after: the session carries
the source out and the artefacts home, and it is the same session
throughout.

Step 6 is not optional and not best-effort. A build host that is not
destroyed is a bill that keeps arriving, so the release runs even when
the build failed — the failure and the cleanup are both reported. With
`--keep` or `--park` the release becomes a park or a no-op, and the
report says which happened and what the host is still costing.

The session is torn down with the host. A two-way session outliving a
destroyed box fails on every scan, so the release terminates the
session before the box goes.

The build runs in a tmux session and reports its status through a
file, so that a dropped ssh does not kill a thirty-minute build and
so that the build's exit status is known even though the ssh that
started it has long since returned.

### The host's address

bashaform's Hetzner provider does not record the launched IP locally;
it reads it from the API on demand. The local record is the box's
`box.ssh_config`, and `bb bashaform update-ip` writes the address into it:

```bash
cd boxes/arm.large.hetzner && bb bashaform update-ip
```

This rewrites the `HostName` line of every `*.ssh_config` in the box
directory that mentions the box name, replacing a placeholder or a
literal IP. That is how the ssh step knows where to connect.

### Long builds survive an ssh drop

A build that takes thirty minutes must not die when a laptop sleeps.
The Talos build wraps itself in `tmux`. buildbox does the same, and
streams the log back rather than requiring an attach:

```
bb build --follow     # tail the build log as it runs
```

### The artefact comes back, and is checked

The artefact arrives through the mutagen session, which is why the
session is started before the build and not after it. What arrives is
not yet trusted: the sync carries bytes, it does not know whether they
are the right bytes or whether the write finished.

So the verification is what the project declares — a checksum for a
disk image, a signature for a release. The Void rootfs is signed with
minisign; a Void disk image built from it can carry a checksum file
alongside. The build waits for the artefact to appear locally, then
verifies it, and only then reports success.

## The sync model

The user asked for mutagen to sync the build inputs and outputs on and
off the remote host.

`talos-build` already does both, and does them with **one session**.
`bb remote sync` creates:

```bash
mutagen sync create --name buildbox-<project>-<host> --mode two-way-resolved \
  --watch-mode portable --ignore '.git,node_modules,*.tmp' \
  <repo>/ root@build:/root/talos-build/
```

The ignore list is only `.git,node_modules,*.tmp`. `_out/` and
`_build.log` are not ignored, and that is the whole mechanism: the
build writes its artefacts **into the synced tree on the host**, and the
two-way sync carries them home.

The evidence that this is how the Talos artefacts arrived, rather than
some separate fetch:

- `build.md` step 4 writes the ISO to `_out/`, inside the synced
  directory.
- `.gitignore` lists `_out/` and `_build.log` — they are git-ignored
  *because* they arrive from the host, not because they are built
  locally.
- The local `_build.log` opens with `make[1]: Entering directory
  '/root/talos'`. The build ran on the remote host, at `/root/talos`,
  and that log came home.
- Both files carry mode `0600` and a matching timestamp pair (log
  12:39, ISO 12:51). The mode is the giveaway: written by a remote
  root over a mutagen session, not by a local process.

So the sync is not merely a live-edit convenience. It is the artefact
return path, and it is the reason `talos-build` needed no `scp` step.

**The one thing the sync cannot do** is tell you the build *finished*.
A two-way session is unaware of the build: it replicates whatever
appears in the tree, whenever it appears. So the tool still has to run
the build, watch it, and report its exit status — the sync carries the
result, it does not know the result.

### The session

The session is per host *and* per project, because a session is one
`mutagen sync create` and its name must not collide when two projects
share a host. `talos-build`'s name is `${g_file}-${host}` — the tool
and the host — which is fine for one project and would collide for
several. buildbox's name includes the project.

The estate convention for rendering mutagen project files is the
bash-tpl template: a `.tmpl.yml` in `config/mutagen/`, rendered by
`angel mutagen` into a `.mutagen.project.yml` next to the box, with
the substitutions inlined by a shell block at the top of the template.
buildbox should use that convention rather than inventing one.

### What flows which way

| What | Direction | Mechanism |
| --- | --- | --- |
| Build inputs (source) | local → host, two-way | mutagen session |
| Build logs | host → local | same session |
| Artefacts | host → local | same session, as the tree changes |

One session, both directions. The build writes into the tree and the
sync brings it home.

### The consequence for the build host

A two-way session is a live, long-lived thing: it holds an ssh
connection open and watches both sides. So a build host that is
destroyed at the end of the build must have its session terminated
first, or the session outlives the box and fails on every scan.

That is the argument for the destroy/keep/park choice being a real
decision rather than a detail. A destroyed host needs its session torn
down with it; a kept host keeps its session, which is what makes the
next build fast — the tree is already there, no copy needed.

### Where `scp` still has a place

The sync carries the artefact home, but it does not verify it. A
checksum is cheap and a silent truncation is not: so after the build
finishes, the artefact is verified against the project's declared
checksum, and that check is buildbox's job rather than mutagen's.

A second `scp` is also the honest answer for a project that wants a
clean, atomic copy rather than a live-replicated one — the sync can
deliver a partially-written file while the build is still writing it,
whereas `scp` after the build completes cannot.

## The install

The user asked for a setup-tool install script that installs to a local
path as `bb`.

`setup-tool` is the estate's sub-suite for exactly this: it has a
`self-install` command that creates a symlink in a PATH directory. Its
`--link` path does this:

```bash
ln -s "${g_path}" "$installPath/${g_file}"
```

`${g_file}` is the dispatcher's own filename, and `${g_path}` is its
resolved path. So naming the dispatcher `bb` and linking it into
`/usr/local/bin` produces `/usr/local/bin/bb`. That is the whole
mechanism — no bespoke installer needed.

The important detail is that `g_path` and `g_file` stay bound to the
**top-level dispatcher**, not to the sub-suite that invoked the command.
`angel setup self-install --link /usr/local/bin` links
`/Users/keith/angelbox/angel` → `/usr/local/bin/angel`, not
`.../setup-tool/...`. So the same holds for buildbox: the link name and
target come from the `bb` dispatcher, and the sub-suite is only the
mechanism.

buildbox ships a `setup-tool` sub-suite of its own, so `bb setup` is the
`setup-tool` sub-suite:

```
bb setup self-install --link /usr/local/bin --confirm
```

Note the two levels: `bb setup` dispatches into the suite, and
`self-install` is a command within it.

The failure modes are the ones `self-install` already handles: the
target directory must exist, it must be on `$PATH`, and an existing
file needs `--force`.

**`/usr/local/bin` needs root on this machine.** The link fails with
"Permission denied", and `self-install`'s error message then says "Use
--force (-f) to overwrite an existing link or file" — which is the
wrong advice, because the problem is permissions and not a file in the
way. `~/.local/bin` is user-writable and already on `$PATH`, and is
where the working install lives:

```
bb setup self-install --link "$HOME/.local/bin" --confirm
```

There is a second, lighter mechanism in use in the estate: mise's
`shell_alias`. `~/angelbox/mise/config.toml` does this:

```toml
[shell_alias]
bf="{{env.HOME}}/angelbox/bashaform/bf"
angel="{{env.HOME}}/angelbox/angel"
```

`bb` could be added the same way. The symlink is better as the default
(it works outside the directory and outside mise), but the alias is the
right fallback for a shell that has mise but no write access to
`/usr/local/bin`.

`install.sh` in the buildbox root is a thin wrapper that calls the same
`setup-tool` sub-suite, for people who would rather run a script than
remember the sub-command.

### What is in place

The dispatcher and the setup-tool sub-suite are vendored and working:

```
~/code/buildbox/
├── bb                   the dispatcher (the groan framework file)
├── bb.conf              its configuration
├── commands/
│   └── setup.sub.setup-tool.cmd.sh    `bb setup` -> ./setup-tool
└── setup-tool/
    ├── setup-tool.conf
    └── commands/        the seven setup-tool commands
```

The suite carries all seven commands: `configure`, `environment`,
`new`, `self-install`, `sync`, `update` and `version`. They are the
estate's own files, byte-identical to
`~/angelbox/setup-tool/commands/`, which are themselves byte-identical
to `~/angelbox/bashaform/setup-tool/commands/` — the framework's `sync
--scan` reports them as one copy, so there is no drift to manage.

`bb setup version` and `bb setup update` need no changes: they operate
on `g_dir` and `g_file`, which are the `bb` dispatcher's, so they report
on buildbox rather than on setup-tool.

`bb setup sync --scan` works as the framework intends: it finds `bb` as
the main executable and `setup.sub.setup-tool.cmd.sh` as the dispatcher,
and reports "All up to date".

### `bb --which`

A buildbox is installed, linked into a PATH directory, and then run
from anywhere — usually from a project tree that has nothing to do
with it. So "where does bb actually live" is a real question, and the
answer is not the directory you happen to be standing in.

`bb --which` reports the six things that identify an installation:

```
executable: /Users/keith/code/BuildBox/bb
install:    /Users/keith/code/BuildBox
command:    bb
invoked as: /Users/keith/.local/bin/bb
boxes:      /Users/keith/code/BuildBox/../boxes
bashaform:  /Users/keith/code/BuildBox/../bashaform
```

The distinction between **invoked as** and **executable** is the point.
`$0` is the path the user typed; `g_path` is the same file with
symlinks resolved. They differ exactly when there is more than one
buildbox checkout — the link says which one you asked for, the
executable says which one you got.

It is a top-level option rather than a sub-command, declared in
`bb.conf` the way the framework expects:

```bash
g_options+="--which ; where this buildbox installation lives\n"
function g_option--which () { ... }
```

`g_readConfig` sources `bb.conf` as `Custom1` before the options are
parsed, and `g_actions` dispatches any `g_option--<name>` function it
finds. So a flag defined in the config file becomes a first-class
option of the tool, and it appears in `bb --help` beside `--list` and
`--all`.

This is also the answer to "how does a project find buildbox", which
is what the global `BUILDBOX` variable was reaching for. A script that
needs to know where the tool is asks the tool:

```bash
BUILDBOX="$(bb --which | awk '/^install:/ {print $2}')"
```

That is better than a variable, because it cannot go stale — the
variable says where buildbox was when the variable was set, and the
command says where it is now.

## Project integration

### Where the configuration lives

The project is elsewhere and borrows the tool, so the configuration is
layered across three places, and a project usually declares only the
one thing that is genuinely its own.

mise reads config files from the global config and from every parent
directory of the current one, and the nearest file wins per variable.
That behaviour is verified, not assumed:

```
~/.config/mise/config.toml     global — every mise session
~/code/something-else/         the project's own config
~/code/something-else/mise.local.toml   local overrides, gitignored
```

| Tier | Carries | Who writes it |
| --- | --- | --- |
| `~/.config/mise/config.toml` | `BUILDBOX`, and the global toolchain | the user, once |
| the project's `mise.toml` | `BB_HOST`, the tools, the task | the project, in version control |
| the project's `mise.local.toml` | local overrides — a different host, a debug flag | the developer, gitignored |

**The global tier carries the toolchain, not the tool's location.**
The estate already does this for `ANGEL`:

```toml
# ~/.config/mise/config.toml
[env]
ANGEL = "{{env.HOME}}/angelbox"
```

`bb` does the same, but by asking rather than by being told — `bb
--which` reports where the installation is, so a script that needs the
path can read it from the tool itself:

```bash
BUILDBOX="$(bb --which | awk '/^install:/ {print $2}')"
```

That is better than a variable, because it cannot go stale. A variable
says where buildbox was when the variable was set; the command says
where it is now. And `bb` is on `$PATH`, so the question can be asked
from anywhere.

So a project does not repeat where buildbox lives, and does not depend
on a global variable being set. It says what is about the build, and
the location of the tool is answered on demand. This is the difference
between shape B as it could have been done and shape B as it should be
done: every project repeating the path to the tool is a project that
breaks when the tool moves.

The `mise.local.toml` tier is the escape hatch, and it is gitignored
by convention in this estate — `~/angelbox/.gitignore` lists it. So a
developer can point a project at a different host for one afternoon
without touching anything that is committed:

```toml
# ~/code/something-else/mise.local.toml
[env]
BB_HOST = "arm.large.hetzner"
```

### The project's own config

```toml
# ~/code/something-else/mise.toml
[env]
BB_HOST = "arm.large.hetzner"

[tasks.build]
description = "build on a remote host"
run = "bb build --project=$PWD"
```

`bb` is on `$PATH` (installed by `bb setup self-install`), so the task
does not need to `cd` into the buildbox tree first — the tool is found
wherever it is run from. `--project=$PWD` says which tree to sync; it
defaults to the current directory, so a project that runs the build
from its own root can leave the flag off entirely.

mise reads the local config when the working directory is inside the
project, so `cd ~/code/something-else && mise tasks` lists the build,
and `cd ~/code/something-else && mise run build` runs it.

The `mise.toml` also carries the tools the project needs — `pkl`,
`minisign`, `qemu` — so the build's local half has the same toolchain
whatever directory it is run from.

### What the project declares, and what it inherits

A project owns three things, and buildbox owns the rest:

| Declared by the project | Inherited from buildbox |
| --- | --- |
| `BB_HOST` — which host to build on | how to rent it, and from where |
| `setup.sh` / `build.sh` — what to run | how to run them, and how long to wait |
| the artefact path and checksum | how to verify it, and where to report |

The project declares *what* to build. buildbox knows *how* to build it
somewhere else and bring the result back. Neither knows anything about
the other beyond that interface.

### The `.gitignore` is part of the interface

Because the artefact arrives into the project's own tree, the project's
`.gitignore` must exclude it — or the build output becomes a commit.
`talos-build` does this today:

```
_out/
_build.log
```

buildbox cannot do this for the project; it does not own the project's
repository. But it can check: after a build, if the artefact path is
not ignored, `bb` says so. A build that leaves an untracked 481MB ISO
in the tree is a build that is one `git add -A` away from being
committed.

This is a sharper edge under shape B than it would be under shape A.
Under shape A the artefact would land in a buildbox output directory
that buildbox owns and can ignore itself. Under shape B it lands in
someone else's repository, so the check has to be the tool's.

## The generic build machinery

The parts that are not project-specific.

### The prep sub-suite

A build host is a bare cloud image. Before a project can be built on
it, the host needs the project's toolchain — and the project may not
say what that is, because a project that has never heard of buildbox
certainly has no mise config.

So buildbox supplies one.

The sub-suite is `bb prep`, and it works in three steps:

1. install mise on the host
2. write the project's **type's** mise config to `/etc/mise/config.toml`
3. run `mise install` in the project

Step 2 is the interesting one. The system config is mise's
**lowest-precedence tier**, and mise merges `[tools]` per tool and
`[tasks]` per task name. So a project with its own `mise.toml` layers
over the type's config: the project's entry for a tool replaces the
type's entry for that tool, and the project's `build` task replaces
the type's. **The project always wins.**

The type is worked out from the project — a `go.mod` means Go, a
`Cargo.toml` means Rust, a `flake.nix` means Nix — and from the
project's own mise config, which names the tools directly and is the
better answer.

The types are in `prep-tool/types/`, one TOML file each:

| Type | Marker | Tools | Build task |
| --- | --- | --- | --- |
| `go` | `go.mod` | `go = "latest"` | `go build ./...` |
| `rust` | `Cargo.toml` | `rust = "latest"` | `cargo build --release` |
| `node` | `package.json` | `node = "lts"` | `npm run build` |
| `python` | `pyproject.toml` | `python = "latest"` | `python -m build` |
| `nim` | `nimble.toml` | `nim = "latest"` | `nimble build` |
| `zig` | `build.zig` | `zig = "latest"` | `zig build` |
| `nix` | `flake.nix` | — | `nix build` |
| `base` | — | — | `make` |

Nix has no tools entry because **mise has no `nix` in its tool
registry** — Nix is a system package, not a mise tool. The prep
installs it from the official installer instead, the same way the
estate's `nixos install nix` does: refuse on NixOS, skip when it is
already there, verify afterwards.

The versions are not pinned. "latest" and "lts" are the fallback for
a project that does not say; a project that says — a `go.mod`, a
`package.json` "engines" field, a `rust-toolchain.toml` — gets what it
asked for, because a guess about a compiler version is a wrong build.

The prep script is **self-contained**. The build host has the
project's tree and nothing else, so the script that prepares it is
generated locally (`bb prep --print`) and sent over ssh with the
type's config inlined.

### `buildbox-tool/lib/provider.sh`

The one interface buildbox asks of a provider. bashaform implements it
per cloud already, so this is a thin adapter that turns bashaform
commands into the four operations a build needs:

```
provider_launch   <box>          # create the build host
provider_address  <box>          # its address
provider_destroy  <box>          # destroy it
provider_cost     <box> <hours>  # rough cost
```

### `remote-tool/lib/host.sh`

Resolving which host to build on, and in what state it is.

```
host_resolve       <project>     # -> box name, from $BB_HOST / mise / convention
host_state         <box>         # -> running | parked | absent
host_wait_ssh      <box>         # wait until ssh answers
```

The adapter that does this is `remote-tool/lib/host.sh`. It reads a
box and writes the remote configuration the `remote` sub-suite reads:

```bash
REMOTE_TARGET='root@<host>:<path>'   # the host and the remote path
REMOTE_LOCAL_DIR='<project dir>'      # the local end of the session
REMOTE_SESSION='buildbox-<proj>-<host>'
```

It is written into `config/default.conf` rather than exported, because
the sub-suite's commands run in a process of their own and the
framework sources conf files into the dispatcher that owns them.

The target is the box's *name*, not its address: the address lives in
the box's `ssh_config`, which `bb bashaform update-ip` rewrites when the
instance gets one, and ssh resolves the name through `~/.ssh/config`.
Nothing in the remote half needs to know an IP.

### `buildbox-tool/lib/artefact.sh`

What a build produces, and how it is confirmed to have arrived.

```
artefact_wait    <local-path> <timeout>   # wait for the sync to deliver it
artefact_verify  <local-path>             # the project's checksum, if it has one
```

### The commands

| Command | What it does |
| --- | --- |
| `bb build` | the whole lifecycle: rent, sync, prep, build, release |
| `bb build --follow` | the same, tailing the build log |
| `bb build --keep` | leave the host running for the next build |
| `bb build --park` | snapshot the host and stop it, to be reified later |
| `bb rent` | just create the build host, and leave it |
| `bb release` | destroy the build host |
| `bb host-select` | choose the build host: list them, or resolve one |
| `bb prep` | prepare a build host for this project |
| `bb remote sync` | start or stop the mutagen session with the host |
| `bb remote exec` | run a command on the build host |
| `bb remote test` | check the build host answers ssh |
| `bb status` | where is the build: rented, running, built, released |
| `bb setup` | install `bb` itself (the setup-tool sub-suite) |

The split is by concern, not by accident. The flat commands choose and
rent; `remote` reaches the host that was chosen — it syncs with it and
runs things on it. The seam between them is the remote configuration:
`bb host-select` translates a box into `REMOTE_TARGET`, and
`bb remote` reads it.

Neither half mentions a cloud, and neither half mentions a project:
the box is a disposable thing to be rented and destroyed, and the
project is whatever tree the session was pointed at.

### The commands and the model

buildbox is a groan dispatcher, like `mb` and `angel` and
`talos-build`'s `builder`. bashaform is a submodule beside it, and the
`g_subTool` pattern (the one `mb void` uses to dispatch into
`void-tool`) is how buildbox reaches bashaform's provider commands.

The dispatcher needs a configuration file of its own, carrying the
provider-neutral settings:

```bash
# bb.conf
BUILDBOX_BASHAFORM="${my_dir}/../bashaform"
# Where the artefacts land. Empty means the project's own tree.
BUILDBOX_OUT=""
# The tmux session a build runs in, so a dropped ssh does not kill it.
BUILDBOX_SESSION="buildbox"
# The boxes buildbox can rent a host from.
BUILDBOX_BOXES="${my_dir}/../boxes"
```

`bb.conf` is buildbox's own configuration and is read by the
dispatcher wherever it is run from. It is deliberately separate from
the mise layering: `bb.conf` says how the tool behaves, and the mise
config says where the tool is and what this project wants built. The
two do not overlap.

And a `mise.toml` for the local toolchain — `pkl` for the box model,
and the provider CLIs (`hcloud`, `awscli`, `oci`), plus `mutagen` for
the sync.

`qemu-img` is **not** in buildbox's toolchain, and should not be. It
is not in mise's registry (`mise install qemu` fails with "qemu not
found in mise tool registry"; the aqua alternative is Linux-only, so it
does not serve the local half of a build on macOS). It is also not in
Homebrew or MacPorts on this machine.

That is the right answer under shape B: `qemu-img` is a *project*
tool — only the Void project converts images — so it belongs in the
Void project's own `mise.toml`, not in buildbox's. A buildbox that
carried `qemu-img` would be carrying a dependency for one project and
paying for it in every other project's environment.

The global mise config does not need to name buildbox at all. `bb` is
on `$PATH`, and `bb --which` says where the installation is:

```bash
BUILDBOX="$(bb --which | awk '/^install:/ {print $2}')"
```

That is what makes shape B work without every project repeating the
path to the tool, and without a global variable that can go stale.

## What buildbox needs from bashaform

bashaform is a submodule of buildbox, and buildbox uses it as the
provider layer. What is already there:

| Need | bashaform has |
| --- | --- |
| launch a host | `bb bashaform launch --confirm` |
| the host's address | `bb bashaform action --ip`, and `bb bashaform update-ip` |
| ssh into it | the box's `ssh` orthogonal, and `box.ssh_config` |
| stop and destroy it | `bb bashaform action --terminate` / `destroy --confirm` |
| describe a host | the box model — `box.pkl`, `shape.pkl`, the `_instance` catalogue |
| keep it as a box | `bb bashaform <provider> snapshot --create` |

### How buildbox reaches bashaform

As a **sub-suite**, not by shelling out. `bb` is byte-identical to
`bf`, and the estate already embeds bashaform into another groan
tool — `angel bashaform` — with one line:

```bash
g_subTool "${my_dir}/../bashaform" bashaform
```

bashaform's own provider dispatchers say why this works:

> *"embedding bashaform as a sub-suite of another groan tool works
> without any cross-process state"*

So `bb bashaform hetzner launch` runs in bb's process, sharing bb's
configuration and bb's environment. Nothing is spawned, and there is
no second config to keep in sync.

**The bashaform used is the submodule, not the estate's.** The
estate's `bf.conf` points `PICKLELIB` at
`$ANGEL/bashaform/picklebox/lib.sh` — the estate's box model.
Reaching the estate's copy would read the estate's boxes instead of
buildbox's own, which is a confusion this repository already paid for
once. The submodule is there precisely so that `bb` reads its own.

What is missing, or thin:

1. **Launch is not idempotent.** `launch.cmd.sh` says so in its own
   header: running it twice leaves two servers, both billing. buildbox
   must check `bb bashaform hetzner status` before launching, and must handle
   the "a server with this name already exists" case as *use the
   existing one* rather than as an error.

2. **A way to express "this box is temporary".** A build host is
   destroyed after use. That is a fact about the box, and the box model
   should carry it — an `ephemeral` flag on the Box class, which
   `destroy --confirm` then treats as the default rather than the
   exception. Without it, "did I leave a box running?" is a question
   every operator has to ask by hand.

3. **A cost report.** The build knows the shape, the region and the
   duration; the cost is a shape price times the hours. A rough figure
   is enough, and it is what makes the workflow honest: "this build
   cost €0.015 and thirty minutes."

4. **The example boxes are stale.** `examples-hc/*/box.pkl` import
   `_location/hel1.pkl`, which no longer exists — the locations were
   consolidated into `_location/locations.pkl`. buildbox's own boxes
   should be written against the current tree, not copied from the
   examples.

## The test scenario: raw upstream Talos

The first thing buildbox has to survive is a real project that is not
built for it. `talos-build` is a framework that happens to have one
project in it; buildbox has to work with a project that has never heard
of buildbox.

So the test scenario is **the raw upstream Talos repository** —
`github.com/siderolabs/talos` at `v1.14.1` — with no buildbox in it
whatsoever. Not a buildbox demo project. The upstream repo, cloned, and
built by whatever mechanism buildbox provides.

### What the raw upstream repo looks like

Upstream is not a "build project" in the sense buildbox means. It is a
source tree with a Makefile, and it expects to be built by whoever
cloned it:

```
$ git clone --depth 1 --branch v1.14.1 https://github.com/siderolabs/talos
$ cd talos
$ make imager
```

That is the whole of it. There is no `setup.sh`, no `build.sh`, no
`mise.toml`, no box definition, no host configuration. Upstream ships:

| What | Where | What it is |
| --- | --- | --- |
| `Makefile` | 36,544 bytes | the build entry points |
| `Dockerfile` | 68,847 bytes | a multi-stage build, driven by `.kres.yaml` |
| `.kres.yaml` | 92,857 bytes | the generator that produces the Dockerfile |
| `go.mod` | — | `go 1.26.5` |

The build is **a Docker build**. `make imager` runs
`registry-imager`, which drives `docker buildx` over that Dockerfile.
The Go toolchain lives in a container image, not on the host.

### What that means for a build host

This is the important finding, and it changes the host requirements
substantially.

**The host does not need Go.** The `go 1.26.5` in `go.mod` is the
version the *container* builds with. `ENV GOTOOLCHAIN=local` in the
Dockerfile confirms it: the toolchain is pinned inside the image.

`buildbox`/`talos-build`'s `setup.sh` installs Go 1.21 on the host
anyway — and that is now arguably **wrong**, because upstream wants Go
1.26.5 and the host's Go 1.21 is not what compiles anything. It is
vestigial, or it predates the containerised build.

So the raw upstream requirements reduce to:

```
docker + buildx
git
make
```

and enough RAM and disk. That is a much smaller host requirement than
`talos-build`'s `setup.sh` implies, and it is the honest baseline.

**`GOAMD64` is already an upstream variable.** Upstream's Makefile has:

```make
GOAMD64 ?= v2
```

and the Dockerfile threads it through as a build arg
(`ARG GOAMD64`, then `GOAMD64=${GOAMD64} go build ...`). So the v1
build is a documented upstream override:

```bash
make imager INSTALLER_ARCH=amd64 PLATFORM=linux/amd64 GOAMD64=v1
```

`why-v1.md` is a *rationale* document, not a patch. There is nothing
in it that upstream does not already support.

### The artefacts upstream produces

Upstream's `make imager` builds and pushes the imager *container
image*. The ISO comes from running that image:

```bash
docker run --rm -t -v $(pwd)/_out:/out \
  "ghcr.io/siderolabs/imager:$IMAGE_TAG" \
  iso --arch amd64 --bootloader sd-boot \
  --system-extension-image ghcr.io/siderolabs/zfs:2.4.1-v1.14.1 \
  --system-extension-image ghcr.io/siderolabs/netbird:0.21.3
```

The imager writes `<platform>-<arch>.iso` into the mounted volume.

So the artefact path is `_out/metal-amd64.iso` — inside the tree, which
is what makes the two-way mutagen sync the return path.

### The gap this exposes in buildbox

Here is what the raw upstream repo does **not** have, and therefore what
buildbox must supply:

| Missing from upstream | Who provides it |
| --- | --- |
| a host to build on | buildbox — rent a box, get an address, ssh in |
| the ISO step | the project — a `build.sh` that does the `docker run` |
| the extensions chosen | the project — ZFS and NetBird are *our* choices |
| the bootloader choice | the project — `sd-boot` for the Mac Mini 3,1 |
| an artefact path | the project — `_out/metal-amd64.iso` |
| a way home | buildbox — the mutagen session |

The middle three are **project decisions that upstream cannot know**.
Upstream builds an imager; it does not know it is for a Penryn Mac
Mini with ZFS and NetBird.

So the test scenario is not "upstream plus buildbox". It is **upstream
plus a thin project layer** — and the question the test answers is how
thin that layer can be.

### The thin layer

The minimum a project contributes over raw upstream is a `build.sh`
that says what to build and where it goes:

```bash
#!/usr/bin/env bash
# build.sh — build the Talos v1 installer ISO for x86-64-v1.
set -euo pipefail

REPO_DIR="${REPO_DIR:-talos}"
OUT_DIR="${OUT_DIR:-_out}"

git clone --depth 1 --branch v1.14.1 https://github.com/siderolabs/talos.git "$REPO_DIR"
cd "$REPO_DIR"

export MAKEFLAGS="-j2"
make imager INSTALLER_ARCH=amd64 PLATFORM=linux/amd64 GOAMD64=v1

IMAGE_TAG=$(git rev-parse --short HEAD)
mkdir -p "../$OUT_DIR"
docker run --rm -t -v "../$OUT_DIR:/out" \
  "ghcr.io/siderolabs/imager:$IMAGE_TAG" \
  iso --arch amd64 --bootloader sd-boot \
  --system-extension-image ghcr.io/siderolabs/zfs:2.4.1-v1.14.1 \
  --system-extension-image ghcr.io/siderolabs/netbird:0.21.3
```

and a `setup.sh` that installs the three things the host actually
needs:

```bash
#!/usr/bin/env bash
set -euo pipefail
apt-get update -y
apt-get install -y --no-install-recommends git make docker.io
systemctl enable --now docker
```

That is the whole project. Compare it to `talos-build`'s
`project-talos-iso/`, which carries five documents, a schematic
example, and a Go 1.21 install that the build does not use.

### What the test proves

| Question | Answer from the test |
| --- | --- |
| Can buildbox build a project it has never seen? | yes — upstream is cloned by the build script, not by buildbox |
| What does the host really need? | docker, git, make. Not Go. |
| Does the GOAMD64 override need patching? | no — it is an upstream Makefile variable |
| Where does the artefact land? | `_out/` in the project tree, and the sync brings it home |
| How much is "the project"? | two short shell scripts |

The last row is the one that matters. If the project layer is two
scripts and the rest is upstream, then buildbox's value is real: the
part that is genuinely hard — renting a host, syncing a tree in and
out, and destroying the host afterwards — is not duplicated per project.

### Running the test

The scenario is worth running end to end before buildbox is generalised
further, because it exercises every part:

```bash
# on a build host, from the raw upstream clone
cd ~/code/talos && bb build --project=$PWD
```

It will cost about €0.015 for the thirty minutes, and it produces the
same `metal-amd64.iso` that `talos-build` produced — which makes the
two comparable, byte for byte if the extensions and bootloader match.



This is the part that decides how much of the plan is buildable today.
The facts are in `~/microbox/docs/PROVIDERS.md`, which research
established:

**Not every provider can take a prebuilt disk image.** Hetzner Cloud
has no image import at all — only ISO install through a console.
DigitalOcean and OCI can import an image but only a **BIOS** one:
DigitalOcean's docs say "UEFI boot is not supported", and OCI's BYOI
docs say "the image must be set up for BIOS boot".

That last point is not a small detail. The Void conversion builds a
UEFI disk — an EFI System Partition, a `BOOTX64.EFI` from
`grub-mkimage`, a `grub.cfg` on the ESP under the prefix `/boot`. A
BIOS-only provider cannot start that image. So a Void box on OCI or
DigitalOcean needs a **second build**: a BIOS variant, with an MBR
partition table and a grub built for `i386-pc` instead of
`x86_64-efi`.

That is two build variants, not one per provider. Every other
difference is a file format, and formats convert locally for free:

```
qemu-img convert -f raw -O qcow2 void-uefi.raw
qemu-img convert -f raw -O vmdk  void-uefi.raw
qemu-img convert -f raw -O vpc   void-uefi.raw
```

`qemu-img` is a project tool rather than a buildbox one — see the
toolchain note above. It converts a Void image between formats for the
target provider, and only the Void project needs it.

**The build host is not the target host.** The build needs about 2GB
of RAM (a `t3.micro`'s 1GB runs out of memory during the initramfs
build, which is documented in the AWS instance catalogue entry) and
about 2GB of disk. Most providers' cheapest offering is below that —
`e2-micro` at 1GB, `Standard_B1ls` at 0.5GB, Vultr's 512MB plan. So
the build box has to be a chosen shape, and the target the artefact
lands on can be the cheapest thing the provider sells.

**The build host needs the internet.** The Void build resolves the
kernel from Void's repository at build time, because Void publishes one
kernel series at a time and it moves.

## The Void project as the first target

The Void project is the first target, and it is the one that has been
failing. It lives in its own directory — `~/code/void` — and borrows
buildbox through a `mise.toml`, which is the shape this tool uses. It
needs two build variants:

| Variant | Boot mode | Partition table | Bootloader |
| --- | --- | --- | --- |
| `void-uefi` | UEFI | GPT + ESP | `grub-mkimage -O x86_64-efi` |
| `void-bios` | BIOS | MBR | `grub-mkimage -O i386-pc` |

The build itself is what `void-tool` already does, with one change: it
must produce a **disk image file**, not write a disk in place. That
change is what removes the failure mode that has been blocking it —
the conversion currently builds on a second volume and copies into the
donor's own disk, which destroys the donor and fails partway through.

Building an image file instead:

1. Build the root in a directory, as now.
2. Create a sparse file of the right size.
3. Partition it, format it, and copy the root into it.
4. Write the ESP into it.

The artefact is a file. It can be inspected, checksummed, converted
between formats, and uploaded to any provider that will take it.

## Open questions

These are decisions that change the shape of the work, and they are
not buildbox's to make.

*Decided:*

- **Where the build hosts live** — inside `buildbox/boxes/`, in this
  repo. Not in the estate, so `angel boxes` does not find them.
- **How long a host lives** — the project's choice per build:
  destroy (default), `--keep`, or `--park`.
- **Which host a project gets** — one per size+provider by default
  (`arm.large.hetzner` and `arm.large.aws`), overridable by `BB_HOST`.

*Still open:*

- **Does the build wait for the artefact, or poll for it?** The sync
  delivers the artefact asynchronously — the build may finish before
  mutagen has replicated it, and it may replicate a half-written file.
  The build can either wait for the file to appear and then verify it,
  or the project can declare a checksum and have buildbox verify
  against it. The second is stronger, and the first is what a project
  with no checksum gets by default.

- **Cost.** A rough estimate is enough, but a provider's price list is
  a thing that changes. The cheapest figures live in the provider's own
  API — Hetzner has one, and Vultr's is public and unauthenticated.

- **One.com.** The API is real (`https://vps.one.com/api/v1`, bearer
  token) and covers create, address, delete and redeploy. It cannot
  create images — `/my-images` is read-only — and server creation is
  opt-in per subscription, so support has to enable it. The cheapest
  shape is generous (2 vCPU / 4GB / 100GB, ~€2.99/mo), which makes it a
  good build host if the API gates are opened. Details in
  `~/microbox/docs/PROVIDERS.md`.

# BuildBox - Why?

When a heavy build is too much for your laptop or standard CI/CD runner. A Hetzner `cx53` 16vCPU/32GB for ten minutes costs less than 1c.

## BuildBox - How?

Install BuildBox locally, it appears on your command line as `bb`.

```
cd my-big-project-dir
bb build
...
```

BuildBox takes care of: 

- Renting a disposable cloud host
- Syncing the local project source on to the build host
- Installing build tools for that type of project
- Remotely invoking the build
- Bringing the built artefact home
- Destroying (or parking) the host.

The project lives elsewhere and borrows the tool. `bb` sits on your `PATH`, and a project declares what it builds—not where the build happens.

## BuildBox - needs

- **Local tools:** `git`, `ssh`, `tmux`, `mutagen`, `mise`, and `pkl` (as required by your box/config setup).
- **Cloud credentials & keys:** Provider auth for `bashaform` (Hetzner / AWS) and SSH keys configured per [boxes/KEYS.md](boxes/KEYS.md).

## Install

```bash
git clone --recurse-submodules https://github.com/keithy/buildbox.git
cd buildbox
./setup.sh
```

# buildbox

A remote build framework. Rent a disposable cloud host, build a
project on it, bring the artefact home, destroy the host.

The project is elsewhere and borrows the tool. `bb` is on your `PATH`,
and a project says what it builds — not where the build happens.

## The idea

A build that needs more CPU and more memory than a laptop has can rent
them. A Hetzner `cx43` for thirty minutes costs about a cent and a
third.

The pattern that works is rent, build, destroy. The part that is easy
to get wrong is the destroy: a build host that is left running is a
bill that keeps arriving, quietly, until someone notices. So buildbox
destroys the host even when the build failed — and says so either way.

## Install

```bash
git clone https://github.com/keithy/buildbox.git
cd buildbox
git submodule update --init --recursive
./install.sh
```

That links `bb` into `~/.local/bin`.

## Use

```bash
cd ~/code/something
bb build
```

The lifecycle:

```
bb build
     │
     ├─ 1. rent      create the build host from the box model
     ├─ 2. wait      for it to answer ssh
     ├─ 3. sync      the two-way mutagen session — source out, artefact home
     ├─ 4. prep      install the toolchain the project needs
     ├─ 5. build     run the project's build task, in tmux
     ├─ 6. release   destroy the host — ALWAYS, even when the build failed
     └─ 7. report    what was built, where it is, what it cost
```

The commands:

| Command | What it does |
| --- | --- |
| `bb build` | the whole lifecycle |
| `bb build --keep` | leave the host running for the next build |
| `bb build --park` | snapshot the host and stop it |
| `bb build-flake` | the whole lifecycle, building through the project's own Nix flake |
| `bb build-nix` | the whole lifecycle, building inside a Nix development shell |
| `bb rent` | just create the build host |
| `bb release` | destroy the build host |
| `bb host-select` | choose the build host: list them, or resolve one |
| `bb prep` | prepare a build host for this project |
| `bb remote sync` | start or stop the mutagen session with the host |
| `bb remote exec` | run a command on the build host |
| `bb remote test` | check the build host answers ssh |
| `bb setup` | install `bb` itself |

## How it works

**The build host is a box.** The same `box.pkl` model every box in the
estate uses — a shape, a region, a key. `boxes/` holds seven of them,
across Hetzner and AWS, on x86 and ARM. `bb` never mentions a cloud;
bashaform does, and buildbox embeds bashaform as a sub-suite.

**The artefact comes home through the session.** One two-way mutagen
session carries the source out *and* the artefact home, because the
build writes into the synced tree. There is no `scp` step, and the
session starts before the build, not after.

**The toolchain comes from mise.** The build host is a bare cloud
image, so it needs a Go, a Rust, a Nix. buildbox writes the project
type's mise config to `/etc/mise/config.toml` — mise's lowest-precedence
tier — so a project with its own `mise.toml` layers over it and always
wins. The prep script is generated locally and sent over ssh.

**The host is disposable.** Destroying it is the default; `--keep` and
`--park` are the exceptions, and both say what the host is still
costing.

## The build hosts

| Box | Shape | Arch | vCPU | RAM | Cost |
| --- | --- | --- | --- | --- | --- |
| `amd64.large.hetzner` | cx43 | x86 | 8 | 16GB | €0.026/hr |
| `amd64.vlarge.hetzner` | cx53 | x86 | 16 | 32GB | €0.047/hr |
| `arm.large.hetzner` | cax31 | arm | 8 | 16GB | €0.034/hr |
| `arm.vlarge.hetzner` | cax41 | arm | 16 | 32GB | €0.066/hr |
| `amd64.large.aws` | c8i.2xlarge | x86 | 8 | 16GB | ~€0.16/hr |
| `amd64.vlarge.aws` | c8i.4xlarge | x86 | 16 | 32GB | ~€0.32/hr |
| `arm.large.aws` | c8g.2xlarge | arm | 8 | 16GB | ~€0.11/hr |

16GB is exactly the peak of a Talos kernel link step, with no margin —
the buildkit container has no memory limit, so the host's RAM is the
whole budget. `vlarge` leaves headroom.

## The article

[ARTICLE.md](ARTICLE.md) is the introduction: what it does, how it is
shaped, and what happens when you point it at a project.

## More

[PLAN.md](PLAN.md) is the full design: the sync model, the box model,
the project types, the lifecycle, and the test scenario that came
first — building the raw upstream Talos repository with nothing in it
but a Makefile.

[TESTED.md](TESTED.md) is the record of what has actually been run:
which projects, on which hosts, what each build cost, and the edges
that are still there. It is worth reading before assuming anything
works.

[boxes/README.md](boxes/README.md) covers the hosts and why they are
shaped the way they are. [boxes/KEYS.md](boxes/KEYS.md) says how to
provide a key.

## Licence

MIT.

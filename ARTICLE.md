# BuildBox

*A build that needs more CPU than your laptop has, rented for the price of a coffee.*

BuildBox rents a cloud host, builds your project on it, and brings the
artefact home. The host is destroyed afterwards, so the only thing
that costs money is the time you were building.

This article is the introduction: what it does, how it is shaped, and
what happens when you point it at a project.

---

## The idea

A build that needs more CPU and more memory than a laptop has can rent
them. A Hetzner `cx43` for thirty minutes costs about a cent and a
third.

The pattern that works is rent, build, destroy.

The part that is easy to get wrong is the destroy. A build host that
is left running is a bill that keeps arriving, quietly, until someone
notices. So BuildBox destroys the host even when the build failed, and
says so either way.

```bash
cd ~/code/something
bb build
```

That is the whole interface. The lifecycle runs underneath:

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

## How it works

**The build host is a box.** The same `box.pkl` model every box in the
estate uses — a shape, a region, a key. `boxes/` holds seven of them,
across Hetzner and AWS, on x86 and ARM. `bb` never mentions a cloud;
bashaform does, and BuildBox embeds bashaform as a sub-suite.

**The artefact comes home through the session.** One two-way mutagen
session carries the source out *and* the artefact home, because the
build writes into the synced tree. There is no `scp` step, and the
session starts before the build, not after.

**The toolchain comes from mise.** The build host is a bare cloud
image, so it needs a Go, a Rust, a Nix. BuildBox writes the project
type's mise config to `/etc/mise/config.toml` — mise's
lowest-precedence tier — so a project with its own `mise.toml` layers
over it and always wins. The prep script is generated locally and sent
over ssh.

**The project says how it is built.** A project with a `justfile` is
built with `just`, a project with a `Makefile` is built with `make`,
and a project with neither falls back to the type's task. The recipe
is asked of the project, not guessed at.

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

## Three ways to build

| Command | The build is | Nix is |
|---|---|---|
| `bb build` | the project's own mechanism | not involved |
| `bb build-flake` | `nix build`, through the project's own flake | installed |
| `bb build-nix` | the project's own build, inside a development shell | installed |

`bb build-nix` provides the flake, because a package would have to know
the project's name, version, dependencies and layout, and there is no
generic answer. A development shell is the generic answer.

## What has been tested

Against real hosts, on the rented ones rather than a laptop:

- `laravel/rust`, on `amd64.large.hetzner` — **3m 21s**, and the
  artefact that came home was a 62,212,256 byte Linux ELF binary. The
  local build of the same project is a macOS Mach-O binary, so the
  artefact is the one that was built on the host.
- `formae-mcp`, on `amd64.large.hetzner` — 14,306,090 bytes, also a
  Linux ELF binary.
- **the matrix: twelve builds**, six languages each in its plain form
  and its flake form — C, C++, Go, Rust, Python and Nim. All twelve
  pass, every artefact came home as a Linux ELF binary or a wheel, and
  every host was destroyed.

The matrix lives in `~/code/buildbox-matrix`, and at
[github.com/keithy/buildbox-matrix](https://github.com/keithy/buildbox-matrix).

### What it cost

| run | host time | cost |
|---|---|---|
| `laravel/rust` | 205s (rent to release) | ~€0.0015 |
| `formae-mcp` | ~12 min (driven step by step) | ~€0.0052 |

At the cx43's rate of ~€0.026/hr, a Hetzner build host is a half-cent
affair. The build itself is the cheap part; the rent, the wait and the
prep are what cost the time.

The `laravel/rust` build took 3m 21s on the host. The same build on a
2014 dual-core i5 at 2.4GHz takes 38m 54s — about eleven times longer.

## The edges

There are some, and they are worth knowing about.

- **The provider may have no capacity.** A `cx43` in Nuremberg is not
  always available. The rent retries, up to five times, and says what
  it is doing.
- **The address comes back the same.** The provider hands back the
  same IP address it gave you last time, but the host is a different
  machine. ssh refuses a *changed* key outright, before it asks, so
  the stale `known_hosts` entry is removed first.
- **A stopped server is still billed.** `--park` snapshots the host and
  stops it; the snapshot is cheaper to keep than a running server, but
  a stopped server still costs. `--keep` leaves it running.
- **The project must be able to say how it is built.** A project with
  no manifest and no build system falls back to the type's guess, which
  is a guess.

`TESTED.md` is the record of what has actually been run: which
projects, on which hosts, what each build cost, and every edge that a
real build found. It is worth reading before assuming anything works.

## The sibling

**HydraBox** is the same idea for continuous integration. It rents the
host the same way, but it does not destroy it: it parks it, so the
nix store survives and the next build starts warm.

BuildBox is right when you want the artefact and nothing else.
HydraBox is right when you want the cache.

## More

[PLAN.md](PLAN.md) is the full design: the sync model, the box model,
the project types, the lifecycle, and the test scenario that came
first — building the raw upstream Talos repository with nothing in it
but a Makefile.

[boxes/README.md](boxes/README.md) covers the hosts and why they are
shaped the way they are. [boxes/KEYS.md](boxes/KEYS.md) says how to
provide a key.

## Licence

MIT.

# What has been tested

A record of what buildbox has been run against, and what came of it.

This is a record of what has happened, not a plan. Anything not
listed here has not been tried, and should not be assumed to work.

The dates are the days the run was made.

## The projects

| project | type | how it builds | artefact |
|---|---|---|---|
| `formae-mcp` | go | `just build` | `dist/pel/bin/formae-mcp` |
| `laravel/rust` | rust | `mise run build` | `target/release/laravel-rust-skeleton` |
| `brz` | rust | `make all` | **not yet run** |
| the matrix, twelve builds | c, cpp, go, rust, python, nim | `make all`, and `nix build` | see below |

`laravel/rust` and `formae-mcp` have been built on a rented host. The
artefact that came home was a Linux ELF binary in both cases, and the
local build of the same project is a macOS Mach-O binary — so the
artefact is the one that was built on the host.

The matrix is twelve builds — six languages, each in its plain form
and its flake form — and it lives in `~/code/buildbox-matrix`, and at
[github.com/keithy/buildbox-matrix](https://github.com/keithy/buildbox-matrix).
All twelve pass. `RESULTS.md` there has the detail.

`brz` is Breezy, a version control system in Rust with Python
bindings. Its local release build takes about four minutes; it is
worth running because it is a workspace of twelve crates rather than
one, and because it has a Makefile, so it exercises the third way a
project can say how it is built.

## The runs

| date | project | host | build | artefact |
|---|---|---|---|---|
| 2026-12-21 | `formae-mcp` | `amd64.large.hetzner` | a few seconds | 14,306,090 bytes |
| 2026-12-22 | `laravel/rust` | `amd64.large.hetzner` | **3m 21s** | 62,212,256 bytes |

The `formae-mcp` build was a few seconds — a Go binary, and the two
artefacts on the host were written 255ms apart. The whole run —
rent, sync, prep, build, release — was about twelve minutes, and
most of that was the run being driven one step at a time rather than
by `bb build` in one command. Its build log was not kept, so the
figure is from that session's account rather than from a record.

The `laravel/rust` build was 3m 21s on the host. The same build on
the laptop that ran it took **38m 54s** — a 2014 dual-core i5 at
2.4GHz, against eight vCPUs. A factor of about eleven.

The `bb build` runs that followed took 145s, 156s, 205s and 265s
total, from rent to release. The variation is the provider: a Hetzner
cx43 has no capacity at times, and the rent waits and retries.

## The build hosts

| box | shape | provider | tested |
|---|---|---|---|
| `amd64.large.hetzner` | cx43, 8 vCPU, 16GB | Hetzner, nbg1 | **yes** |
| `amd64.vlarge.hetzner` | cx53, 16 vCPU, 32GB | Hetzner, nbg1 | no |
| `arm.large.hetzner` | cax31, 8 vCPU, 16GB | Hetzner, nbg1 | no |
| `arm.vlarge.hetzner` | cax41, 16 vCPU, 32GB | Hetzner, nbg1 | no |
| `amd64.large.aws` | c8i.2xlarge, 8 vCPU, 16GB | AWS, London | no |
| `amd64.vlarge.aws` | c8i.4xlarge, 16 vCPU, 32GB | AWS, London | no |
| `arm.large.aws` | c8g.2xlarge, 8 vCPU, 16GB | AWS, London | no |

Every run has been on `amd64.large.hetzner`. The others are defined
and have never been rented.

## The project types

Eight types are defined in `prep-tool/types/`. Each declares the
tools it installs and the task that builds.

| type | tools | build task | tested |
|---|---|---|---|
| `go` | `go` | `go build ./...` | **yes** |
| `rust` | `rust` | `cargo build --release` | **yes** |
| `c` | — (from the distribution) | `make` | **yes** |
| `cpp` | — (from the distribution) | `make` | **yes** |
| `python` | `python` | `python -m build` | **yes** |
| `nim` | `nim` | `nimble build` | **yes** |
| `base` | — | `make` | partly — see below |
| `node` | `node` | `npm run build` | no |
| `zig` | `zig` | `zig build` | no |
| `nix` | — (system package) | `nix build` | **yes** |

The `base` type was used for `laravel/rust`, which has no justfile
and no Makefile, so the type's own task ran — `mise run build`. So
the *fallback* path is tested: the type's task, not the project's.

C, C++, Go, Rust, Python and Nim have all been built on a rented
host, each in its plain form and each through a Nix flake. `node` and
`zig` have been checked only for being valid — the config parses, the
tools resolve, the script generates. **Neither has been built.**

C and C++ declare no tools, and that is not an oversight: mise has no
registry entry for a C compiler, so it comes from the distribution.
The base packages install `build-essential`, which is gcc, g++ and
make, and that is what a C build needs.

`nix` is different from the rest: Nix is a system package rather than
a mise tool, so the prep installs it from the official installer. It
follows the estate's `nixos install nix` pattern: it refuses to run
on NixOS, skips the install if `/nix/store` is already there, and
verifies afterwards. That path has been run — six times, once for
each flake form.

## The ways a project can say how it is built

| the project has | buildbox runs |
|---|---|
| a justfile | `just <recipe>` — the recipe is asked of the project |
| a Makefile | `make <target>` — the target is asked of the project |
| neither | `mise run build` — the type's task |

`formae-mcp` has a justfile, and `just build` succeeded where the
type's `go build ./...` had failed — the Go module is under `cmd/`.

`laravel/rust` has neither, so the type's task ran.

`brz` has a Makefile, so `make all` — the third path, untested.

## The three builds

| command | the build is | Nix is |
|---|---|---|
| `bb build` | the project's own mechanism | not involved |
| `bb build-flake` | `nix build`, through the project's own flake | installed |
| `bb build-nix` | the project's own build, inside a development shell | installed |

`bb build-nix` provides the flake, because the project has none: a
development shell carrying the toolchain, with the project's own
build running inside it. It is a toolchain and not a package, because
a package would have to know the project's name, version,
dependencies and layout — and there is no generic answer to that. A
Rust project and a Go project are built in completely different
ways.

`bb build-flake` uses the project's own flake, and the artefact comes
home in `_out/`, because a Nix build leaves its output in
`/nix/store` and the store is not in the tree.

## The providers

Only Hetzner has been used. AWS is defined and has never been
rented, and it differs in one way that matters: the disk is a
separate volume, so destroying the host has to ask for the volume to
go as well. `--keep-volume` says not to.

## What each run cost

| run | host time | cost |
|---|---|---|
| `formae-mcp` | ~12 min (driven step by step) | ~€0.0052 |
| `laravel/rust` | 205s (`bb build`, rent to release) | ~€0.0015 |
| `laravel/rust` | 201s (the build alone) | ~€0.0015 |

At the cx43's rate of ~€0.026/hr, a Hetzner build host is a
half-cent affair. The build itself is the cheap part; the rent, the
wait and the prep are what cost the time.

## The things that only a real build found

Each of these was found by running a build, and none would have been
found by reading the code or by testing locally.

1. **mise's shims resolve nothing without mise's environment.** `bb`
   now re-runs itself under `mise exec` with its own config.
2. **`--confirm` does not survive a nested call.** The framework
   consumes it into `$CONFIRM`, and `g_declare_options` resets that
   to false in every process. It has to be passed as an argument.
3. **A build host is not in `~/.ssh/config`.** The address, the user
   and the key are passed to ssh directly.
4. **`curl | sh` breaks the mise installer.** The script `cd`s to
   unpack the archive, and a shell reading from a pipe cannot. It is
   saved to a file and run.
5. **The prep runs on the host,** where the project is at
   `/root/<project>/`, not at its local path.
6. **A session name cannot contain a dot.** `amd64.large.hetzner`
   becomes `amd64-large-hetzner`.
7. **The address is reused, with a different host key.** The provider
   hands back the same IP, and ssh refuses a *changed* key outright,
   before it asks anything. The box gets its own `box.ssh_config`, and
   the stale entry is removed first.
8. **`bb.conf` is not read in a sub-suite.** A conf file is found by
   the name of the thing that owns it, so the shared library's path
   was unset there.
9. **A symlink on the PATH breaks the framework's "being sourced"
   guard.** `~/.local/bin/bb` makes `$0` differ from `$BASH_SOURCE`.
10. **A mise task runs in the directory of the config that defines
    it.** The type's config lives in `/etc/mise`, so the build ran in
    `/` and found no `Cargo.toml`. The project path is written into
    the task.
11. **The status file comes home** over the session, so the next
    build read the last build's exit code and thought it had already
    finished.
12. **`target/` holds both the rubbish and the artefact.** The type
    says which is which: the build directories are ignored, the
    release directory is taken back out, the intermediate files are
    put back.
13. **The session was terminated while the artefact was still
    crossing.** Sixty-two megabytes takes a moment. The session now
    flushes and waits before it is terminated.
14. **The image's own setup is still running when the prep starts.**
    apt takes two locks — one for the package lists and one for the
    dpkg frontend — and the cloud-init holds both. The prep waits for
    them.
15. **The tools are installed through mise, and mise puts them in its
    own directory rather than on the PATH.** A build outside mise's
    environment cannot see them: "make: go: No such file or
    directory". The build runs under `mise exec`.
16. **A dry run rented a real host.** The nested calls were all told
    `--confirm`, whatever the dry run said.
17. **The prep script arrives on standard input, and an installer
    reads it.** The Nix installer took the rest of the script as its
    input and waited for more, for ever. The prep never finished, the
    host was never released, and the bill kept arriving.
18. **Nix's experimental features are off by default,** and a Nix
    build has no writable home — Go's cache and Cargo's registry both
    live in `$HOME`. There is no `g++` in nixpkgs either: the C++
    compiler is reached through `pkgs.stdenv.cc`.
19. **A Nix build leaves its output in the store,** which is not in the
    tree, so the artefact stayed on the host.

The matrix found nine more of its own — they are in
`~/code/buildbox-matrix/RESULTS.md`.

## The known edges

- **`~/.ssh/config` needs an Include for the build hosts.** Without
  it, the `box.ssh_config` is not read and a reused address is
  refused. The line is `Include ~/code/*/*/*/*.ssh_config`.
- **The user's `~/.ssh/known_hosts` has orphan lines** — entries with
  an empty hostname — which make `ssh-keygen -R` refuse the whole
  file. buildbox works around it by removing the address's entries by
  hand.
- **A Hetzner cx43 has no capacity at times,** and the API fails
  sometimes with a bare `EOF`. The rent retries both.
- **`bb prep` on its own runs locally,** and would try to install
  mise on the machine. It refuses, and says what to do instead.
- **The prep dominates the build time.** On the `laravel/rust`
  runs the build itself took 3m 21s and the whole run about 7m; on
  `formae-mcp` the build took seconds and the run took minutes. A
  kept host (`--keep`) amortises the prep.

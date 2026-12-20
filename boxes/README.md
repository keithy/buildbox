# The build hosts

Each directory here is a buildbox **box** — the same `box.pkl` model
bashaform uses for every box in the estate. `bf <provider> launch`
reads one and creates the server; buildbox does not know anything
about Hetzner or AWS beyond what bashaform already knows.

The naming is `<arch>.<size>.<provider>`.

| Box | Shape | Spec | Where |
| --- | --- | --- | --- |
| `arm.large.hetzner` | `cax31` | 8 vCPU / 16GB / 160GB, arm64 | nbg1 (Nuremberg) |
| `arm.large.aws` | `c8g.2xlarge` | 8 vCPU / 16GB / 40GB, arm64 | eu-west-2 (London) |

## Why ARM

Hetzner's ARM line is much cheaper than its dedicated x86 line at the
same footprint. Live prices, net:

| Shape | Arch | vCPU | RAM | €/hr |
| --- | --- | --- | --- | --- |
| `cax31` | **arm** | 8 | 16GB | **0.0336** |
| `cx43` | x86 shared | 8 | 16GB | 0.0256 |
| `cpx42` | x86 dedicated | 8 | 16GB | 0.1114 |

`cax31` is the same 8 vCPU / 16GB as `cpx42` for 30% of the price.

A build host does not care about the instruction set — the build runs
in a container whose base image is chosen for the architecture. What
cares is whether the *project's* build is architecture-portable. A
project depending on a prebuilt x86 binary does not belong on these
hosts.

## `.box.json` is committed, and it is derived

`.box.json` is the **resolved** model: every default filled in, the
location expanded, the paths made absolute. It is committed here for
readability — a build host box is a specification someone wants to
read, and the resolved model says in one place what the shape, region,
image and key actually are.

Every other box in the estate ignores it, and it is worth being clear
about why this is different:

- **It cannot replace `box.pkl`.** Every provider command goes through
  `read_box`, which requires `box.pkl` and evaluates it with pkl. With
  a valid `.box.json` and no `box.pkl`, `bf hetzner launch` fails with
  *"box.pkl not found"*. So committing it buys no functionality — pkl
  is required either way.
- **It can drift.** It is a derived file, so it disagrees with
  `box.pkl` the moment either changes, and nothing errors.

**When you change `box.pkl`, regenerate it:**

```bash
cd boxes/arm.large.hetzner && bf hetzner box
cd boxes/arm.large.aws     && bf aws box
```

Both commands rewrite `.box.json` in place. The check is cheap: the
file is regenerated exactly, so a diff after a `box.pkl` change should
be empty if nothing resolved differently.

## What is not here

**`box.ssh_config`.** The Hetzner provider does not record the launched
IP locally — it reads it from the API on demand. The local record is
the box's ssh config, and `bf update-ip` writes the address into it:

```bash
cd boxes/arm.large.hetzner && bf update-ip
```

That rewrites the `HostName` line of every `*.ssh_config` in the box
directory that mentions the box name, replacing a placeholder or a
literal IP. The file is generated per box and is not committed here,
because the address it carries changes every time a host is rented.

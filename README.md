# linux-main

My working repository for learning modern, practical Linux for a DevSecOps career, one phase at a time, following [the learning plan](linux-devsecops-learning-plan.md). The lab, `hardlab`, is two VMs from the two major distribution families, `ubu` (Ubuntu 26.04 LTS) and `rky` (Rocky Linux 10), running a small service that gets hardened, audited, broken, and recovered phase by phase.

## Phases

| Phase | Topic | Status |
| --- | --- | --- |
| 1 | Command line, filesystem, text processing, `apt` and `dnf` | in progress ([notes](NOTES.md), [facts.sh](scripts/facts.sh), [package cheat sheet](docs/package-cheatsheet.md)) |
| 2 | Users, permissions, ACLs, capabilities, `sudo`, key-only SSH | |
| 3 | Processes, sandboxed systemd services, timers, the journal | |
| 4 | LVM, LUKS2, mount options, boot recovery | |
| 5 | Network debugging, nftables/firewalld, TLS, SSH hardening | |
| 6 | SELinux, AppArmor, auditd, AIDE, CIS scans, patching | |
| 7 | Namespaces, cgroups, rootless Podman, eBPF, Ansible baseline | |

## Setup

On macOS (Apple Silicon or Intel), using [Lima](https://lima-vm.io/):

```bash
brew install lima shellcheck shfmt
```

```bash
make vms
```

```bash
make facts
```

`make vms` creates both VMs (2 CPUs, 4 GiB RAM, 20 GiB disk each; arm64 on Apple Silicon). If a template name is not found, run `limactl start --list-templates` and override it, for example `make vms UBU_TEMPLATE=template:ubuntu-lts`. Get a shell with `limactl shell ubu` or `limactl shell rky`.

## Layout

```
linux-devsecops-learning-plan.md   the plan this repository follows
Makefile                           create, stop, and destroy the VMs; run facts.sh in both; lint
scripts/facts.sh                   host inventory for either distribution family (Phase 1 deliverable)
dotfiles/.bashrc, .vimrc           shell and editor settings for the VMs
docs/package-cheatsheet.md         apt vs dnf, side by side
docs/facts-*.txt                   facts.sh output from each VM (written by `make facts`)
NOTES.md                           notes and exercises, by phase
```

Check the scripts with:

```bash
make lint
```

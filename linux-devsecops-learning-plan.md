# Learning Modern, Practical Linux for a DevSecOps Career

A seven-phase, project-based plan for learning the **core Linux skills a DevSecOps engineer uses every day**: moving fast at the command line, reasoning about users and permissions, running services under systemd, managing storage and boot, debugging networks, enforcing security controls (SELinux, AppArmor, auditd, CIS hardening), and understanding the kernel features that containers are built from. You build one lab, `hardlab`, made of two VMs from the two major distribution families (an Ubuntu server and a RHEL-compatible server). You run one small web service on both, then harden, audit, break, and recover them phase by phase. Each phase ends with a deliverable committed to a `hardlab` git repository: a runbook, a hardening baseline, and scripts you will reuse at work.

Written against **Ubuntu 26.04 LTS** ("Resolute Raccoon", April 2026), **RHEL 10** (10.3 is the current minor release) and its free rebuilds **Rocky Linux 10 / AlmaLinux 10**, **Debian 13** ("trixie"), **systemd 260**, **OpenSSH 10.x**, and the **Linux 6.18 LTS / 7.x** kernels, as of November 2026. Linux 7.4 is in its release-candidate cycle with a final release expected around December 20, 2026, and 7.3 is the likely 2026 LTS kernel; check [kernel.org's releases page](https://kernel.org/releases.html) for the current long-term branches.

> **Practise only on machines you own.** Everything here targets your own VMs. Several phases deliberately break things (lock yourself out, corrupt `fstab`, deny a service with SELinux) so you learn to recover, which is exactly why you should never practise on a shared or production host.

---

## Overview

### The mental model

Nearly every Linux question a DevSecOps engineer faces reduces to four ideas. Keep them in mind and the system stops looking like a pile of unrelated commands:

```
              ┌──────────────────────────────── user space ────────────────────────────────┐
  you ── shell ──► process (PID, UID/GID, capabilities, cgroup, namespaces, SELinux label)
                     │       │
                     │       └─ opens files: everything is a file (devices, sockets, /proc, /sys)
                     │
                     ▼ system calls (open, read, connect, execve, clone …)  ◄── seccomp filters here
              ┌──────────────────────────────── kernel ────────────────────────────────────┐
              │  DAC: mode bits + ACLs ──► MAC: SELinux / AppArmor ──► audit + eBPF observe │
              └─────────────────────────────────────────────────────────────────────────────┘
  PID 1 = systemd: starts, sandboxes, restarts, and logs every service (units, journal, timers)
```

- **Everything runs as a process with an identity.** A process has a UID/GID, a set of capabilities, a cgroup that bounds its resources, namespaces that bound what it can see, and (on hardened systems) a security label. "Why can't this service read that file?" is always a question about one of those.
- **Everything is a file.** Disks, terminals, sockets, kernel tunables (`/proc/sys`), and hardware (`/sys`) all appear as paths. If you can read, permission, and watch files, you can inspect almost anything.
- **Access control is layered.** Classic permissions (discretionary access control, DAC) are checked first, then mandatory access control (MAC: SELinux on RHEL-family systems, AppArmor on Ubuntu/Debian). A `root` process can still be denied by MAC, which is the whole point.
- **systemd is the control plane of a modern host.** It starts services, sandboxes them, restarts them on failure, schedules jobs with timers, and collects logs in the journal. Knowing systemd well is most of modern Linux administration.
- **Containers are just Linux processes** with namespaces, cgroups, capabilities, and seccomp applied. Once you understand those primitives on a bare host, container security and Kubernetes `securityContext` stop being magic.

### What changed recently

Many tutorials and courses predate the last two years of changes, and some of their advice is now wrong. As of November 2026:

| Topic | Current state |
| --- | --- |
| Ubuntu | [Ubuntu 26.04 LTS](https://documentation.ubuntu.com/release-notes/26.04/) (April 23, 2026; 26.04.1 is out) ships [sudo-rs](https://github.com/trifectatechfoundation/sudo-rs), a memory-safe Rust `sudo`, as `/usr/bin/sudo`, and the Rust [uutils coreutils](https://github.com/uutils/coreutils) as the default `ls`/`cat`/etc. (the classic C `sudo-ws` and GNU coreutils remain installable). `chrony` with Network Time Security (NTS) replaces `systemd-timesyncd` for time sync |
| RHEL family | [RHEL 10](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10) (May 2025) and [10.1](https://docs.redhat.com/en/documentation/Red_Hat_Enterprise_Linux/10/html/10.1_release_notes/new-features-and-enhancements) enable post-quantum algorithms in every predefined system-wide crypto policy, and push "image mode" ([bootc](https://bootc-dev.github.io/bootc/)) for building hosts as container images. [Rocky Linux 10](https://rockylinux.org/) and [AlmaLinux 10](https://almalinux.org/) are free rebuilds. CentOS Linux is gone (CentOS 7 ended June 2024); CentOS Stream is upstream of RHEL, not a rebuild |
| Debian | [Debian 13 "trixie"](https://www.debian.org/releases/trixie/) (August 2025) is stable and mounts `/tmp` as a RAM-backed tmpfs by default |
| systemd | [systemd 260](https://github.com/systemd/systemd/blob/main/NEWS) (March 2026) **removed SysV init script support** (`systemd-sysv-generator`, `rc-local.service`). Anything still shipping `/etc/init.d/` scripts needs a native unit file. Learn units, not init scripts |
| OpenSSH | [OpenSSH 10](https://www.openssh.com/releasenotes.html) removed DSA keys entirely and made the hybrid post-quantum key exchange `mlkem768x25519-sha256` the default. Use Ed25519 keys (or hardware-backed `ed25519-sk`) |
| Firewalls | `iptables` is a compatibility shim over **nftables** on every current distribution. Learn `nft`, plus the distro front-end (`firewalld` on RHEL-family, `ufw` on Ubuntu) |
| Networking tools | `ifconfig`, `netstat`, and `route` (net-tools) are legacy and often not installed. Use `ip` and `ss` from iproute2 |
| cgroups | cgroup v2 (the unified hierarchy) is the only supported mode on current distributions, systemd, and Kubernetes. Ignore cgroup v1 tutorials |
| Kernel | After 6.19, Linus Torvalds renumbered to **7.0** (April 2026); the jump is cosmetic. Long-term branches on kernel.org include 6.12 (end of life December 2026) and 6.18 |
| Supply chain | The [xz-utils backdoor (CVE-2024-3094)](https://nvd.nist.gov/vuln/detail/CVE-2024-3094) and [regreSSHion (CVE-2024-6387)](https://www.qualys.com/2024/07/01/cve-2024-6387/regresshion.txt) showed that a host's packages and its `sshd` are attack surface. Patching cadence and minimal installs are security controls |
| Certifications | The [RHCSA (EX200)](https://www.redhat.com/en/services/training/ex200-red-hat-certified-system-administrator-rhcsa-exam) is now based on RHEL 10 and no longer has a container-management objective group. The [LFCS](https://training.linuxfoundation.org/certification/linux-foundation-certified-sysadmin-lfcs/) remains a distribution-flexible, performance-based exam |

### The project you will build

`hardlab` is two VMs, `ubu` (Ubuntu 26.04 LTS) and `rky` (Rocky Linux 10), each running a tiny HTTP service called `notes-api` (any small app works: a Python `http.server`, a Go binary, or the FastAPI app from this repository's other plans). You run it as an unprivileged systemd service behind nginx, then lock down everything around it:

| Phase | `hardlab` gains |
| --- | --- |
| 1 | Two VMs created from code, a dotfiles repo, and a `facts.sh` script that inventories a host using only text tools |
| 2 | Service accounts, group-based file sharing, least-privilege `sudoers` drop-ins, key-only SSH, and a permissions audit script |
| 3 | `notes-api` as a sandboxed systemd service with a timer-driven backup job, journal-based logging, and a process-debugging runbook |
| 4 | An LVM-backed data volume, a LUKS-encrypted volume, correct `fstab`, and a rehearsed boot-failure recovery |
| 5 | A default-deny host firewall, nginx with TLS, hardened `sshd` with `ssh-audit` passing, NTS time sync, and a network-debugging runbook |
| 6 | SELinux enforcing (Rocky) and AppArmor enforcing (Ubuntu), auditd rules, AIDE file integrity, a CIS Level 1 scan with remediation, and automatic security updates |
| 7 | Rootless Podman, hand-built namespaces and cgroups, eBPF observability, and the whole baseline rebuilt from Ansible and cloud-init |

### Prerequisites

- **Basic computer literacy and some shell exposure.** You can open a terminal and run a command. Nothing more is assumed; Phase 1 starts from the filesystem.
- **A VM manager.** On macOS (including Apple Silicon): [Lima](https://lima-vm.io/) (used in the examples), [Multipass](https://canonical.com/multipass), or [UTM](https://mac.getutm.app/). On Linux: KVM with `virt-manager` or Lima. On Windows: Hyper-V or WSL2 for Phase 1 only (WSL2 hides the boot process and systemd defaults, so use real VMs from Phase 2). Give each VM 2 CPUs, 2–4 GB RAM, and 20 GB of disk; use **arm64** images on Apple Silicon.
- **A second disk per VM for Phase 4.** Lima can attach extra disks (`limactl disk create`); in UTM or virt-manager add one in the VM settings.
- **Git and a text editor**, plus enough `vim` or `nano` to edit files over SSH. `vimtutor` takes 30 minutes and pays for itself forever.
- **Optional:** a free [Red Hat Developer subscription](https://developers.redhat.com/products/rhel/download) if you want real RHEL instead of Rocky or Alma (useful for RHCSA practice).

### Suggested pace

At 5–8 hours a week, each phase takes one to two weeks, so the plan takes 9–12 weeks. Phases 3 (systemd) and 6 (security controls) usually need the most time. If you already administer Linux servers, skim Phases 1–2, do every deliverable anyway, and spend your time on Phases 6 and 7.

---

## Phase 1 — The Command Line, Filesystem, and Text Processing

**Goal:** move confidently around a Linux filesystem, find and read documentation, manage packages on both distribution families, and answer questions about a host with pipelines of small tools.

Read [The Linux Command Line](https://linuxcommand.org/tlcl.php) (William Shotts, free PDF) chapters 1–10 and 19–20, and skim the [Filesystem Hierarchy Standard](https://refspecs.linuxfoundation.org/FHS_3.0/fhs/index.html). Keep [explainshell](https://explainshell.com/) and [tldr](https://tldr.sh/) open for unfamiliar commands, but make `man` your first stop.

```bash
# Create the lab (Lima; run `limactl start --list-templates` for current template names)
limactl start --name=ubu template:ubuntu-26.04
limactl start --name=rky template:rocky-10
limactl shell ubu

# Where am I, what is this machine?
cat /etc/os-release
uname -r                                # kernel version
hostnamectl                             # hostname, OS, kernel, architecture, virtualization
lscpu; free -h; df -hT; lsblk

# Documentation: learn to search it
man -k 'disk usage'                     # apropos: search man page descriptions
man 5 passwd                            # section 5 = file formats; `man man` lists sections
info coreutils 'ls invocation'
command -v ss; type cd                  # is it a binary, a builtin, an alias?

# The filesystem tour
ls -la /etc /var/log /run /proc/self
readlink -f /bin                        # merged /usr: /bin is a symlink to /usr/bin
cat /proc/cpuinfo | head; ls /sys/class/net

# Finding things
find /etc -name '*.conf' -newer /etc/hostname -type f 2>/dev/null
grep -rn 'PermitRootLogin' /etc/ssh/
locate sshd_config || sudo updatedb      # plocate on modern distros

# Pipelines: answer questions, don't just list files
ps -eo user= | sort | uniq -c | sort -rn | head          # processes per user
awk -F: '$3 >= 1000 && $7 !~ /nologin|false/ {print $1, $7}' /etc/passwd   # real login users
journalctl -b --no-pager -o cat | grep -i 'fail' | sort | uniq -c | sort -rn | head
```

Learn both package managers side by side; DevSecOps work constantly crosses distribution families:

| Task | Ubuntu / Debian | RHEL / Rocky / Alma |
| --- | --- | --- |
| Refresh and upgrade | `sudo apt update && sudo apt upgrade` | `sudo dnf upgrade --refresh` |
| Install / remove | `sudo apt install nginx` / `sudo apt purge nginx` | `sudo dnf install nginx` / `sudo dnf remove nginx` |
| Which package owns a file? | `dpkg -S /usr/sbin/sshd` | `rpm -qf /usr/sbin/sshd` |
| List files in a package | `dpkg -L openssh-server` | `rpm -ql openssh-server` |
| Verify installed files against the package database | `sudo dpkg --verify` (or `debsums`) | `rpm -Va` |
| Show security updates only | `apt list --upgradable` + `/etc/apt/sources.list.d/ubuntu.sources` pockets | `dnf updateinfo list --security` |
| Package history | `/var/log/apt/history.log` | `dnf history` |

**Concepts to internalize now:**

- **Paths have meaning.** `/etc` is configuration, `/var` is variable data (logs, spools, databases), `/run` is volatile runtime state, `/usr` is read-only software, `/home` and `/root` are user data, and `/proc` and `/sys` are windows into the kernel. Knowing where something *should* be is half of troubleshooting and of spotting malware.
- **stdin, stdout, stderr, exit codes.** `>`, `>>`, `2>&1`, `|`, and `$?` are the grammar of every script and every CI step. A pipeline's exit status is its last command's unless `set -o pipefail` is on.
- **Package databases are an integrity tool.** `rpm -Va` and `dpkg --verify` tell you which installed files changed since installation, a first-pass check after a suspected compromise.
- **Packages come from signed repositories.** Learn where repository definitions live (`/etc/apt/sources.list.d/*.sources` in deb822 format, `/etc/yum.repos.d/*.repo`) and that each repository is pinned to a signing key. Never pipe a random `curl` into `sudo bash`; add vendor repositories with a scoped key instead.
- **Quoting and globbing** (`"$var"` vs `$var`, `'*.log'` vs `*.log`) cause most shell bugs. This repository's Bash scripting plan goes deep on it.

**Deliverable:** a `hardlab` git repository containing your Lima (or other) VM definitions, a `dotfiles/` folder with a sane `.bashrc` and `.vimrc`, a `docs/package-cheatsheet.md` with the table above in your own words, and `scripts/facts.sh`, which prints OS, kernel, CPU/RAM, disks, listening ports, real users, and pending security updates on **either** distribution family (detect it from `/etc/os-release`).

---

## Phase 2 — Users, Permissions, and Privilege

**Goal:** be able to explain exactly why a given process can or cannot read a given file, grant the minimum privilege a person or service needs, and set up key-based SSH access.

Read `man 7 credentials`, `man 1 chmod`, `man 5 sudoers`, `man 7 capabilities`, and the [Arch Wiki pages on users and groups](https://wiki.archlinux.org/title/Users_and_groups) and [file permissions](https://wiki.archlinux.org/title/File_permissions_and_attributes) (distribution-neutral and excellent).

```bash
# Identity
id; id www-data; getent passwd "$USER"; getent group sudo wheel
sudo cat /etc/shadow | head -3          # hashes (yescrypt "$y$" on current distros)

# Users and groups for the lab
sudo useradd --system --no-create-home --shell /usr/sbin/nologin notes   # service account
sudo groupadd ops
sudo useradd -m -G ops -s /bin/bash alice
sudo chage -l alice                     # password ageing

# Mode bits, ownership, and a shared directory
sudo install -d -o root -g ops -m 2770 /srv/shared     # setgid dir: new files inherit group "ops"
umask                                   # default 0022 (or 0002 for user-private groups)
stat -c '%A %U:%G %n' /srv/shared /etc/shadow /usr/bin/passwd

# ACLs when one owner and one group are not enough
sudo setfacl -m u:notes:rx /srv/shared
sudo setfacl -d -m g:ops:rwX /srv/shared                # default ACL for new files
getfacl /srv/shared

# Special bits: find them, because attackers do
sudo find / -xdev -perm -4000 -type f 2>/dev/null       # setuid binaries
getcap -r / 2>/dev/null                                  # file capabilities (e.g. ping)
lsattr /etc/resolv.conf; sudo chattr +i /etc/important  # immutable attribute

# Least-privilege sudo: drop-ins, validated before saving
echo 'alice ALL=(root) /usr/bin/systemctl restart notes-api, /usr/bin/journalctl -u notes-api*' \
  | sudo tee /etc/sudoers.d/alice-notes
sudo visudo -cf /etc/sudoers.d/alice-notes
sudo -l -U alice
sudo --version | head -1                # sudo-rs on Ubuntu 26.04, sudo (C) on Rocky 10
```

Then set up SSH keys from your workstation and turn off password logins:

```bash
ssh-keygen -t ed25519 -C "hardlab" -f ~/.ssh/hardlab        # or -t ed25519-sk with a FIDO2 key
ssh-copy-id -i ~/.ssh/hardlab.pub alice@<vm-ip>
# On the VM: a drop-in, so package updates never overwrite your settings
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\n' \
  | sudo tee /etc/ssh/sshd_config.d/10-hardlab.conf
sudo sshd -t && sudo systemctl reload ssh    # the unit is "sshd" on Rocky
```

Keep a second session open while you change `sshd` settings, and test a new login before closing it.

**Concepts to internalize now:**

- **Permission checks are per-process, per-operation.** The kernel checks the process's effective UID/GID and supplementary groups against the file's owner, group, mode bits, and ACL, then MAC policy. On a directory, `x` means "may traverse", `r` means "may list", and `w` means "may create, delete, and rename entries", which is why deleting a file depends on the *directory's* permissions.
- **root is a bundle of capabilities.** `CAP_NET_BIND_SERVICE`, `CAP_DAC_OVERRIDE`, `CAP_SYS_ADMIN`, and roughly forty others can be granted individually. Giving a service one capability is far safer than running it as root; `CAP_SYS_ADMIN` is "nearly root" and should alarm you.
- **setuid binaries and sudo rules are privilege-escalation paths.** A `sudoers` rule allowing `vim`, `less`, `find`, or `tar` as root is a root shell; check any rule against [GTFOBins](https://gtfobins.github.io/). Allow specific commands with specific arguments, never `ALL` for service work.
- **Service accounts have no shell and no password.** `nologin` shells, locked passwords, and one account per service limit blast radius and make audit logs meaningful.
- **Group membership is read at login.** After `usermod -aG`, the user must log in again (or run `newgrp`) for it to apply, a classic "I added them to the group and it still fails" bug.
- **PAM** (`/etc/pam.d/`) is the pluggable chain behind logins, `sudo`, and password rules. You do not need to write PAM stacks yet, but know that password quality (`pam_pwquality`) and lockout (`pam_faillock`) live there.

**Deliverable:** `docs/access-model.md` describing who and what can access `hardlab` and why, a `docs/accounts.md` inventory of every user, group, and `sudoers` drop-in you created, key-only SSH working on both VMs, and `scripts/perm-audit.sh`, which lists setuid/setgid files, file capabilities, world-writable files outside `/tmp`, users with UID 0, accounts with empty passwords, and `sudoers` rules containing `ALL` or a GTFOBins binary.

---

## Phase 3 — Processes, systemd, and Logging

**Goal:** inspect and control processes, run `notes-api` as a properly sandboxed systemd service with a scheduled job, and find any event on the host through the journal.

Read `man 1 ps`, `man 7 signal`, and the systemd man pages for [systemd.unit](https://www.freedesktop.org/software/systemd/man/latest/systemd.unit.html), [systemd.service](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html), [systemd.exec](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html) (the sandboxing options), [systemd.timer](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html), and [journalctl](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html). Lennart Poettering's older [systemd for Administrators](https://www.freedesktop.org/wiki/Software/systemd/) blog series still explains the design well.

```bash
# Processes
ps -eo pid,ppid,user,stat,%cpu,%mem,cmd --forest | less
pstree -p; top   # or htop / btop
cat /proc/$(pgrep -o sshd)/status | grep -E 'Uid|Gid|Cap'      # identity and capabilities
sudo ls -l /proc/$(pgrep -o sshd)/fd                              # open files and sockets
sudo lsof -i -P -n | grep LISTEN
kill -TERM <pid>; kill -KILL <pid>      # polite, then forced
sudo strace -f -e trace=openat,connect -p <pid>                  # what is it actually doing?
```

Now the service. Run `notes-api` as the `notes` user with sandboxing turned up, and measure the result:

```ini
# /etc/systemd/system/notes-api.service
[Unit]
Description=notes-api demo service
After=network-online.target
Wants=network-online.target

[Service]
User=notes
Group=notes
ExecStart=/opt/notes-api/bin/notes-api --listen 127.0.0.1:8080
Restart=on-failure
RestartSec=2s
StateDirectory=notes-api            # creates /var/lib/notes-api owned by notes
Environment=NOTES_DATA=/var/lib/notes-api

# Sandboxing (see systemd.exec)
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
RestrictNamespaces=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
SystemCallFilter=@system-service
SystemCallArchitectures=native
CapabilityBoundingSet=
MemoryMax=256M
TasksMax=64

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now notes-api
systemctl status notes-api
systemd-analyze security notes-api      # exposure score: aim for "OK" or better, and read every line
systemd-analyze verify /etc/systemd/system/notes-api.service
systemctl cat sshd; sudo systemctl edit nginx     # drop-in overrides, never edit vendor units
systemctl list-units --failed; systemctl list-timers

# Logs
journalctl -u notes-api -f
journalctl -p warning -b                 # warnings and worse, this boot
journalctl --since '1 hour ago' _UID=0   # everything root did
journalctl -o json-pretty -n 1 -u ssh    # structured fields you can filter on
sudo journalctl --disk-usage; sudo journalctl --vacuum-time=14d
```

Add a nightly backup as a timer instead of cron:

```ini
# /etc/systemd/system/notes-backup.service
[Service]
Type=oneshot
User=notes
ExecStart=/bin/sh -c 'tar -czf /var/backups/notes/notes-$(date +%%F).tgz -C /var/lib notes-api'

# /etc/systemd/system/notes-backup.timer
[Timer]
OnCalendar=*-*-* 02:30:00
RandomizedDelaySec=15m
Persistent=true

[Install]
WantedBy=timers.target
```

**Concepts to internalize now:**

- **Process states and signals.** Know `R`, `S`, `D` (uninterruptible, usually stuck I/O), and `Z` (zombie: a dead child whose parent has not reaped it). `SIGTERM` asks, `SIGKILL` cannot be caught, `SIGHUP` conventionally means "reload".
- **Units, targets, and dependencies.** `Wants`/`Requires` say what else must run; `After`/`Before` only say ordering. Mixing them up produces race conditions on boot.
- **Never edit files under `/usr/lib/systemd/`.** Use `systemctl edit` drop-ins in `/etc/systemd/system/<unit>.d/` so package updates do not erase your changes and reviewers can see exactly what you changed.
- **Sandboxing is defense in depth you get for free.** `ProtectSystem=strict`, `NoNewPrivileges`, an empty `CapabilityBoundingSet`, and a syscall filter mean that even an exploited `notes-api` cannot write to the OS, gain privileges, or load kernel modules. `systemd-analyze security` is a quick audit of every service on a host.
- **Timers beat cron** for services: they log to the journal, can be sandboxed, run missed jobs after downtime (`Persistent=true`), and show up in `systemctl list-timers`.
- **The journal is structured and local.** Each entry has fields (`_PID`, `_UID`, `_SYSTEMD_UNIT`) you can filter on. In production, ship logs off the host (rsyslog, Vector, Fluent Bit, or the OpenTelemetry Collector), because an attacker with root can wipe local logs.
- **SysV init scripts are dead.** systemd 260 removed support; if a vendor ships one, write a unit.

**Deliverable:** `notes-api` running on both VMs with a `systemd-analyze security` exposure score of 2.0 or lower (record before and after), the backup timer with a tested restore, unit files committed under `systemd/`, and `docs/runbook-processes.md` covering: a service won't start, a service keeps restarting, a process is pegging CPU, a disk is filling with logs, and "what ran as root in the last hour?".

---

## Phase 4 — Storage, Filesystems, and the Boot Process

**Goal:** add, grow, and encrypt storage without data loss, understand how a host boots, and recover a machine that will not.

Read the [RHEL 10 storage documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10) ("Configuring and managing logical volumes" and "Managing file systems"), the [Arch Wiki LVM](https://wiki.archlinux.org/title/LVM) and [dm-crypt](https://wiki.archlinux.org/title/Dm-crypt) pages, and `man 5 fstab`, `man 7 bootup`, and `man 7 systemd.special`.

```bash
lsblk -f; sudo blkid; findmnt; df -hT; du -xh /var | sort -h | tail

# LVM on the second disk (assume /dev/vdb; check lsblk first)
sudo pvcreate /dev/vdb
sudo vgcreate data /dev/vdb
sudo lvcreate -n notes -L 4G data
sudo mkfs.xfs /dev/data/notes            # XFS (RHEL default) or ext4 (Ubuntu default)
sudo mkdir -p /srv/notes
echo "UUID=$(sudo blkid -s UUID -o value /dev/data/notes) /srv/notes xfs defaults,nodev,nosuid,noexec 0 0" \
  | sudo tee -a /etc/fstab
sudo systemctl daemon-reload && sudo mount -a && findmnt /srv/notes
sudo lvextend -r -L +2G data/notes       # grow volume and filesystem together
sudo lvcreate -s -n notes-snap -L 1G data/notes      # snapshot before a risky change

# An encrypted volume with LUKS2
sudo lvcreate -n secrets -L 1G data
sudo cryptsetup luksFormat --type luks2 /dev/data/secrets
sudo cryptsetup open /dev/data/secrets secrets
sudo mkfs.ext4 /dev/mapper/secrets
sudo cryptsetup luksDump /dev/data/secrets | head -20     # cipher, PBKDF (argon2id)
sudo cryptsetup luksHeaderBackup /dev/data/secrets --header-backup-file ~/secrets-header.img

# Boot
systemd-analyze; systemd-analyze blame; systemd-analyze critical-chain
cat /proc/cmdline; ls /boot
mokutil --sb-state                        # Secure Boot status (on UEFI VMs)
sudo grubby --info=DEFAULT                # RHEL-family; update-grub and /etc/default/grub on Ubuntu
```

Then break it on purpose, one at a time, and recover from the console (Lima: `limactl shell` won't help once boot fails, so use the VM's serial console or UTM's display):

1. Add an `fstab` line for a UUID that does not exist. Reboot, land in emergency mode, fix it. Then learn the `nofail` option.
2. Forget the root password. Boot with `rd.break` (RHEL-family) or `init=/bin/bash` (Ubuntu) on the kernel command line, remount root read-write, reset it, and on Rocky run `touch /.autorelabel` before rebooting (SELinux).
3. Fill `/var` until a service fails, then find the culprit with `du` and `lsof +L1` (deleted files still held open).

**Concepts to internalize now:**

- **Block device → (partition) → (LVM / LUKS) → filesystem → mount point.** Every storage task is about one layer of that stack. `lsblk -f` shows it all at once.
- **Mount by UUID, not `/dev/sdX`**, because device names can change between boots.
- **Mount options are security controls.** `nodev`, `nosuid`, and `noexec` on `/tmp`, `/var/tmp`, `/dev/shm`, and data volumes appear in every CIS benchmark: they stop an attacker running dropped binaries or setuid files from writable locations.
- **The boot chain:** firmware (UEFI, with Secure Boot) → shim and GRUB → kernel + initramfs → systemd (PID 1) → `default.target`. Know which stage you are in when it fails, and that `emergency.target` and `rescue.target` exist.
- **Encryption at rest protects against stolen disks, not a running compromised host.** LUKS keys are in memory while mounted. Back up the LUKS header; losing it means losing the data. In the cloud, the provider's volume encryption is the equivalent control, and full-disk encryption bound to a TPM (`systemd-cryptenroll`) is the modern unattended-boot option.
- **Snapshots are not backups.** An LVM snapshot lives on the same disk. Backups go somewhere else and are restore-tested.

**Deliverable:** an LVM data volume holding `notes-api`'s data (move its `StateDirectory` or bind-mount it), a LUKS2 volume with a header backup stored off the VM, hardened mount options on `/tmp` and the data volume, and `docs/runbook-boot.md` with the exact recovery steps for each break-it exercise on both distribution families.

---

## Phase 5 — Networking, Firewalls, TLS, and SSH

**Goal:** debug connectivity from the link layer up to TLS, build a default-deny host firewall, publish `notes-api` through nginx with TLS, and harden SSH until an external audit passes.

Read `man 8 ip`, `man 8 ss`, the [nftables wiki](https://wiki.nftables.org/), [firewalld documentation](https://firewalld.org/documentation/), the [Mozilla server-side TLS guidelines](https://wiki.mozilla.org/Security/Server_Side_TLS), and Mozilla's [OpenSSH guidelines](https://infosec.mozilla.org/guidelines/openssh).

```bash
# Interfaces, addresses, routes, neighbours
ip -br addr; ip route; ip neigh
resolvectl status; cat /etc/resolv.conf       # systemd-resolved stub on Ubuntu
nmcli device status                           # NetworkManager on Rocky; netplan + networkd on Ubuntu server

# Who is listening, who is talking?
sudo ss -tulpn                                # listening TCP/UDP with owning process
ss -tn state established

# Debug from the bottom up
ping -c3 1.1.1.1                              # L3 reachability
dig +short example.com; dig @1.1.1.1 example.com +trace   # DNS
nc -zv 127.0.0.1 8080                         # can I open the port?
curl -sv http://127.0.0.1:8080/health         # HTTP
openssl s_client -connect example.com:443 -servername example.com </dev/null | openssl x509 -noout -dates -subject
sudo tcpdump -ni any port 8080 -c 20          # see the packets
mtr -rwc 10 example.com                       # path and loss
```

Build the firewall. On Ubuntu, write nftables directly so you see the real rules; on Rocky, use firewalld and then inspect what it generated:

```bash
# /etc/nftables.conf on ubu (enable with: sudo systemctl enable --now nftables; disable ufw if active)
#!/usr/sbin/nft -f
flush ruleset
table inet filter {
  chain input {
    type filter hook input priority filter; policy drop;
    ct state established,related accept
    ct state invalid drop
    iif lo accept
    meta l4proto { icmp, ipv6-icmp } accept
    tcp dport 22 ct state new limit rate 10/minute accept
    tcp dport { 80, 443 } accept
    log prefix "nft-drop: " counter drop
  }
  chain forward { type filter hook forward priority filter; policy drop; }
  chain output  { type filter hook output priority filter; policy accept; }
}
```

```bash
# rky
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --permanent --remove-service=cockpit --remove-service=dhcpv6-client
sudo firewall-cmd --permanent --add-service=http --add-service=https
sudo firewall-cmd --reload && sudo nft list ruleset | less
```

Then put nginx in front of `notes-api` (which stays bound to `127.0.0.1`), with a TLS certificate from a local CA ([mkcert](https://github.com/FiloSottile/mkcert) or [step-ca](https://smallstep.com/docs/step-ca/)) or Let's Encrypt via [Certbot](https://certbot.eff.org/) if your VM has a public name. Harden SSH further and verify it from outside:

```bash
# /etc/ssh/sshd_config.d/20-hardening.conf
#   AllowGroups ops
#   MaxAuthTries 3
#   LoginGraceTime 20
#   X11Forwarding no
#   AllowAgentForwarding no
#   AllowTcpForwarding no
sudo sshd -T | grep -Ei 'kex|ciphers|macs|permitroot|password'   # effective config
ssh-audit <vm-ip>                       # https://github.com/jtesta/ssh-audit, run from your workstation
update-crypto-policies --show           # rky: DEFAULT, FUTURE, FIPS, or a custom subpolicy
chronyc tracking; chronyc -N authdata   # time sync and NTS status (Ubuntu 26.04 default)
```

**Concepts to internalize now:**

- **Debug by layer.** Link (`ip link`) → address and route (`ip addr`, `ip route get <dst>`) → name resolution (`dig`, `resolvectl`) → port reachability (`nc`, `ss`, firewall counters) → application (`curl -v`) → TLS (`openssl s_client`). Most outages are DNS, a firewall, or a service bound to the wrong address.
- **`127.0.0.1` versus `0.0.0.0`.** A service listening on all interfaces is exposed unless the firewall says otherwise. Bind internal services to loopback or a private interface and put a hardened proxy in front.
- **Default-deny inbound, stateful.** Accept established traffic, loopback, ICMP (do not block it entirely; Path MTU discovery needs it), and only the ports you serve. Log and count drops so you can see what you are blocking.
- **nftables is the kernel's firewall; ufw, firewalld, and Docker all write nftables rules.** Docker and Kubernetes insert their own chains that can bypass your host rules for published ports, a common surprise.
- **TLS basics you must be able to read:** certificate chain, subject alternative names, expiry, protocol versions (TLS 1.2 minimum, 1.3 preferred), and why system-wide crypto policies (RHEL-family) exist.
- **Time is a security dependency.** TLS validation, Kerberos, log correlation, and TOTP all break with clock skew. NTS authenticates time sources.
- **SSH is your most exposed service.** Keys only, no root login, restricted groups, no forwarding unless needed, modern algorithms (OpenSSH 10 defaults are good), and ideally reachable only via a VPN, bastion, or an identity-aware tunnel.

**Deliverable:** default-deny firewalls on both VMs (committed as `nftables.conf` and a firewalld zone export), `notes-api` served over HTTPS through nginx, an `ssh-audit` report with no failures, NTS-authenticated time sync, and `docs/runbook-network.md` with a layer-by-layer checklist you test by breaking DNS, the firewall, and the listen address in turn.

---

## Phase 6 — Mandatory Access Control, Auditing, Hardening, and Patching

**Goal:** run SELinux and AppArmor in enforcing mode without disabling them when something breaks, record security-relevant events with auditd, detect file tampering, measure the hosts against a CIS benchmark, and keep them patched automatically.

Read the RHEL 10 "Using SELinux" and "Security hardening" guides in the [RHEL 10 documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10), Dan Walsh's [SELinux Coloring Book](https://people.redhat.com/duffy/selinux/selinux-coloring-book_A4-Stapled.pdf), the [AppArmor documentation](https://gitlab.com/apparmor/apparmor/-/wikis/Documentation), `man 8 auditctl`, `man 7 audit.rules`, and the free [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) for Ubuntu 26.04 / 24.04 and RHEL 10 (registration required).

**SELinux on `rky`:**

```bash
getenforce; sestatus
ls -Z /var/www /srv/notes; ps -eZ | grep nginx       # labels on files and processes
sudo semanage port -l | grep http_port_t

# Break it: point nginx at content under /srv/notes and watch the denial
sudo ausearch -m AVC -ts recent
sudo sealert -a /var/log/audit/audit.log | less      # setroubleshoot explains and suggests fixes

# Fix it the right way: label, boolean, or port, never setenforce 0
sudo semanage fcontext -a -t httpd_sys_content_t '/srv/notes(/.*)?'
sudo restorecon -Rv /srv/notes
sudo setsebool -P httpd_can_network_connect on       # let nginx proxy to 127.0.0.1:8080
```

**AppArmor on `ubu`:**

```bash
sudo aa-status
sudo apt install apparmor-utils
sudo aa-genprof /opt/notes-api/bin/notes-api         # build a profile by exercising the app
sudo aa-enforce /etc/apparmor.d/opt.notes-api.bin.notes-api
journalctl -k | grep -i apparmor                      # denials
```

**Auditing and integrity (both VMs):**

```bash
# /etc/audit/rules.d/50-hardlab.rules
#   -w /etc/passwd -p wa -k identity
#   -w /etc/shadow -p wa -k identity
#   -w /etc/sudoers -p wa -k sudoers
#   -w /etc/sudoers.d/ -p wa -k sudoers
#   -w /etc/ssh/sshd_config.d/ -p wa -k sshd
#   -a always,exit -F arch=b64 -S execve -F euid=0 -F auid>=1000 -F auid!=unset -k root-cmd
sudo augenrules --load && sudo auditctl -l
sudo ausearch -k sudoers -i; sudo aureport --auth --summary

sudo aide --init                    # baseline (aideinit on Ubuntu), then move the db off-host
sudo aide --check                   # after changing a file in /etc
```

**Benchmark, remediate, and patch:**

```bash
# rky: OpenSCAP with ComplianceAsCode content
sudo dnf install openscap-scanner scap-security-guide
oscap info /usr/share/xml/scap/ssg/content/ssg-rl10-ds.xml     # list profiles (file name varies by distro)
sudo oscap xccdf eval --profile cis_server_l1 --report cis-before.html \
  /usr/share/xml/scap/ssg/content/ssg-rl10-ds.xml

# ubu: Lynis (both families), plus Ubuntu Security Guide if you have Ubuntu Pro
sudo lynis audit system --quick

# Kernel and network hardening via sysctl
sudo sysctl kernel.kptr_restrict kernel.dmesg_restrict kernel.unprivileged_bpf_disabled \
  net.ipv4.conf.all.rp_filter net.ipv4.conf.all.accept_redirects fs.protected_symlinks

# Automatic security updates
sudo apt install unattended-upgrades && sudo dpkg-reconfigure -plow unattended-upgrades   # ubu
sudo dnf install dnf-automatic && sudo systemctl enable --now dnf-automatic.timer          # rky (set upgrade_type = security)
needrestart -r l; sudo dnf needs-restarting -r                     # what still runs old code?
```

**Concepts to internalize now:**

- **MAC confines root.** SELinux labels every process and file with a type and allows only the type pairs its policy permits; AppArmor confines programs by path-based profiles. When nginx is denied, the fix is a correct label, boolean, or port definition. "Just disable SELinux" is the single most common bad advice on the internet, and auditors and attackers both notice.
- **Read the denial, then decide.** `ausearch -m AVC` and `sealert` (SELinux) or the kernel log (AppArmor) tell you exactly which process, object, and permission were denied. `audit2allow` writes policy for you but will happily allow something dangerous; read what it generates.
- **auditd records intent, not just outcomes.** Watch identity files, privilege configuration, and root command execution by real users (`auid`, the login UID, survives `sudo`). Ship audit logs off-host; local logs are evidence an attacker can erase.
- **File integrity monitoring** (AIDE) compares the filesystem to a known-good baseline. Store the baseline database somewhere the host cannot write.
- **Benchmarks are a starting point, not a goal.** CIS Level 1 is broadly safe for servers; Level 2 and DISA [STIGs](https://public.cyber.mil/stigs/) are stricter and can break things. Scan, remediate, re-scan, and document justified exceptions. A score is evidence for auditors; the controls are what protect you.
- **Patching is the highest-value control.** Automatic security updates, a known reboot window, and `needrestart`/`needs-restarting` to find services still running vulnerable libraries. Kernel live patching (Ubuntu Livepatch, RHEL kpatch) reduces reboot pressure but does not remove it.
- **Kernel hardening knobs** (`sysctl`, boot parameters, module blacklisting) shrink attack surface. The [Kernel Self Protection Project's recommended settings](https://kspp.github.io/Recommended_Settings) explain each one.

**Deliverable:** both VMs in enforcing mode with `notes-api` and nginx working (and the SELinux and AppArmor fixes committed with explanations), auditd rules and AIDE baselines, before-and-after CIS Level 1 reports with every remaining failure either fixed or justified in `docs/exceptions.md`, a hardened `sysctl.d` drop-in, automatic security updates enabled, and `docs/runbook-incident.md` describing the first 30 minutes on a host you suspect is compromised (what to collect, in what order, and what not to touch).

---

## Phase 7 — Containers from First Principles, Observability, and Automation

**Goal:** see the kernel primitives under every container, run containers rootless, observe a host with eBPF, and rebuild the entire hardened baseline from code so you never hand-configure a server again.

Read `man 7 namespaces`, `man 7 cgroups`, `man 2 seccomp`, the kernel's [cgroup v2 documentation](https://docs.kernel.org/admin-guide/cgroup-v2.html), the [Podman documentation](https://docs.podman.io/), Brendan Gregg's [Linux performance](https://www.brendangregg.com/linuxperf.html) page and [USE method](https://www.brendangregg.com/usemethod.html), and the [Ansible getting started guide](https://docs.ansible.com/ansible/latest/getting_started/index.html).

```bash
# Namespaces by hand: a "container" with no container runtime
sudo unshare --fork --pid --mount-proc --uts --net --ipc bash
hostname box; ps aux; ip link        # own PID 1, own hostname, no network
exit
lsns                                  # namespaces on the host
sudo nsenter -t <pid> -n ss -tlpn     # step into a container's network namespace from the host

# cgroups v2: resource limits are files
systemd-cgls; systemd-cgtop
cat /sys/fs/cgroup/system.slice/notes-api.service/memory.max
sudo systemd-run --scope -p MemoryMax=50M -p CPUQuota=20% stress-ng --vm 1 --vm-bytes 100M   # watch the OOM kill

# Rootless containers with Podman
podman run --rm -it --cap-drop=ALL --read-only --security-opt=no-new-privileges \
  docker.io/library/alpine:3 sh -c 'id; cat /proc/self/status | grep -E "Cap|Seccomp"'
podman unshare cat /proc/self/uid_map            # user namespace: root inside is you outside
grep "$USER" /etc/subuid /etc/subgid
# Quadlet: a container managed as a systemd unit (~/.config/containers/systemd/notes.container)

# eBPF observability
sudo bpftrace -e 'tracepoint:syscalls:sys_enter_execve { printf("%s -> %s\n", comm, str(args.filename)); }'
sudo execsnoop-bpfcc; sudo opensnoop-bpfcc -p <pid>; sudo tcpconnect-bpfcc   # bcc tools (package names vary)

# Performance triage in 60 seconds
uptime; dmesg -T | tail; vmstat 1 5; mpstat -P ALL 1 3; pidstat 1 3; iostat -xz 1 3; free -m; sar -n DEV 1 3
```

Then make everything you built reproducible. Write an Ansible playbook (or several roles) that takes a fresh Ubuntu 26.04 or Rocky 10 VM to your full `hardlab` baseline: users and `sudoers`, SSH hardening, firewall, `notes-api` with its sandboxed unit and timer, nginx with TLS, SELinux/AppArmor configuration, auditd rules, AIDE, sysctl, and automatic updates. Bootstrap the VM with [cloud-init](https://cloudinit.readthedocs.io/) (create the admin user and SSH key), run the playbook, then run your OpenSCAP or Lynis scan in CI-style to prove the result.

```bash
ansible-playbook -i inventory.ini site.yml --check --diff     # dry run first
ansible-playbook -i inventory.ini site.yml
ansible-playbook -i inventory.ini site.yml                    # second run must report changed=0
ansible-lint
```

**Concepts to internalize now:**

- **A container is a process tree with namespaces (what it sees), cgroups (what it may use), capabilities and seccomp (what it may do), and a root filesystem from an image.** Kubernetes `securityContext` fields (`runAsNonRoot`, `capabilities.drop`, `seccompProfile`, `readOnlyRootFilesystem`) are those same kernel knobs.
- **Rootless containers use user namespaces** so that "root" inside maps to an unprivileged UID outside. A container escape from a rootless runtime lands as your user, not host root. Avoid mounting the Docker socket into anything: it is root on the host.
- **cgroup v2 limits are enforced by the kernel.** A process exceeding `memory.max` is OOM-killed inside its cgroup, which is exactly what you see as `OOMKilled` in Kubernetes.
- **eBPF lets you observe (and enforce) at the kernel with low overhead.** It underpins modern runtime security (Falco, Tetragon), networking (Cilium), and profiling. `bpftrace` one-liners are the fastest way to answer "who is executing / opening / connecting to what?".
- **Use a method for performance work.** The USE method (Utilization, Saturation, Errors for every resource) keeps you from guessing.
- **Idempotent configuration management** means running the same code twice changes nothing the second time. That property, plus code review and a scan after every run, is how a hardening baseline survives contact with a real fleet. Immutable alternatives (golden images built with Packer, or RHEL image mode with bootc) push the same idea further: rebuild and replace instead of patching in place.

**Deliverable:** a `hardlab/ansible/` directory that converges a fresh VM of either family to the full baseline with `changed=0` on the second run, a cloud-init user-data file, `notes-api` also running as a rootless Podman Quadlet with all capabilities dropped and a read-only root filesystem, a `docs/containers-from-scratch.md` write-up mapping each namespace, cgroup, and capability you used to the matching Kubernetes `securityContext` field, and a scan report produced automatically after provisioning.

---

## Beyond the Plan

- **Certification.** The [RHCSA (EX200)](https://www.redhat.com/en/services/training/ex200-red-hat-certified-system-administrator-rhcsa-exam) is a three-hour, hands-on exam on RHEL 10 (about $500 in the US) and maps to Phases 1–6 on `rky`; drill it without internet access, because the exam has only man pages and `/usr/share/doc`. The [LFCS](https://training.linuxfoundation.org/certification/linux-foundation-certified-sysadmin-lfcs/) is a two-hour performance-based exam whose domains (Operations Deployment, Networking, Storage, Essential Commands, Users and Groups) map to Phases 1–5 and 7; check its page for current weightings. After either, the [RHCE (EX294)](https://www.redhat.com/en/services/training/ex294-red-hat-certified-engineer-rhce-exam-red-hat-enterprise-linux) is an Ansible exam that extends Phase 7, and the [CKS](https://training.linuxfoundation.org/certification/certified-kubernetes-security-specialist/) builds directly on Phases 6–7.
- **Runtime security.** Deploy [Falco](https://falco.org/docs/) or [Tetragon](https://tetragon.io/docs/) on a VM and write a rule that fires when a shell spawns under `notes-api` or `/etc/shadow` is read.
- **Centralized logging and detection.** Ship journald and audit logs to [Wazuh](https://documentation.wazuh.com/), or to Loki or OpenSearch via Vector or the OpenTelemetry Collector, and build alerts for failed logins, new `sudoers` changes, and new setuid files.
- **Identity at scale.** Join a VM to [FreeIPA](https://www.freeipa.org/) (or Active Directory with SSSD) and replace local users with centrally managed identities, host-based access control, and short-lived SSH certificates.
- **Supply-chain hygiene on the host.** Build a minimal image with Packer or bootc, generate an SBOM for it with Syft, scan it with Trivy or Grype, and compare the CVE count to a default install.
- **Offensive practice.** Work through [OverTheWire Bandit](https://overthewire.org/wargames/bandit/), then Linux privilege-escalation rooms on TryHackMe or Hack The Box, and run your own `perm-audit.sh` against each machine. Knowing how attackers escalate makes you better at removing the paths.
- **Kernel internals.** Read [How Linux Works, 3rd ed.](https://nostarch.com/howlinuxworks3) end to end, then explore `/proc` and `/sys` with `bpftrace` to see the structures it describes.

---

## Best Practices

- **Never disable a security control to make something work.** Not SELinux, not AppArmor, not the firewall, not `sshd` key-only auth. Read the denial and fix the label, rule, or permission.
- **Least privilege everywhere:** one unprivileged account per service, specific `sudoers` commands instead of `ALL`, capabilities instead of root, and systemd sandboxing on every unit you own.
- **Change configuration with drop-ins** (`/etc/ssh/sshd_config.d/`, `/etc/sudoers.d/`, `/etc/systemd/system/<unit>.d/`, `/etc/sysctl.d/`) so package updates never overwrite your settings and diffs stay small. Validate before reloading: `sshd -t`, `visudo -c`, `nginx -t`, `systemd-analyze verify`, `nft -c -f`.
- **Keep a second session open** when you change SSH, firewall, or PAM settings, and test a fresh login before you close it.
- **Patch automatically and know your reboot story.** Security updates daily, kernel reboots on a schedule, and `needrestart` to find stale processes.
- **Minimize the install.** Every package is attack surface and scanner noise. Remove compilers, unused daemons, and desktop components from servers.
- **Bind to loopback, default-deny inbound, and log drops.** Expose services only through a hardened proxy or load balancer.
- **Ship logs and audit events off the host** and keep time synchronized; local logs on a compromised host are not evidence.
- **Everything as code, nothing by hand.** If you had to SSH in to fix it, the fix belongs in Ansible, cloud-init, or the image build, followed by a re-scan.
- **Learn both families.** Most organizations run Ubuntu/Debian *and* RHEL-compatible systems; know `apt` and `dnf`, AppArmor and SELinux, `ufw` and `firewalld`, and the nftables underneath both.
- **Prefer current tools:** `ip`/`ss` over `ifconfig`/`netstat`, nftables over raw `iptables`, systemd timers over cron for services, Ed25519 keys, and cgroup v2.

---

## Tools & Resources

### Official documentation

- [man7.org Linux man pages](https://man7.org/linux/man-pages/) (Michael Kerrisk), especially `credentials(7)`, `capabilities(7)`, `namespaces(7)`, `cgroups(7)`, and `signal(7)`
- [Linux kernel documentation](https://docs.kernel.org/), including the [admin guide](https://docs.kernel.org/admin-guide/) and [sysctl reference](https://docs.kernel.org/admin-guide/sysctl/)
- [systemd man pages](https://www.freedesktop.org/software/systemd/man/latest/) and [NEWS](https://github.com/systemd/systemd/blob/main/NEWS)
- [Ubuntu Server documentation](https://documentation.ubuntu.com/server/) and [26.04 LTS release notes](https://documentation.ubuntu.com/release-notes/26.04/)
- [Red Hat Enterprise Linux 10 documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10) (the security hardening, SELinux, networking, and storage guides apply to Rocky and Alma too)
- [Debian Administrator's Handbook](https://debian-handbook.info/) and [Debian 13 release notes](https://www.debian.org/releases/trixie/releasenotes)
- [Arch Wiki](https://wiki.archlinux.org/): the best distribution-neutral reference on almost every topic here
- [Filesystem Hierarchy Standard 3.0](https://refspecs.linuxfoundation.org/FHS_3.0/fhs/index.html)
- [OpenSSH release notes](https://www.openssh.com/releasenotes.html) and [manual pages](https://www.openssh.com/manual.html)

### Lab and command-line tools

- VMs: [Lima](https://lima-vm.io/), [Multipass](https://canonical.com/multipass), [UTM](https://mac.getutm.app/), [Vagrant](https://developer.hashicorp.com/vagrant), KVM/libvirt
- Distributions: [Ubuntu Server](https://ubuntu.com/download/server), [Rocky Linux](https://rockylinux.org/), [AlmaLinux](https://almalinux.org/), [Debian](https://www.debian.org/), [Fedora Server](https://fedoraproject.org/server/) for a preview of future RHEL
- Everyday helpers: [tldr](https://tldr.sh/), [explainshell](https://explainshell.com/), [ShellCheck](https://www.shellcheck.net/), `htop`/`btop`, `ncdu`, `jq`, `ripgrep`, `fd`, `tmux`
- Networking: `iproute2`, `tcpdump`, [Wireshark](https://www.wireshark.org/), `mtr`, `dig` (bind9-dnsutils / bind-utils), `nmap`, [mkcert](https://github.com/FiloSottile/mkcert), [step-ca](https://smallstep.com/docs/step-ca/)

### Security and compliance tools

- MAC: [SELinux Project](https://github.com/SELinuxProject), [AppArmor](https://apparmor.net/)
- Audit and integrity: [Linux audit (auditd)](https://github.com/linux-audit/audit-userspace), [AIDE](https://aide.github.io/)
- Benchmarks and scanners: [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks), [OpenSCAP](https://www.open-scap.org/), [ComplianceAsCode](https://github.com/ComplianceAsCode/content), [DISA STIGs](https://public.cyber.mil/stigs/), [Lynis](https://cisofy.com/lynis/), [ssh-audit](https://github.com/jtesta/ssh-audit), [Ubuntu Security Guide](https://ubuntu.com/security/certifications/docs/usg)
- Hardening references: [Kernel Self Protection Project](https://kspp.github.io/), [Mozilla OpenSSH guidelines](https://infosec.mozilla.org/guidelines/openssh), [Mozilla Server Side TLS](https://wiki.mozilla.org/Security/Server_Side_TLS), [GTFOBins](https://gtfobins.github.io/)
- Runtime security and eBPF: [bpftrace](https://bpftrace.org/), [BCC](https://github.com/iovisor/bcc), [Falco](https://falco.org/), [Tetragon](https://tetragon.io/)
- Vulnerability feeds: [Ubuntu CVE tracker](https://ubuntu.com/security/cves), [Red Hat security data](https://access.redhat.com/security/security-updates/cve), [Debian security tracker](https://security-tracker.debian.org/tracker/)

### Automation

- [Ansible documentation](https://docs.ansible.com/) and [ansible-lint](https://ansible.readthedocs.io/projects/lint/)
- [cloud-init](https://cloudinit.readthedocs.io/)
- [Podman](https://docs.podman.io/) and [Quadlet](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html)
- [bootc (image mode)](https://bootc-dev.github.io/bootc/) and [Packer](https://developer.hashicorp.com/packer)

### Books, courses, and practice

- [The Linux Command Line](https://linuxcommand.org/tlcl.php) (William Shotts, free)
- [How Linux Works, 3rd ed.](https://nostarch.com/howlinuxworks3) (Brian Ward)
- [Systems Performance, 2nd ed.](https://www.brendangregg.com/systems-performance-2nd-edition-book.html) and [BPF Performance Tools](https://www.brendangregg.com/bpf-performance-tools-book.html) (Brendan Gregg)
- [SELinux Coloring Book](https://people.redhat.com/duffy/selinux/selinux-coloring-book_A4-Stapled.pdf) (Dan Walsh and Máirín Duffy)
- [Linux Upskill Challenge](https://linuxupskillchallenge.org/): a free month-long server administration course
- [OverTheWire Bandit](https://overthewire.org/wargames/bandit/) for command-line fluency under pressure
- [Linux Foundation LFS207 / LFCS training](https://training.linuxfoundation.org/certification/linux-foundation-certified-sysadmin-lfcs/) and Red Hat's [RH124/RH134](https://www.redhat.com/en/services/training/rh199-rhcsa-rapid-track-course) courses for exam preparation

### Community and staying current

- [LWN.net](https://lwn.net/) for kernel and distribution news
- [kernel.org releases](https://kernel.org/releases.html) for supported kernel branches
- [oss-security mailing list](https://www.openwall.com/lists/oss-security/) for disclosed Linux vulnerabilities
- [r/linuxadmin](https://www.reddit.com/r/linuxadmin/) and [Unix & Linux Stack Exchange](https://unix.stackexchange.com/)

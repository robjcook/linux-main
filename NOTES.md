# Notes

## Phase 1 — The command line, filesystem, and text processing

### Exercises

Run each on **both** `ubu` and `rky` and note any difference.

- [ ] `cat /etc/os-release`, `hostnamectl`, `uname -r`: what kernel does each distribution ship, and how far apart are they?
- [ ] `readlink -f /bin /sbin /lib`: confirm both use merged `/usr`.
- [ ] `man -k 'disk usage'`, then `man 5 passwd` and `man 5 os-release`. Which man section holds file formats? Admin commands?
- [ ] `type cd ls ll`, `command -v ss`: builtin, alias, or binary?
- [ ] `ls --version | head -1` on `ubu`: Ubuntu 26.04 ships the Rust uutils `ls`. On `rky` it is GNU coreutils. Note any option that behaves differently.
- [ ] `sudo --version | head -1`: sudo-rs on `ubu`, classic sudo on `rky`.
- [ ] `ps -eo user= | sort | uniq -c | sort -rn | head`: which accounts run the most processes, and why?
- [ ] `awk -F: '$3 >= 1000 && $7 !~ /nologin|false/ {print $1, $7}' /etc/passwd`: who can actually log in?
- [ ] `find /etc -type f -newer /etc/hostname`: what changed after install?
- [ ] `journalctl -b -p warning --no-pager | head -30`: what complained during boot?
- [ ] `dpkg -S /usr/sbin/sshd` and `rpm -qf /usr/sbin/sshd`, then `sudo dpkg --verify` and `sudo rpm -Va`: which files already differ from their packages, and are they all config files?
- [ ] `apt policy openssh-server` and `dnf info openssh-server`: which OpenSSH version, from which repository?
- [ ] Work through `vimtutor` once.
- [ ] Run `make facts` and read both outputs side by side.

### Concepts in my own words

Fill these in as you work; the deliverable is your understanding, not the plan's.

**The filesystem layout.** What lives in `/etc`, `/var`, `/run`, `/usr`, `/proc`, `/sys`, and why an attacker's file in the wrong place stands out:

**stdin, stdout, stderr, and exit codes.** What `2>&1`, `|`, `$?`, and `set -o pipefail` each do:

**Package databases as an integrity check.** What `rpm -Va` / `dpkg --verify` can and cannot prove:

**Signed repositories.** Where each family defines repositories and keys, and why `curl | sudo bash` is a bad idea:

### How facts.sh works

`scripts/facts.sh` reports system, CPU and memory, block devices, filesystems, addresses, listening sockets, login-capable users, and pending security updates. Design choices worth remembering:

- **Detects the family from `/etc/os-release` without sourcing it.** It parses the file with `awk`, so a malformed or malicious `os-release` cannot run code, and it checks `ID_LIKE` as well as `ID` so Rocky, Alma, and Linux Mint are classified correctly.
- **Reads the kernel's own files** (`/proc/cpuinfo`, `/proc/meminfo`, `/proc/loadavg`, `/proc/uptime`) rather than depending on tools that may not be installed in a minimal image.
- **Defines "real users" the way the OS does**: UID inside `UID_MIN`–`UID_MAX` from `/etc/login.defs` plus a shell that allows login, and always shows UID 0, warning if more than one account has it.
- **Security updates per family.** On Debian/Ubuntu it simulates an upgrade (`apt-get -s`) and counts packages coming from a `-security` pocket, and says how old the package lists are, because stale lists mean a falsely clean result. On RHEL-family it asks `dnf updateinfo list --security`, which uses the advisory metadata Red Hat and the rebuilds publish.
- **Degrades instead of failing.** Missing tools (`ss`, `ip`, `lsblk`) are reported, not fatal, so it still produces useful output in a container or minimal install. It uses `set -uo pipefail` but not `set -e`, since many probes are expected to fail on some hosts.
- **Listening sockets show owning processes only as root**, which is itself a lesson: `ss -p` can only see processes you are allowed to inspect.

Tested in `ubuntu:26.04` and `rockylinux/rockylinux:10` containers; run `make facts` to see it on the real VMs.

# Package management: apt vs dnf

The same job on both distribution families. DevSecOps work crosses them constantly, so learn the pairs, not one side.

| Task | Ubuntu / Debian (`apt`, `dpkg`) | RHEL / Rocky / Alma (`dnf`, `rpm`) |
| --- | --- | --- |
| Refresh metadata | `sudo apt update` | `sudo dnf makecache` (or let `--refresh` do it) |
| Upgrade everything | `sudo apt upgrade` (`full-upgrade` may remove packages) | `sudo dnf upgrade --refresh` |
| Security updates only | `sudo unattended-upgrade --dry-run -d` or simulate: `apt-get -s upgrade \| grep -- -security` | `sudo dnf upgrade --security`; list with `dnf updateinfo list --security` |
| Install / remove | `sudo apt install nginx` / `sudo apt remove nginx` | `sudo dnf install nginx` / `sudo dnf remove nginx` |
| Remove including config | `sudo apt purge nginx` | no equivalent: config in `/etc` is left as `.rpmsave` if you changed it |
| Remove orphaned dependencies | `sudo apt autoremove` | `sudo dnf autoremove` |
| Search by name or description | `apt search tcpdump` | `dnf search tcpdump` |
| Show package details | `apt show openssh-server` | `dnf info openssh-server` |
| Which package owns a file? | `dpkg -S /usr/sbin/sshd` | `rpm -qf /usr/sbin/sshd` |
| Which package *would* provide a file? | `apt-file search bin/dig` (install `apt-file`) | `dnf provides '*/bin/dig'` |
| List files in an installed package | `dpkg -L openssh-server` | `rpm -ql openssh-server` |
| List config files of a package | `dpkg-query -W -f='${Conffiles}\n' openssh-server` | `rpm -qc openssh-server` |
| Verify installed files against the package database | `sudo dpkg --verify` (or `debsums -c`) | `sudo rpm -Va` |
| Installed version | `dpkg -l openssh-server` | `rpm -q openssh-server` |
| Available versions and origin | `apt policy openssh-server` | `dnf list --showduplicates openssh-server` |
| History of changes | `/var/log/apt/history.log`, `/var/log/dpkg.log` | `dnf history`, `dnf history info <id>` |
| Undo a transaction | no built-in undo; reinstall a version with `apt install pkg=ver` | `sudo dnf history undo <id>` |
| Hold a version | `sudo apt-mark hold pkg` | `sudo dnf versionlock add pkg` (plugin) |
| Repository definitions | `/etc/apt/sources.list.d/*.sources` (deb822 format) | `/etc/yum.repos.d/*.repo` |
| Repository signing keys | `/usr/share/keyrings/`, `/etc/apt/keyrings/` referenced by `Signed-By:` | `gpgkey=` in the `.repo`; imported keys: `rpm -q gpg-pubkey` |
| Does a running service need a restart after updates? | `sudo needrestart -r l` | `sudo dnf needs-restarting -r` (reboot needed?) / `-s` (services) |

## Reading the output of a verify

`rpm -Va` and `dpkg --verify` print one line per file that differs from what the package installed:

```
S.5....T.  c /etc/ssh/sshd_config      # size, digest, and mtime changed; "c" = config file
..5......    /usr/bin/ls               # digest changed on a binary: investigate
```

- `S` size, `M` mode, `5` digest, `L` symlink, `U` user, `G` group, `T` mtime (`?` means the check could not run, often a permissions issue: run with `sudo`).
- Config files you edited are expected to differ. A changed **binary** or library under `/usr` is not: reinstall it, then treat the host as suspect.
- The package database itself lives on the host, so a root-level attacker can tamper with it. This is a first-pass check, not proof. File integrity tools with an off-host baseline (AIDE, Phase 6) are the stronger control.

## Rules I follow

- Never `curl ... | sudo bash`. Add a vendor repository with its key scoped by `Signed-By:` (apt) or `gpgkey=` + `gpgcheck=1` (dnf), so the key can sign only that repository.
- Keep `gpgcheck=1` and `repo_gpgcheck` where supported; never install with `--nogpgcheck` or `--allow-unauthenticated`.
- Install the smallest set of packages. Every package is attack surface and scanner noise.

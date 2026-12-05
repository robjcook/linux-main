#!/usr/bin/env bash
# facts.sh: inventory a Linux host using only standard text tools.
#
# Works on Debian/Ubuntu and RHEL-family (Rocky, Alma, RHEL, Fedora) hosts.
# Run as a normal user for most facts; run with sudo to see which process
# owns each listening socket.
#
# Usage: facts.sh [--no-updates] [-h|--help]

set -uo pipefail

check_updates=1

usage() {
  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
}

while (($#)); do
  case $1 in
    --no-updates) check_updates=0 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'facts.sh: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

have() { command -v "$1" >/dev/null 2>&1; }

section() { printf '\n== %s ==\n' "$1"; }

# Print "key: value" with aligned keys.
kv() { printf '%-16s %s\n' "$1:" "$2"; }

if [[ $(uname -s) != Linux ]]; then
  printf 'facts.sh: this is %s, not Linux\n' "$(uname -s)" >&2
  exit 1
fi

# --- Distribution family ---------------------------------------------------
# /etc/os-release is a shell-compatible key=value file (see os-release(5)).
# Read it in a subshell-free way without sourcing it, so a malformed file
# cannot run code.
os_field() {
  local key=$1
  awk -F= -v k="$key" '$1 == k { v = substr($0, index($0, "=") + 1); gsub(/^"|"$/, "", v); print v; exit }' /etc/os-release
}

os_id=$(os_field ID)
os_like=$(os_field ID_LIKE)

case " $os_id $os_like " in
  *" debian "* | *" ubuntu "*) family=debian ;;
  *" rhel "* | *" fedora "* | *" centos "*) family=rhel ;;
  *) family=unknown ;;
esac

section "System"
kv "Hostname" "$(uname -n)"
kv "OS" "$(os_field PRETTY_NAME)"
kv "Family" "$family"
kv "Kernel" "$(uname -r)"
kv "Architecture" "$(uname -m)"
if have systemd-detect-virt; then
  kv "Virtualization" "$(systemd-detect-virt 2>/dev/null || echo none)"
fi
if [[ -r /proc/uptime ]]; then
  read -r up_seconds _ </proc/uptime
  up_seconds=${up_seconds%.*}
  kv "Uptime" "$((up_seconds / 86400))d $((up_seconds % 86400 / 3600))h $((up_seconds % 3600 / 60))m"
fi
kv "Init (PID 1)" "$(cat /proc/1/comm 2>/dev/null || echo unknown)"

# --- CPU and memory --------------------------------------------------------
section "CPU and memory"
# x86 reports "model name"; arm64 often reports only implementer/part IDs
# (lscpu shows "-" in many VMs), so fall back to those.
cpu_model=$(awk -F': *' '/^model name/ { print $2; exit }' /proc/cpuinfo)
if [[ -z $cpu_model ]]; then
  cpu_model=$(awk -F': *' '
    /^CPU implementer/ && !i { i = $2 }
    /^CPU part/ && !p { p = $2 }
    END { if (i) printf "implementer %s, part %s", i, p }' /proc/cpuinfo)
fi
kv "CPU model" "${cpu_model:-unknown}"
kv "CPUs" "$(grep -c '^processor' /proc/cpuinfo)"
kv "Load average" "$(cut -d' ' -f1-3 /proc/loadavg)"
# /proc/meminfo reports kB; convert to MiB.
awk '
  /^MemTotal:/     { t = $2 }
  /^MemAvailable:/ { a = $2 }
  /^SwapTotal:/    { s = $2 }
  END {
    printf "%-16s %d MiB\n", "Memory total:", t / 1024
    printf "%-16s %d MiB (%.0f%%)\n", "Memory avail:", a / 1024, 100 * a / t
    printf "%-16s %d MiB\n", "Swap total:", s / 1024
  }' /proc/meminfo

# --- Disks -----------------------------------------------------------------
section "Block devices"
if have lsblk; then
  # Exclude ram (1), loop (7), and nbd (43) devices, which are noise here.
  lsblk -e 1,7,43 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS 2>/dev/null \
    || lsblk -e 1,7,43 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
else
  echo "lsblk not installed (util-linux)"
fi

section "Filesystems (real, not virtual)"
df -hT -x tmpfs -x devtmpfs -x overlay -x squashfs -x efivarfs 2>/dev/null || df -h

# --- Network ---------------------------------------------------------------
section "Addresses"
if have ip; then
  ip -br addr
else
  echo "ip not installed (iproute2)"
fi

section "Listening sockets"
if have ss; then
  if ((EUID != 0)); then
    echo "(run with sudo to see owning processes)"
  fi
  # -H: no header, -t/-u: TCP/UDP, -l: listening, -p: process, -n: numeric
  ss -Htulpn | awk '{ printf "%-5s %-28s %s\n", $1, $5, $7 }' | sort -u
else
  echo "ss not installed (iproute2)"
fi

# --- Users -----------------------------------------------------------------
section "Login-capable users"
# Real users have a UID in the range login.defs reserves for people and a
# shell that allows login. UID 0 is always listed because it matters.
uid_min=$(awk '$1 == "UID_MIN" { print $2 }' /etc/login.defs 2>/dev/null)
uid_max=$(awk '$1 == "UID_MAX" { print $2 }' /etc/login.defs 2>/dev/null)
getent passwd | awk -F: -v min="${uid_min:-1000}" -v max="${uid_max:-60000}" '
  ($3 == 0 || ($3 >= min && $3 <= max)) && $7 !~ /(nologin|false|sync|shutdown|halt)$/ {
    printf "%-16s uid=%-6s %s\n", $1, $3, $7
  }'

uid0=$(getent passwd | awk -F: '$3 == 0 { n++ } END { print n + 0 }')
if ((uid0 > 1)); then
  printf 'WARNING: %d accounts have UID 0\n' "$uid0"
fi

# --- Pending security updates ----------------------------------------------
section "Pending security updates"
if ((check_updates == 0)); then
  echo "skipped (--no-updates)"
elif [[ $family == debian ]]; then
  lists=/var/lib/apt/lists
  # List files may be compressed (*_Packages.lz4 in container images).
  if compgen -G "$lists/*_Packages*" >/dev/null; then
    # The list files keep the mirror's Last-Modified time, so their mtime
    # says nothing about when *we* refreshed. apt touches lists/partial on
    # every update, which does.
    refreshed=$(stat -c %Y "$lists/partial" 2>/dev/null || stat -c %Y "$lists")
    age_h=$((($(date +%s) - refreshed) / 3600))
    echo "(package lists refreshed ${age_h}h ago; run 'sudo apt update' first if that is stale)"
    # A simulated upgrade prints one "Inst" line per package; the target
    # version's origin includes "-security" for security pocket updates.
    apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null \
      | awk '/^Inst/ && /-security/ { n++; print "  " $2 } END { print n + 0 " security update(s)" }'
  else
    echo "no package lists yet; run 'sudo apt update' first"
  fi
elif [[ $family == rhel ]]; then
  if have dnf; then
    if out=$(timeout 120 dnf -q updateinfo list --security 2>&1); then
      if [[ -z $out ]]; then
        echo "0 security update(s)"
      else
        printf '%s\n' "$out" | awk '{ print "  " $0 } END { print NR " package(s) with security updates" }'
      fi
    else
      echo "dnf could not read update metadata (offline, or no cache yet):"
      printf '%s\n' "$out" | tail -3 | sed 's/^/  /'
    fi
  else
    echo "dnf not found"
  fi
else
  echo "unknown distribution family; not checked"
fi

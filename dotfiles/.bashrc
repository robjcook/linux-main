# ~/.bashrc additions for hardlab VMs. Source from the distro's own .bashrc:
#   [ -f ~/dotfiles/.bashrc ] && . ~/dotfiles/.bashrc
# shellcheck shell=bash

# Interactive shells only.
case $- in
  *i*) ;;
  *) return ;;
esac

# History: big, timestamped, shared across sessions, no duplicates.
HISTSIZE=50000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth:erasedups
HISTTIMEFORMAT='%F %T  '
shopt -s histappend cmdhist checkwinsize globstar
PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}"

# Prompt: user@host, distro ID, cwd, and last exit status when non-zero.
# Red for root, so you always know when you are privileged.
__os_id=$(awk -F= '$1 == "ID" { gsub(/"/, "", $2); print $2 }' /etc/os-release 2>/dev/null)
__status() { local s=$?; ((s)) && printf '[%d] ' "$s"; }
if ((EUID == 0)); then __c='\[\e[1;31m\]'; else __c='\[\e[1;32m\]'; fi
PS1='$(__status)'"${__c}"'\u@\h\[\e[0m\]('"${__os_id}"') \[\e[1;34m\]\w\[\e[0m\]\$ '

export EDITOR=vim VISUAL=vim PAGER=less LESS='-R -F -X'
export SYSTEMD_LESS='FRXMK'

# Safer and more informative defaults.
alias ls='ls --color=auto'
alias ll='ls -alF'
alias grep='grep --color=auto'
alias cp='cp -i' mv='mv -i'
alias ports='sudo ss -tulpn'
alias jctl='journalctl -e --no-hostname'
alias failed='systemctl list-units --failed'
alias osr='cat /etc/os-release'

# Which package owns this file? Works on both families.
owns() {
  local f
  f=$(readlink -f -- "$1") || return
  if command -v dpkg >/dev/null; then dpkg -S -- "$f"; else rpm -qf -- "$f"; fi
}

#!/usr/bin/env bash
# Remove enigma-dots configs, optionally restoring the last backup.
set -euo pipefail

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin"
BACKUP_ROOT="$DATA/enigma-dots/backups"

ASSUME_YES=0
RESTORE=0
while (($#)); do
  case "$1" in
    -y|--yes) ASSUME_YES=1 ;;
    --restore) RESTORE=1 ;;
    -h|--help)
      echo "Usage: ./uninstall.sh [-y] [--restore]"
      echo "  --restore  restore the most recent enigma-dots backup"
      exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

confirm() {
  (( ASSUME_YES )) && return 0
  local a
  read -r -p "  $1 [y/N] " a
  [[ $a =~ ^[Yy]$ ]]
}

ITEMS=(mango noctalia foot fuzzel gtk-3.0 gtk-4.0 xsettingsd qt5ct qt6ct)

echo
echo "  This removes the enigma-dots Mango configs from:"
echo "    $CONFIG/{mango,noctalia,foot,fuzzel,gtk-*,xsettingsd,qt*ct}"
echo "    $BIN/enigma-monitors"
echo

if ! confirm "Continue?"; then echo "  Aborted."; exit 0; fi

# Safety copy of the current state first.
stamp="$(date +%Y%m%d-%H%M%S)"
tmp="$DATA/enigma-dots/uninstall-$stamp"
mkdir -p "$tmp"
for d in "${ITEMS[@]}"; do
  [[ -e $CONFIG/$d ]] && cp -a "$CONFIG/$d" "$tmp/" 2>/dev/null || true
done
echo "  · current state saved to $tmp"

for d in "${ITEMS[@]}"; do
  rm -rf "$CONFIG/$d"
done
rm -rf "$DATA/enigma-dots/wallpapers"
rm -f "$BIN/enigma-monitors"
echo "  ✓ configs removed"

# Restore the newest backup, if requested and available.
if (( RESTORE )); then
  latest="$(ls -1d "$BACKUP_ROOT"/*/ 2>/dev/null | sort | tail -n1 || true)"
  if [[ -n $latest && -d $latest ]]; then
    echo "  · restoring from $latest"
    cp -a "$latest/." "$CONFIG/"
    echo "  ✓ backup restored"
  else
    echo "  ! no backup found in $BACKUP_ROOT"
  fi
fi

echo
echo "  Done. Log out to end the session."
echo

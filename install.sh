#!/usr/bin/env bash
# enigma-dots installer — MangoWM setup for Arch / CachyOS
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
ASSUME_YES=0
SKIP_MONITORS=0
SKIP_BACKUP=0
SKIP_PACKAGES=0
KEYBOARD=""
MISSING_PKGS=()

# shellcheck source=lib/ui.sh
source "$ROOT/lib/ui.sh"
# shellcheck source=lib/pkg.sh
source "$ROOT/lib/pkg.sh"

usage() {
  cat <<EOF
enigma-dots installer

Usage: ./install.sh [options]

Options:
  -n, --dry-run        Show what would happen, change nothing
  -y, --yes            Answer yes to all prompts
      --no-monitors    Do not run monitor detection (do it later)
      --no-backup      Do not back up existing configs (not recommended)
      --skip-packages  Do not install packages (assume dependencies are present)
  -k, --keyboard LAYOUT  XKB keyboard layout (default: ask, e.g. us, latam, de)
  -h, --help           Show this help

After install, log out and pick "Mango" in your display manager.
Re-run monitor setup any time with: enigma-monitors
EOF
}

while (($#)); do
  case "$1" in
    -n|--dry-run) DRY_RUN=1 ;;
    -y|--yes) ASSUME_YES=1 ;;
    --no-monitors) SKIP_MONITORS=1 ;;
    --no-backup) SKIP_BACKUP=1 ;;
    --skip-packages) SKIP_PACKAGES=1 ;;
    -k|--keyboard)
      (($# >= 2)) || { ui_err "-k/--keyboard needs a layout (e.g. us, latam)"; exit 1; }
      KEYBOARD="$2"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) ui_err "unknown option: $1"; usage; exit 1 ;;
  esac
  shift
done

die() { ui_err "$*"; exit 1; }

# ── paths ────────────────────────────────────────────────────────────────
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin"
ENIGMA_DATA="$DATA/enigma-dots"
WALLPAPER_DIR="$ENIGMA_DATA/wallpapers"
WALLPAPER="$WALLPAPER_DIR/ign_PlasticBeach-1.png"
BACKUP_ROOT="$HOME/.local/share/enigma-dots/backups"

# ── step 1: preflight ────────────────────────────────────────────────────
preflight() {
  ui_step 1 7 "Preflight"
  (( EUID != 0 )) || die "Run this as your normal user, not root (sudo is used where needed)."
  command -v pacman >/dev/null 2>&1 || die "This installer targets Arch-based systems (pacman not found)."
  [[ -f /etc/arch-release ]] || ui_warn "Not an Arch-based system? Continuing anyway."

  local os="Arch Linux"
  if grep -qi cachyos /etc/os-release 2>/dev/null || [[ -f /etc/cachyos-release ]]; then
    os="CachyOS"
  fi
  ui_info "System: $os ($(uname -m))"
  ui_info "Config target: $CONFIG"
  ui_info "User: $USER"

  if [[ -d $CONFIG/mango ]]; then
    ui_warn "Existing MangoWM config found — it will be backed up first."
  fi
}

# ── step 2: packages ─────────────────────────────────────────────────────
install_all_packages() {
  ui_step 2 7 "Packages & repositories"
  bootstrap_gum

  # Every entry is verified before installing; unknown names are reported.
  mapfile -t OFFICIAL < <(grep -vE '^\s*(#|$)' "$ROOT/packages/official.txt")
  mapfile -t CHAOTIC  < <(grep -vE '^\s*(#|$)' "$ROOT/packages/chaotic.txt")
  mapfile -t CACHYOS  < <(grep -vE '^\s*(#|$)' "$ROOT/packages/cachyos.txt")

  # chaotic-aur is only needed if one of its packages is still missing.
  need_chaotic=0
  for p in "${CHAOTIC[@]}"; do
    pkg_installed "$p" || need_chaotic=1
  done
  (( need_chaotic )) && ensure_chaotic_aur

  install_pkgs "official/extra" "${OFFICIAL[@]}" || true
  ((${#CACHYOS[@]})) && { install_pkgs "cachyos" "${CACHYOS[@]}" || true; }
  ((${#CHAOTIC[@]}))  && { install_pkgs "chaotic-aur" "${CHAOTIC[@]}" || true; }

  if ((${#MISSING_PKGS[@]})); then
    ui_warn "Some packages were not available:"
    printf '      %s\n' "${MISSING_PKGS[@]}"
    ui_info "Install them manually (AUR helper if needed), then re-run."
    ui_confirm "Continue without the missing packages?" n || die "Aborted."
  fi
}

# ── step 3: keyboard ─────────────────────────────────────────────────────
detect_keyboard() {
  local kb=""
  if [[ -f $CONFIG/mango/miur/input.conf ]]; then
    kb="$(sed -n 's/^xkb_rules_layout=\(.*\)/\1/p' "$CONFIG/mango/miur/input.conf" | head -n1)"
  fi
  printf '%s' "${kb:-us}"
}

choose_keyboard() {
  ui_step 3 7 "Keyboard layout"
  local detected
  detected="$(detect_keyboard)"
  if [[ -z $KEYBOARD ]]; then
    if (( ASSUME_YES )); then
      KEYBOARD="$detected"
    else
      KEYBOARD="$(ui_input "XKB layout (us, latam, de, fr…)" "$detected")"
    fi
  fi
  [[ $KEYBOARD =~ ^[A-Za-z0-9_,-]+$ ]] || die "Invalid keyboard layout: $KEYBOARD"
  ui_ok "keyboard layout: $KEYBOARD"
}

# ── step 4: backup ───────────────────────────────────────────────────────
backup_existing() {
  ui_step 4 7 "Backup"
  if (( SKIP_BACKUP )); then
    ui_warn "Backup skipped (--no-backup)"
    return 0
  fi

  local -a items=(mango noctalia foot fuzzel gtk-3.0 gtk-4.0 xsettingsd qt5ct qt6ct)
  local stamp dest found=0 d
  stamp="$(date +%Y%m%d-%H%M%S)"
  dest="$BACKUP_ROOT/$stamp"

  for d in "${items[@]}"; do
    if [[ -e $CONFIG/$d ]]; then found=1; fi
  done

  if (( ! found )); then
    ui_info "Nothing to back up — clean system."
    return 0
  fi

  if (( DRY_RUN )); then
    ui_info "[dry-run] would back up existing configs to $dest"
    return 0
  fi

  mkdir -p "$dest"
  for d in "${items[@]}"; do
    [[ -e $CONFIG/$d ]] && cp -a "$CONFIG/$d" "$dest/"
  done
  ui_ok "backed up to $dest"
  LAST_BACKUP="$dest"
}

# ── step 5: configs & assets ─────────────────────────────────────────────
install_files() {
  ui_step 5 7 "Installing configuration"

  local tree
  for tree in mango foot fuzzel gtk-3.0 gtk-4.0 xsettingsd qt5ct qt6ct; do
    [[ -d $ROOT/config/$tree ]] || continue
    if (( DRY_RUN )); then
      ui_info "[dry-run] $ROOT/config/$tree → $CONFIG/$tree"
    else
      mkdir -p "$CONFIG/$tree"
      cp -a "$ROOT/config/$tree/." "$CONFIG/$tree/"
    fi
  done

  if (( DRY_RUN )); then
    ui_info "[dry-run] noctalia config, wallpaper, enigma-monitors"
    return 0
  fi

  mkdir -p "$CONFIG/noctalia" "$WALLPAPER_DIR" "$BIN"
  cp -a "$ROOT/config/noctalia/noctalia-config.toml" "$CONFIG/noctalia/"
  cp -a "$ROOT/assets/wallpapers/." "$WALLPAPER_DIR/"
  install -m755 "$ROOT/bin/enigma-monitors" "$BIN/enigma-monitors"

  # Per-machine file: never overwrite an existing generated layout blindly.
  [[ -e $CONFIG/mango/monitors.conf ]] || : > "$CONFIG/mango/monitors.conf"

  # Wallpaper + primary-output placeholders in the Noctalia config.
  # The primary output is filled now when possible, otherwise by enigma-monitors.
  local primary=""
  if command -v wlr-randr >/dev/null 2>&1 && [[ -n ${WAYLAND_DISPLAY:-} ]]; then
    primary="$(wlr-randr 2>/dev/null | awk '/^[^ \t]/ { print $1; exit }')"
  fi
  local -a sedargs=(
    -e "s|@HOME@|$HOME|g"
    -e "s|@WALLPAPER_DIR@|$WALLPAPER_DIR|g"
    -e "s|@WALLPAPER@|$WALLPAPER|g"
  )
  [[ -n $primary ]] && sedargs+=(-e "s|__PRIMARY_OUTPUT__|$primary|g")
  sed -i "${sedargs[@]}" "$CONFIG/noctalia/noctalia-config.toml"

  # Keyboard layout.
  sed -i "s|^xkb_rules_layout=.*|xkb_rules_layout=$KEYBOARD|" "$CONFIG/mango/miur/input.conf"

  ui_ok "configs → $CONFIG"
  ui_ok "wallpaper → $WALLPAPER"
}

# ── step 6: monitors ─────────────────────────────────────────────────────
setup_monitors() {
  ui_step 6 7 "Monitor setup"
  if (( SKIP_MONITORS )); then
    ui_warn "Skipped. Run 'enigma-monitors' after logging in."
    return 0
  fi
  if [[ -z ${WAYLAND_DISPLAY:-} ]] || ! command -v wlr-randr >/dev/null 2>&1; then
    ui_warn "Not inside a Wayland session — nothing detected."
    ui_info "Log in, then run: enigma-monitors"
    return 0
  fi
  if (( DRY_RUN )); then
    ui_info "[dry-run] enigma-monitors"
    return 0
  fi
  local mon_args=()
  (( ASSUME_YES )) && mon_args+=(--auto)
  "$BIN/enigma-monitors" "${mon_args[@]}" || ui_warn "Monitor setup skipped; run 'enigma-monitors' later."
}

# ── step 7: summary ──────────────────────────────────────────────────────
summary() {
  ui_step 7 7 "Done"
  local text
  text=$(
    cat <<EOF
Installed enigma-dots

  Window manager : Mango (Super+Space launcher)
  Terminal       : Super+T
  Files          : Super+E  (luciole)
  Screenshots    : Print / Ctrl+Print / Super+Print
  Display layout : enigma-monitors

Log out, then choose "Mango" at the login screen.
Umbriel support is staged in config/umbriel/ for later.
EOF
  )
  if (( HAS_GUM )); then
    printf '%s\n' "$text" | gum style --border rounded --border-foreground 99 \
      --foreground 252 --padding "1 2" --margin "1 0"
  else
    printf '\n%s\n\n' "$text"
  fi
  if [[ -n ${LAST_BACKUP:-} ]]; then
    ui_info "Old configs: $LAST_BACKUP"
  fi
  ui_info "Re-run monitor setup any time: enigma-monitors"
}

main() {
  ui_banner
  preflight
  if (( SKIP_PACKAGES )); then
    ui_step 2 7 "Packages & repositories"
    ui_warn "Skipped (--skip-packages)"
  else
    install_all_packages
  fi
  choose_keyboard
  backup_existing
  install_files
  setup_monitors
  summary
}

main "$@"

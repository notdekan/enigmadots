# shellcheck shell=bash
# Package/repo helpers for Arch and CachyOS.

SUDO=""
if (( EUID != 0 )); then SUDO="sudo"; fi

pkg_available() { pacman -Si "$1" >/dev/null 2>&1; }
pkg_installed() { pacman -Qq "$1" >/dev/null 2>&1; }

run_root() {
  if (( DRY_RUN )); then
    ui_info "[dry-run] $SUDO $*"
    return 0
  fi
  # shellcheck disable=SC2086
  $SUDO "$@"
}

ensure_chaotic_aur() {
  if grep -q '^\[chaotic-aur\]' /etc/pacman.conf; then
    ui_ok "chaotic-aur repository already configured"
    return 0
  fi
  ui_info "chaotic-aur provides noctalia-git (the only package we need from it)."
  if ! ui_confirm "Add the chaotic-aur repository now?" y; then
    ui_err "chaotic-aur is required for noctalia-git."
    return 1
  fi
  ui_spin "Receiving chaotic-aur signing key" \
    bash -c "_m=$SUDO; \$_m pacman-key --recv-key 3056513887B78AEB --keyserver keyserver.ubuntu.com && \$_m pacman-key --lsign-key 3056513887B78AEB"
  ui_spin "Installing chaotic keyring + mirrorlist" \
    bash -c "_m=$SUDO; \$_m pacman -U --noconfirm 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst' 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst'"
  if (( DRY_RUN )); then
    ui_info "[dry-run] append [chaotic-aur] to /etc/pacman.conf"
  else
    printf '\n[chaotic-aur]\nInclude = /etc/pacman.d/chaotic-mirrorlist\n' | $SUDO tee -a /etc/pacman.conf >/dev/null
    $SUDO pacman -Sy --noconfirm >/dev/null
  fi
  ui_ok "chaotic-aur enabled"
}

install_pkgs() {
  local label=$1; shift
  local -a wanted=() missing=() p
  for p in "$@"; do
    if pkg_installed "$p"; then
      ui_ok "$p (already installed)"
    elif pkg_available "$p"; then
      wanted+=("$p")
    else
      missing+=("$p")
    fi
  done
  if ((${#wanted[@]})); then
    ui_spin "Installing $label: ${wanted[*]}" \
      bash -c "_m='$SUDO'; \$_m pacman -S --needed --noconfirm ${wanted[*]}"
    ui_ok "installed: ${wanted[*]}"
  fi
  if ((${#missing[@]})); then
    ui_warn "not found in enabled repos: ${missing[*]}"
    MISSING_PKGS+=("${missing[@]}")
  fi
}

# Install a single package quietly, used to bootstrap gum before the UI exists.
bootstrap_gum() {
  command -v gum >/dev/null 2>&1 && return 0
  if (( DRY_RUN )); then
    printf '  · [dry-run] would install gum for the installer UI\n'
    return 0
  fi
  if ! pacman -Si gum >/dev/null 2>&1; then return 0; fi
  printf '  · installing gum for the installer UI…\n'
  $SUDO pacman -S --needed --noconfirm gum >/dev/null 2>&1 || true
  command -v gum >/dev/null 2>&1 && HAS_GUM=1
}

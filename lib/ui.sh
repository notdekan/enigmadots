# shellcheck shell=bash
# Small UI layer: uses gum when available, falls back to plain ANSI output.

if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'
  C_PINK=$'\033[38;5;212m'; C_PURPLE=$'\033[38;5;99m'
  C_GREEN=$'\033[38;5;114m'; C_YELLOW=$'\033[38;5;179m'; C_RED=$'\033[38;5;203m'
else
  C_RESET=; C_DIM=; C_BOLD=; C_PINK=; C_PURPLE=; C_GREEN=; C_YELLOW=; C_RED=
fi

HAS_GUM=0
command -v gum >/dev/null 2>&1 && HAS_GUM=1

ui_banner() {
  local art
  art=$(
    cat <<'EOF'
 ███████╗███╗   ██╗██╗ ██████╗ ███╗   ███╗ █████╗
 ██╔════╝████╗  ██║██║██╔════╝ ████╗ ████║██╔══██╗
 █████╗  ██╔██╗ ██║██║██║  ███╗██╔████╔██║███████║
 ██╔══╝  ██║╚██╗██║██║██║   ██║██║╚██╔╝██║██╔══██║
 ███████╗██║ ╚████║██║╚██████╔╝██║ ╚═╝ ██║██║  ██║
 ╚══════╝╚═╝  ╚═══╝╚═╝ ╚═════╝ ╚═╝     ╚═╝╚═╝  ╚═╝
EOF
  )
  if (( HAS_GUM )); then
    printf '%s\n' "$art" | gum style --foreground 212 --margin "1 0 0 2"
    gum style --foreground 99 --margin "0 0 1 2" "MangoWM dotfiles"
  else
    printf '%s%s%s\n' "$C_PINK" "$art" "$C_RESET"
    printf '%s  MangoWM dotfiles%s\n\n' "$C_PURPLE" "$C_RESET"
  fi
}

ui_step() {
  local n=$1 total=$2 title=$3
  if (( HAS_GUM )); then
    gum style --foreground 212 --border-foreground 99 --border double \
      --padding "0 1" --margin "1 0 0 0" " $n/$total  $title "
  else
    printf '\n%s[%s/%s]%s %s%s%s\n' "$C_PURPLE" "$n" "$total" "$C_RESET" "$C_BOLD" "$title" "$C_RESET"
  fi
}

ui_info() { printf '  %s·%s %s\n' "$C_DIM" "$C_RESET" "$*"; }
ui_ok()   { printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
ui_warn() { printf '  %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
ui_err()  { printf '  %s✗%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }

ui_confirm() {
  local prompt=$1 default=${2:-n}
  if (( ASSUME_YES )); then return 0; fi
  if (( HAS_GUM )); then
    gum confirm --default="$([[ $default == y ]] && echo true || echo false)" "$prompt"
  else
    local ans
    read -r -p "  $prompt [$([[ $default == y ]] && echo 'Y/n' || echo 'y/N')] " ans
    ans=${ans:-$default}
    [[ $ans =~ ^[Yy]$ ]]
  fi
}

ui_input() {
  local prompt=$1 default=${2:-}
  if (( HAS_GUM )); then
    gum input --placeholder "$prompt" --value "$default"
  else
    local ans
    read -r -p "  $prompt [$default] " ans
    printf '%s\n' "${ans:-$default}"
  fi
}

ui_choose() {
  local prompt=$1; shift
  if (( HAS_GUM )); then
    gum choose --header "$prompt" "$@"
  else
    printf '  %s\n' "$prompt" >&2
    local i=1 opt
    for opt in "$@"; do printf '    %d) %s\n' "$i" "$opt" >&2; i=$((i+1)); done
    local ans
    read -r -p "  > " ans
    local -a arr=("$@")
    printf '%s\n' "${arr[$((ans-1))]}"
  fi
}

ui_spin() {
  local title=$1; shift
  if (( DRY_RUN )); then
    ui_info "[dry-run] $title: $*"
    return 0
  fi
  if (( HAS_GUM )); then
    gum spin --spinner dot --spinner.foreground 212 --title "  $title" -- "$@"
  else
    printf '  %s…%s %s\n' "$C_DIM" "$C_RESET" "$title"
    "$@"
  fi
}

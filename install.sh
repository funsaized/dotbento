#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
PI_AGENT_DIR="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
PONYTAIL_SOURCE="git:github.com/DietrichGebert/ponytail@e3ba2aa6f1e6f0bc4d69eb09c9f0d0a93af56156"
WEB_ACCESS_SOURCE="git:github.com/nicobailon/pi-web-access@ba36f6a3fad8abad3836e3c005ef7aecf2b886d2"
ATELIER_SOURCE="npm:pi-atelier@0.13.0"
STAMP="$(date +%Y%m%d-%H%M%S)-$$"
DRY=0
PACKAGES=0
YES=0
ONLY=all

usage() {
  cat <<'EOF'
Usage: ./install.sh [--dry-run] [--packages] [--yes] [--only=nvim,pi,ghostty,zed]

  --dry-run   Show changes without applying them
  --packages  Also install supported development tools
  --only=...  Configure only selected components: nvim, pi, ghostty, zed
  --yes       Approve changes without an interactive prompt
EOF
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    --packages) PACKAGES=1 ;;
    --yes) YES=1 ;;
    --only=*) ONLY=${arg#*=} ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'unknown flag: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

if [[ $ONLY != all ]]; then
  [[ -n $ONLY && $ONLY != ,* && $ONLY != *, && $ONLY != *,,* ]] || { echo "Empty component in --only" >&2; exit 2; }
  IFS=',' read -r -a components <<< "$ONLY"
  for component in "${components[@]}"; do
    case "$component" in
      nvim|pi|ghostty|zed) ;;
      *) printf 'unknown component: %s\n' "$component" >&2; exit 2 ;;
    esac
  done
fi
selected() { [[ $ONLY == all || ,$ONLY, == *,$1,* ]]; }

case "$(uname -s)" in
  Darwin) PLATFORM=macos ;;
  Linux)
    command -v omarchy >/dev/null || {
      echo "Dotbento supports Omarchy Linux, not generic Linux." >&2
      exit 1
    }
    PLATFORM=omarchy
    ;;
  *) echo "Dotbento supports macOS and Omarchy Linux only." >&2; exit 1 ;;
esac

command -v git >/dev/null || { echo "Git is required to install shared Git settings." >&2; exit 1; }
command -v python3 >/dev/null || { echo "Python 3 is required to merge Zed and Pi settings." >&2; exit 1; }

if (( PACKAGES )) && [[ $PLATFORM == macos ]] && ! command -v brew >/dev/null; then
  echo "Homebrew is required: https://brew.sh" >&2
  exit 1
fi

if [[ $ONLY == all ]]; then
  printf 'Dotbento plan for %s (%s): Zed, Neovim, Pi, Git' "$PLATFORM" "$CONFIG_HOME"
  [[ $PLATFORM == macos ]] && printf ', Zsh, Starship, Ghostty'
else
  printf 'Dotbento plan for %s (%s): %s' "$PLATFORM" "$CONFIG_HOME" "$ONLY"
fi
(( PACKAGES )) && printf '; install requested packages'
printf '\nExisting files will be backed up before replacement.\n'

if (( ! DRY && ! YES )); then
  printf 'Apply Dotbento config for %s%s? [y/N] ' "$PLATFORM" "$([[ $PACKAGES == 1 ]] && printf ' and install packages')"
  read -r answer
  [[ $answer == [Yy] || $answer == [Yy][Ee][Ss] ]] || { echo "Cancelled."; exit 0; }
fi

ok() { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }

backup() {
  local dst=$1
  if [[ -L $dst ]]; then
    rm "$dst"
  elif [[ -e $dst ]]; then
    mv "$dst" "$dst.bak-$STAMP"
    warn "backed up $dst"
  fi
}

link() {
  local src="$REPO/$1" dst="$2"
  [[ -e $src ]] || { warn "missing in repo, skipped: $1"; return; }
  if [[ -L $dst && "$(readlink "$dst")" == "$src" ]]; then
    ok "already linked: $dst"
  elif (( DRY )); then
    [[ -e $dst || -L $dst ]] && printf '  would back up %s\n' "$dst"
    printf '  would link %s -> %s\n' "$dst" "$src"
  else
    mkdir -p "$(dirname "$dst")"
    backup "$dst"
    ln -s "$src" "$dst"
    ok "linked $dst"
  fi
}

copy_tree() {
  local src="$REPO/$1" dst="$2"
  if [[ -d $dst && ! -L $dst ]] && diff -qr "$src" "$dst" >/dev/null; then
    ok "already current: $dst"
  elif (( DRY )); then
    [[ -e $dst || -L $dst ]] && printf '  would back up %s\n' "$dst"
    printf '  would copy %s -> %s\n' "$src" "$dst"
  else
    mkdir -p "$(dirname "$dst")"
    backup "$dst"
    cp -a "$src" "$dst"
    ok "copied $dst"
  fi
}

install_git() {
  local xdg="$CONFIG_HOME/git/config" include="$REPO/git/.gitconfig" old="$HOME/.gitconfig" dst

  detach_git_config() {
    local file=$1 strip_shared=$2
    local tmp="$file.dotbento-migrate"
    if (( DRY )); then
      printf '  would convert %s symlink to a real file\n' "$file"
      return
    fi

    if [[ -e $file ]]; then
      cp -L "$file" "$tmp"
    else
      : > "$tmp"
    fi
    if (( strip_shared )); then
      local section
      for section in merge diff push pull fetch rebase init column branch rerere alias; do
        git config --file "$tmp" --remove-section "$section" 2>/dev/null || true
      done
    fi
    rm "$file"
    mv "$tmp" "$file"
    ok "converted $file symlink to a real file"
  }

  if [[ -L $old && "$(readlink "$old")" == "$include" ]]; then
    detach_git_config "$old" 1
  fi

  [[ -e $old || -L $old ]] && dst=$old || dst=$xdg

  if [[ -L $dst ]]; then
    [[ "$(readlink "$dst")" == "$include" ]] && detach_git_config "$dst" 1 || detach_git_config "$dst" 0
  fi

  if [[ -f $dst ]] && git config --file "$dst" --get-all include.path 2>/dev/null | grep -Fxq "$include"; then
    ok "already included: $include"
  elif (( DRY )); then
    printf '  would add %s to %s\n' "$include" "$dst"
  else
    mkdir -p "$(dirname "$dst")"
    [[ -e $dst ]] && cp -L "$dst" "$dst.bak-$STAMP"
    git config --file "$dst" --add include.path "$include"
    ok "included shared Git settings from $dst"
  fi
}

if selected zed; then
  zed_args=("$REPO/zed" "$CONFIG_HOME/zed" "$STAMP")
  (( DRY )) && zed_args+=(--dry-run)
  python3 "$REPO/scripts/configure-zed.py" "${zed_args[@]}"
fi

if [[ $ONLY == all ]]; then
  install_git
fi
if selected pi; then
  link pi/AGENTS.md "$PI_AGENT_DIR/AGENTS.md"
  link pi/prompts/review.md "$PI_AGENT_DIR/prompts/review.md"
  link pi/prompts/plan.md "$PI_AGENT_DIR/prompts/plan.md"
  link pi/prompts/implement-plan.md "$PI_AGENT_DIR/prompts/implement-plan.md"
  link pi/prompts/plan-review-adversarial.md "$PI_AGENT_DIR/prompts/plan-review-adversarial.md"
  link pi/skills/plan-review-adversarial "$PI_AGENT_DIR/skills/plan-review-adversarial"
  for config in models.json settings.json; do
    pi_settings_args=("$REPO/pi/$config" "$PI_AGENT_DIR/$config" "$STAMP")
    (( DRY )) && pi_settings_args+=(--dry-run)
    python3 "$REPO/scripts/configure-pi.py" "${pi_settings_args[@]}"
  done

  bundled_web_search=
  if [[ $PLATFORM == omarchy ]]; then
    omarchy_pi_package="${OMARCHY_PATH:-/usr/share/omarchy}/default/agents/pi"
    omarchy_pi_link="$PI_AGENT_DIR/extensions/omarchy"
    if [[ -f $omarchy_pi_link/package.json && -f $omarchy_pi_link/extensions/web-search.ts ]]; then
      bundled_web_search="$omarchy_pi_link/extensions/web-search.ts"
    elif [[ ! -e $omarchy_pi_link && ! -L $omarchy_pi_link &&
            -f $omarchy_pi_package/package.json && -f $omarchy_pi_package/extensions/web-search.ts ]]; then
      bundled_web_search="$omarchy_pi_link/extensions/web-search.ts"
      if (( DRY )); then
        printf '  would link %s -> %s\n' "$omarchy_pi_link" "$omarchy_pi_package"
      else
        mkdir -p "${omarchy_pi_link%/*}"
        ln -s "$omarchy_pi_package" "$omarchy_pi_link"
        ok "linked $omarchy_pi_link"
      fi
    else
      warn "Omarchy's bundled Pi web search is unavailable for $PI_AGENT_DIR; keeping pi-web-access search settings."
    fi
    [[ -z $bundled_web_search ]] || ok "using Omarchy's bundled Pi search; pi-web-access provides content tools"
  fi

  # Match pi-web-access's config discovery, which differs from Pi's own paths.
  if [[ -n ${PI_CODING_AGENT_DIR:-} ]]; then
    web_search_dir="$PI_CODING_AGENT_DIR"
  elif [[ -n ${XDG_CONFIG_HOME:-} ]]; then
    web_search_dir="$XDG_CONFIG_HOME/pi"
    if [[ ! -f $web_search_dir/web-search.json && -f $HOME/.pi/web-search.json ]]; then
      web_search_dir="$HOME/.pi"
    fi
  elif [[ ! -f $PI_AGENT_DIR/web-search.json && -f $HOME/.pi/web-search.json ]]; then
    web_search_dir="$HOME/.pi"
  else
    web_search_dir="$PI_AGENT_DIR"
  fi
  web_search_args=("$REPO/pi/web-search.json" "$web_search_dir/web-search.json" "$STAMP")
  (( DRY )) && web_search_args+=(--dry-run)
  [[ -z $bundled_web_search ]] || web_search_args+=(--disable-web-access-search)
  python3 "$REPO/scripts/configure-pi.py" "${web_search_args[@]}"

  pinata_args=("$REPO/pi/pinata.json" "$PI_AGENT_DIR/pinata.json" "$STAMP")
  (( DRY )) && pinata_args+=(--dry-run)
  if [[ -n $bundled_web_search ]]; then
    pinata_args+=(--pinata-web-providers "$bundled_web_search" "$PI_AGENT_DIR/git/github.com/nicobailon/pi-web-access/index.ts")
  fi
  python3 "$REPO/scripts/configure-pi.py" "${pinata_args[@]}"
fi
if [[ $PLATFORM == macos ]]; then
  if [[ $ONLY == all ]]; then
    link zsh/.zshrc "$HOME/.zshrc"
    link starship/starship.toml "$CONFIG_HOME/starship.toml"
  fi
  if selected ghostty; then
    link ghostty/config "$CONFIG_HOME/ghostty/config"

    ghostty_app="$HOME/Library/Application Support/com.mitchellh.ghostty/config"
    if [[ -e $ghostty_app && ! -L $ghostty_app ]]; then
      if (( DRY )); then
        printf '  would neutralize %s\n' "$ghostty_app"
      else
        mv "$ghostty_app" "$ghostty_app.bak-$STAMP"
        printf '# Real config: %s/ghostty/config\n' "$CONFIG_HOME" > "$ghostty_app"
        warn "neutralized Ghostty's secondary config"
      fi
    fi

  fi
  if selected nvim; then link nvim "$CONFIG_HOME/nvim"; fi
else
  if selected nvim; then copy_tree nvim "$CONFIG_HOME/nvim"; fi
fi

if (( PACKAGES )); then
  if selected pi; then
    if (( DRY )); then
      printf '  would run (if Pi is installed): pi install %s\n' "$PONYTAIL_SOURCE" "$WEB_ACCESS_SOURCE" "$ATELIER_SOURCE"
    elif command -v pi >/dev/null; then
      pi install "$PONYTAIL_SOURCE"
      pi install "$WEB_ACCESS_SOURCE"
      pi install "$ATELIER_SOURCE"
    else
      warn "Pi is not installed; install it separately, then run: pi install $PONYTAIL_SOURCE"
      warn "For web access, run: pi install $WEB_ACCESS_SOURCE"
      warn "For Pi Atelier, run: pi install $ATELIER_SOURCE"
    fi
  fi
  if [[ $PLATFORM == macos ]]; then
    formulas=(starship eza bat fd ripgrep fzf zoxide lazygit direnv jq neovim lua-language-server stylua shfmt zsh-autosuggestions zsh-syntax-highlighting)
    casks=(ghostty zed font-meslo-lg-nerd-font)
    if [[ $ONLY != all ]]; then
      formulas=()
      casks=()
      if selected nvim; then formulas+=(neovim lua-language-server stylua shfmt ripgrep fd); fi
      if selected pi; then formulas+=(node); fi
      if selected ghostty; then casks+=(ghostty font-meslo-lg-nerd-font); fi
      if selected zed; then casks+=(zed); fi
    fi
    if (( DRY )); then
      printf '  would run: brew install %s\n' "${formulas[*]}"
      printf '  would run: brew install --cask %s\n' "${casks[*]}"
    else
      if (( ${#formulas[@]} )); then brew install "${formulas[@]}"; fi
      if (( ${#casks[@]} )); then brew install --cask "${casks[@]}"; fi
    fi
  else
    packages=(neovim lua-language-server stylua shfmt zed)
    if [[ $ONLY != all ]]; then
      packages=()
      if selected nvim; then packages+=(neovim lua-language-server stylua shfmt); fi
      if selected pi; then packages+=(nodejs npm); fi
      if selected zed; then packages+=(zed); fi
    fi
    if (( DRY )); then
      printf '  would run: omarchy pkg add %s\n' "${packages[*]}"
    else
      if (( ${#packages[@]} )); then omarchy pkg add "${packages[@]}"; fi
    fi
  fi
fi

echo "Done. Restart configured applications; start a new Pi session for model defaults."

#!/usr/bin/env bash
# Installs (or updates) devman, then helps you set up Podman and VS Code.
#
#   curl -fsSL https://raw.githubusercontent.com/imMadsen/devman/master/install.sh | bash
#
# It only writes to your home folder, and never uses sudo:
#   ~/.local/share/devman    the script and its Containerfile
#   ~/.local/bin/devman      a link to the script
set -euo pipefail

BASE_URL="https://raw.githubusercontent.com/imMadsen/devman/master"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/devman"
BIN_DIR="$HOME/.local/bin"
EXTENSION="ms-vscode-remote.remote-containers"
VSCODE_SETTINGS="${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json"

tmp=""
todo=0

if [[ -t 1 ]]; then
  bold=$'\e[1m' green=$'\e[32m' yellow=$'\e[33m' reset=$'\e[0m'
else
  bold="" green="" yellow="" reset=""
fi

die()   { echo "$*" >&2; exit 1; }
title() { printf '\n%s%s%s\n' "$bold" "$*" "$reset"; }
ok()    { printf '  %s✓%s %s\n' "$green" "$reset" "$*"; }
warn()  { printf '  %s!%s %s\n' "$yellow" "$reset" "$*"; todo=$((todo + 1)); }

# With `curl | bash`, stdin is the script itself, so questions go to the terminal.
interactive() { [[ -t 1 ]] && { : </dev/tty; } 2>/dev/null; }

ask() {
  local answer=""
  interactive || return 1
  read -rp "    $1 [Y/n] " answer </dev/tty || return 1
  [[ -z "$answer" || "$answer" =~ ^[Yy] ]]
}

install_devman() {
  local f link="$BIN_DIR/devman"

  title "Installing devman"
  if [[ -e "$link" && ! -L "$link" ]]; then
    die "$link already exists and is not a link. Move it away and run this again."
  fi

  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  for f in devman Containerfile; do
    curl -fsSL "$BASE_URL/$f" -o "$tmp/$f" || die "Could not download $BASE_URL/$f"
  done
  bash -n "$tmp/devman" || die "The downloaded script is broken. Nothing was installed."

  mkdir -p "$APP_DIR" "$BIN_DIR"
  install -m 644 "$tmp/Containerfile" "$APP_DIR/Containerfile"
  install -m 755 "$tmp/devman" "$APP_DIR/devman"

  if [[ -L "$link" && "$(readlink "$link")" != "$APP_DIR/devman" ]]; then
    echo "  Replacing the old link to $(readlink "$link")"
  fi
  ln -sfn "$APP_DIR/devman" "$link"
  ok "Installed to $APP_DIR"
}

check_path() {
  case ":$PATH:" in
    *":$BIN_DIR:"*) ok "$BIN_DIR is on your PATH" ;;
    *)
      warn "$BIN_DIR is not on your PATH"
      case "${SHELL##*/}" in
        fish) echo "    Run: fish_add_path $BIN_DIR" ;;
        zsh)  echo "    Add this line to ~/.zshrc, then open a new terminal:"
              echo "      export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
        *)    echo "    Add this line to ~/.bashrc, then open a new terminal:"
              echo "      export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
      esac
      ;;
  esac
}

podman_install_hint() {
  local ids=""
  [[ -r /etc/os-release ]] && ids="$(. /etc/os-release && echo "${ID:-} ${ID_LIKE:-}")"
  case " $ids " in
    *" debian "*|*" ubuntu "*) echo "sudo apt-get install podman uidmap" ;;
    *" fedora "*|*" rhel "*)   echo "sudo dnf install podman" ;;
    *" arch "*)                echo "sudo pacman -S podman" ;;
    *suse*)                    echo "sudo zypper install podman" ;;
    *)                         echo "see https://podman.io/docs/installation" ;;
  esac
}

check_podman() {
  local ranges
  title "Podman"
  if ! command -v podman >/dev/null; then
    warn "Podman is not installed"
    echo "    To install it: $(podman_install_hint)"
    return
  fi
  ok "Podman is installed"

  # Rootless containers need a range of extra user IDs, not just your own.
  ranges="$(podman unshare cat /proc/self/uid_map 2>/dev/null </dev/null | wc -l)" || ranges=0
  if (( ranges >= 2 )); then
    ok "Rootless containers are set up"
  else
    warn "Rootless containers don't seem to be set up for your user"
    echo "    Usually this fixes it:"
    echo "      sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $(id -un)"
    echo "      podman system migrate"
    echo "    If other users on this machine use Podman, pick a range that isn't in /etc/subuid."
  fi
}

has_extension() {
  code --list-extensions 2>/dev/null </dev/null | grep -ix "$EXTENSION" >/dev/null
}

has_podman_setting() {
  [[ -f "$VSCODE_SETTINGS" ]] &&
    grep -Eq '^[^/]*"dev\.containers\.dockerPath"[[:space:]]*:[[:space:]]*"([^"]*/)?podman"' "$VSCODE_SETTINGS"
}

check_vscode() {
  local answer
  title "VS Code"
  if ! command -v code >/dev/null; then
    warn "The 'code' command was not found"
    echo "    Install VS Code from https://code.visualstudio.com, then run this installer"
    echo "    again for help with the extension and the Podman setting."
    return
  fi
  ok "VS Code is installed"

  if has_extension; then
    ok "The Dev Containers extension is installed"
  elif ask "The Dev Containers extension is missing. Install it now?" &&
       code --install-extension "$EXTENSION" </dev/null && has_extension; then
    ok "The Dev Containers extension is installed"
  else
    warn "The Dev Containers extension is not installed"
    echo "    To install it: code --install-extension $EXTENSION"
  fi

  if has_podman_setting; then
    ok "Dev Containers uses Podman"
    return
  fi

  cat <<GUIDE

  ${bold}Tell VS Code to use Podman${reset}
  Dev Containers uses Docker unless you change this setting:

    1. Open VS Code and press Ctrl+,
    2. Search for: dev containers docker path
    3. Change "Docker Path" from docker to podman

  Or press Ctrl+Shift+P, choose "Preferences: Open User Settings (JSON)",
  and add this line inside the { }:

    "dev.containers.dockerPath": "podman",

GUIDE
  while interactive; do
    read -rp "  Press Enter when you have done it, or type s to skip: " answer </dev/tty || break
    [[ "$answer" =~ ^[Ss] ]] && break
    if has_podman_setting; then
      ok "Dev Containers uses Podman"
      return
    fi
    echo "  Couldn't find the setting in $VSCODE_SETTINGS."
    echo "  Check that it is saved. If you keep your settings somewhere else, type s."
  done
  warn "Remember to set \"dev.containers.dockerPath\" to \"podman\" in VS Code"
}

main() {
  [[ "$(uname -s)" == Linux ]] || die "devman only works on Linux."
  (( EUID != 0 )) || die "Run this as your normal user, without sudo."
  command -v curl >/dev/null || die "curl is needed to install devman."

  install_devman
  check_path
  check_podman
  check_vscode

  if (( todo == 0 )); then
    title "All set! Create your first project:"
  else
    title "devman is installed. Fix the items marked with ! above, then create your first project:"
  fi
  echo "  devman new my-app"
  echo
  echo "The first project takes a little longer, because the base image is built then."
}

# Keep this on the last line, so a partial download does nothing.
main "$@"

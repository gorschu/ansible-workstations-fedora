#!/bin/bash
# One-off: remove what moved to Nix. That is the Fedora versions of desktop apps,
# with their repositories and signing keys, and Homebrew. Run once per machine as
# your own user, then delete this script when every machine is done. Profiles are
# not touched.
set -Eeuo pipefail

if ((EUID == 0)); then
  echo "Run this as your own user, it calls sudo itself." >&2
  exit 1
fi

# cleanup <Nix program> <package> <signing key name> [file...]
cleanup() {
  local program=$1 package=$2 key_name=$3 fingerprint
  shift 3

  if [[ ! -x $HOME/.nix-profile/bin/$program ]]; then
    echo "==> Skipping $package: $program is not installed with Nix"
    return
  fi

  echo "==> Cleaning up $package"
  if rpm -q "$package" &>/dev/null; then
    sudo dnf remove "$package"
  fi
  sudo rm -rf "$@"
  while read -r fingerprint; do
    sudo rpmkeys --delete "$fingerprint"
  done < <(rpm -qa gpg-pubkey --qf '%{VERSION} %{SUMMARY}\n' | awk -v name="$key_name" 'index($0, name) { print $1 }')
}

cleanup vivaldi vivaldi-stable "Vivaldi Package Composer" \
  /etc/yum.repos.d/vivaldi.repo /etc/default/vivaldi /var/opt/vivaldi /opt/vivaldi \
  /etc/1password/custom_allowed_browsers

cleanup claude-desktop claude-desktop-extra "Claude Desktop Linux" \
  /etc/yum.repos.d/claude-desktop.repo

cleanup google-chrome-stable google-chrome-stable "Google Inc. (Linux Packages" \
  /etc/yum.repos.d/google-chrome.repo /etc/yum.repos.d/google-chrome.repo.rpmsave /etc/default/google-chrome

cleanup chatgpt chatgpt "Codex Linux Repository" \
  /etc/yum.repos.d/chatgpt.repo /etc/yum.repos.d/chatgpt.repo.rpmsave /etc/default/chatgpt

cleanup code code "Microsoft (Release signing)" \
  /etc/yum.repos.d/vscode.repo /etc/yum.repos.d/vscode.repo.rpmsave /etc/default/code

# The GitHub Copilot app is retired without a Nix replacement. It was installed
# from a downloaded RPM, so there is no repository or signing key to remove.
if rpm -q github &>/dev/null; then
  echo "==> Cleaning up github (GitHub Copilot app)"
  sudo dnf remove github
fi

# Homebrew has its own subvolume on the data disk, mounted at /home/linuxbrew.
remove_homebrew() {
  local subvolume=/mnt/btrfs_data/homebrew unit=/etc/systemd/system/home-linuxbrew.mount program

  for program in nvim mise uv; do
    if [[ ! -x $HOME/.nix-profile/bin/$program ]]; then
      echo "==> Skipping Homebrew: $program is not installed with Nix"
      return
    fi
  done

  echo "==> Removing Homebrew"
  if [[ -e $unit ]]; then
    sudo systemctl disable --now home-linuxbrew.mount
    sudo rm "$unit"
    sudo systemctl daemon-reload
  fi
  if [[ -d /home/linuxbrew ]]; then
    sudo rmdir /home/linuxbrew
  fi
  if sudo test -d "$subvolume"; then
    sudo btrfs subvolume delete "$subvolume"
  fi
  rm -rf "$HOME/.cache/homebrew" "$HOME/.config/homebrew" "$HOME/tmp/.homebrew"
}

remove_homebrew

#!/bin/bash
# Install the standalone Apple silicon FFmpeg helper in this checkout only.
# No Python environment, system directories or system settings are modified.
set -euo pipefail
cd "$(dirname "$0")/.."
target="Assets/ffmpeg"
wheel="imageio_ffmpeg-0.6.0-py3-none-macosx_11_0_arm64.whl"
remote="https://files.pythonhosted.org/packages/40/5c/f3d8a657d362cc93b81aab8feda487317da5b5d31c0e1fdfd5e986e55d17/$wheel"
# Published at https://pypi.org/project/imageio-ffmpeg/0.6.0/#files
wheel_sha="b1ae3173414b5fc5f538a726c4e48ea97edc0d2cdc11f103afee655c463fa742"
binary_sha="6d175a4743ca50256e89a8cdd731100f9cee33bd79aeea46894d209410dc6617"
verify_digest() {
  local actual
  actual="$(/usr/bin/shasum -a 256 "$1" | awk '{print $1}')"
  if [[ "$actual" != "$2" ]]; then
    echo "Checksum mismatch for $1. No helper installed." >&2
    exit 1
  fi
}
if [[ -e "$target" ]]; then
  verify_digest "$target" "$binary_sha"
  chmod u+x "$target"
  echo 'The pinned helper is already installed.'
  exit 0
fi
if [[ $# -gt 1 ]]; then echo 'Usage: bash Tools/setup-ffmpeg.sh [path to matching binary or .whl]' >&2; exit 2; fi
work="$(mktemp -d "${TMPDIR:-/tmp}/FolioHelper.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
if [[ $# -eq 0 ]]; then
  echo 'Fetching the pinned Apple silicon wheel from PyPI (21 MB)…'
  /usr/bin/curl -fL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 20 -o "$work/$wheel" "$remote"
  source_path="$work/$wheel"
else
  source_path="$1"
fi
if [[ "$source_path" == *.whl ]]; then
  verify_digest "$source_path" "$wheel_sha"
  /usr/bin/unzip -p "$source_path" 'imageio_ffmpeg/binaries/ffmpeg-macos-*' > "$work/ffmpeg"
else
  cp -X "$source_path" "$work/ffmpeg"
fi
verify_digest "$work/ffmpeg" "$binary_sha"
chmod 755 "$work/ffmpeg"
mv -n "$work/ffmpeg" "$target"
verify_digest "$target" "$binary_sha"
echo 'Verified FFmpeg is ready in Assets/ffmpeg.'

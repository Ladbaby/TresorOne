#!/usr/bin/env bash
# Generate categorized release notes from conventional commit messages.
# Usage: ./gen_release_note.sh -v v1.0.0...v1.1.0
#        ./gen_release_note.sh -v "...v1.0.0"   (first release, no previous tag)
#
# Writes release.md. Sections: What's Changed, Bug Fixes, Maintenance.

set -euo pipefail

version_range=""

while getopts "v:" opt; do
  case $opt in
    v) version_range=$OPTARG ;;
    \?) echo "Usage: $0 -v <prev_tag>...<curr_tag>" >&2; exit 1 ;;
  esac
done

if [ -z "$version_range" ]; then
  echo "Error: --version (-v) is required." >&2
  echo "Example: $0 -v v1.0.0...v1.1.0" >&2
  exit 1
fi

# Parse prev and curr from the range string (split on literal "...")
if [[ "$version_range" == *"..."* ]]; then
  prev="${version_range%...*}"
  curr="${version_range#*...}"
elif [[ "$version_range" == "..."* ]]; then
  prev=""
  curr="${version_range:3}"
else
  prev=""
  curr="$version_range"
fi

REPO="https://github.com/${GITHUB_REPOSITORY:-tresor/tresor-one}"

# For first release (no prev), use the tag directly instead of A...B range.
if [ -z "$prev" ]; then
  LOG_RANGE="$curr"
else
  LOG_RANGE="${prev}...${curr}"
fi

{
  
  # ── Install ───────────────────────────────────────────────────────
  DOWNLOAD="${REPO}/releases/download/${curr}"

  echo "## :package: Install"
  echo ""
  echo "| Platform | Asset |"
  echo "|----------|-------|"
  echo "| **Windows** | [[Setup (x64)](${DOWNLOAD}/TresorOne-windows-x64-setup.exe)] [[Portable (x64)](${DOWNLOAD}/TresorOne-windows-x64-portable.zip)] |"
  echo "| **macOS** | [[Universal](${DOWNLOAD}/TresorOne-macos-universal.tar.gz)] |"
  echo "| **Linux** | [[tar.gz (x64)](${DOWNLOAD}/TresorOne-linux-x64.tar.gz)] |"
  echo "| **Android** | [[arm64](${DOWNLOAD}/TresorOne-android-arm64-release.apk)] |"
  echo "| **iOS** | [[arm64 unsigned](${DOWNLOAD}/TresorOne-ios-arm64-unsigned.ipa)] |"
  echo ""
  
  echo "# What's New"
  echo ""

  # ── Features ──────────────────────────────────────────────────────
  echo "## :rocket: What's Changed"
  echo ""
  git log --pretty="* [%h](${REPO}/commit/%H) %s by @%an" --grep="^feat" -i "$LOG_RANGE" | sort -f | uniq
  echo ""

  # ── Bug fixes ─────────────────────────────────────────────────────
  echo "## :bug: Bug Fixes"
  echo ""
  git log --pretty="* [%h](${REPO}/commit/%H) %s by @%an" --grep="^fix" -i "$LOG_RANGE" | sort -f | uniq
  echo ""

  # ── Maintenance ───────────────────────────────────────────────────
  echo "## :wrench: Maintenance"
  echo ""
  git log --pretty="* [%h](${REPO}/commit/%H) %s by @%an" --grep="^ci\|^chore\|^docs\|^refactor\|^test" -i "$LOG_RANGE" | sort -f | uniq
  echo ""

  # ── Footer ─────────────────────────────────────────────────────────
  if [ -n "$prev" ]; then
    echo "**Full Changelog**: ${REPO}/compare/${prev}...${curr}"
  else
    echo "**Full Changelog**: ${REPO}/releases/tag/${curr}"
  fi
} > release.md

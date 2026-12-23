#!/bin/bash
# Tests the Bash completion with the Bash that macOS ships, 3.2.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/waxen-completions-XXXXXX")
trap 'rm -rf "$WORKDIR"' EXIT

source "$ROOT/share/completions/waxen.bash"
cd "$WORKDIR"
mkdir "My App.app" "Star *.app"
touch "My App.dmg" "My Notes.txt" "Other.pkg"

# expect "words typed so far" [completion...]; the last word is being completed.
expect() {
  local want="" got=""
  COMP_WORDS=()
  while [ "$1" != "=>" ]; do COMP_WORDS+=("$1"); shift; done
  shift
  COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
  _waxen_complete
  want=$(printf '[%s]\n' "$@" | sort)
  got=$(printf '[%s]\n' ${COMPREPLY[@]+"${COMPREPLY[@]}"} | sort)
  if [ "$want" != "$got" ]; then
    echo "completing '${COMP_WORDS[*]}': expected $want, got $got" >&2
    exit 1
  fi
}

expect waxen "My" "=>" "My App.app" "My App.dmg"
expect waxen 'My\ App.a' "=>" "My App.app"
expect waxen '"My App.d' "=>" "My App.dmg"
expect waxen "Star" "=>" "Star *.app"
expect waxen evidence "O" "=>" "Other.pkg"
expect waxen "d" "=>" "diagnose"
expect waxen "--d" "=>" "--details"
expect waxen "Other.pkg" "--s" "=>" "--share"
expect waxen finder "" "=>" install uninstall
expect waxen finder install "" "=>" ""

echo "completion assertions passed"

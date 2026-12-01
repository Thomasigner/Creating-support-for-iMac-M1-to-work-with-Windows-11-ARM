#!/usr/bin/env bash
# Privacy gate for this public repository: run before every commit.
#   scripts/privacy-scan.sh            scan staged files
#   scripts/privacy-scan.sh FILE...    scan the given files
# Fails (exit 1) if any file matches a generic leak pattern (home paths, signed download
# tokens) or a machine-specific pattern from the git-ignored file .privacy-patterns
# (one extended regex per line: serial, UUIDs, account names). Machine-specific patterns
# are deliberately NOT stored in this script, because the script itself is published.
# Written for bash so zsh glob/word-splitting quirks cannot silently skip the scan.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
patterns='/Users/[A-Za-z]|P4=[A-Za-z0-9%]{20}'
if [ -f "$root/.privacy-patterns" ]; then
    while IFS= read -r line; do
        [ -n "$line" ] && [ "${line#\#}" = "$line" ] && patterns="$patterns|$line"
    done < "$root/.privacy-patterns"
else
    echo "privacy-scan: WARNING: $root/.privacy-patterns missing; generic patterns only" >&2
fi

if [ "$#" -gt 0 ]; then
    files=("$@")
else
    files=()
    while IFS= read -r f; do files+=("$f"); done < <(git diff --cached --name-only --diff-filter=ACMR)
fi
[ "${#files[@]}" -gt 0 ] || { echo "privacy-scan: nothing to scan"; exit 0; }

hits=0
for f in "${files[@]}"; do
    [ -f "$f" ] || continue
    case "$f" in
        *.gz) content=$(gzip -dc -- "$f") ;;
        *) content=$(cat -- "$f") ;;
    esac
    if count=$(printf '%s' "$content" | grep -ciE -- "$patterns"); then
        echo "privacy-scan: $count hit(s) in $f" >&2
        hits=$((hits + 1))
    fi
done
if [ "$hits" -gt 0 ]; then
    echo "privacy-scan: FAILED ($hits file(s))" >&2
    exit 1
fi
echo "privacy-scan: ${#files[@]} file(s) clean"

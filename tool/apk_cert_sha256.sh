#!/usr/bin/env bash
# Read apksigner --print-certs output on stdin and print the SHA-256 digest.
# Accepts both "Signer #1 certificate SHA-256 digest: <hex>" and
# "V3.0 Signer: certificate SHA-256 digest: <hex>", including a digest that
# continues on the next line. Prints lowercase hex with colons and spaces removed.
set -euo pipefail

digest=""
while IFS= read -r line || [ -n "$line" ]; do
  lower="$(printf '%s' "$line" | tr '[:upper:]' '[:lower:]')"
  case "$lower" in
    *sha-256\ digest:*)
      digest="${lower##*sha-256 digest:}"
      digest="$(printf '%s' "$digest" | tr -d '[:space:]:')"
      if [ -z "$digest" ]; then
        if IFS= read -r next || [ -n "${next:-}" ]; then
          digest="$(printf '%s' "$next" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]:')"
        fi
      fi
      break
      ;;
  esac
done

if ! printf '%s' "$digest" | grep -Eq '^[0-9a-f]{64}$'; then
  echo "Could not parse the APK signing certificate SHA-256 digest." >&2
  exit 1
fi

printf '%s\n' "$digest"

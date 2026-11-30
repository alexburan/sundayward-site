#!/usr/bin/env bash
# Is the website that visitors get exactly what is in this repo? (The website half of the drift check.)
#
#   bash ops/check-live.sh                         checks https://sundayward.com
#   bash ops/check-live.sh --spare <name>.pages.dev  checks the spare Cloudflare address (expects "noindex")
#   bash ops/check-live.sh --local http://127.0.0.1:8099   compares files only (for testing this script)
#
# For every published file it downloads the live copy and compares it byte for byte (SHA-256) with dist/.
# A difference means either an old deploy or that something on the way altered the page (an injected script).
# It also checks: pages answer 200, no cookie is set, an unknown address shows our own 404 page,
# http goes to https, www goes to the main name. Exit 0 only if every line says PASS.
set -uo pipefail
cd "$(dirname "$0")/.."

KIND=live; BASE="https://sundayward.com"; HOST="sundayward.com"
case "${1:-}" in
  "") ;;
  --spare) KIND=spare; HOST="${2:?give the pages.dev host}"; BASE="https://$HOST" ;;
  --local) KIND=local; BASE="${2:?give the base address}"; HOST="" ;;
  *) echo "usage: bash ops/check-live.sh [--spare host | --local base-url]"; exit 2 ;;
esac

UA="Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
FAILS=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; FAILS=$((FAILS+1)); }
sha()  { shasum -a 256 "$1" | cut -d' ' -f1; }
# fetch URL → body in $TMP/body, headers in $TMP/head; prints the status code
# A brand-new deploy can answer 5xx for a few seconds while Cloudflare spreads it: retry those, up to 4 tries.
fetch() {
  local code try
  for try in 1 2 3 4; do
    code="$(curl -sS -m 30 -A "$UA" --compressed -D "$TMP/head" -o "$TMP/body" -w '%{http_code}' "$1" 2>"$TMP/err")" || code="000"
    case "$code" in 000|5??) [ "$try" -lt 4 ] && sleep 6 ;; *) break ;; esac
  done
  printf '%s' "$code"
}
header() { grep -i "^$1:" "$TMP/head" | tail -1 | cut -d: -f2- | tr -d '\r' | sed 's/^ *//'; }

bash ops/deploy.sh --build-only >/dev/null || { echo "Could not build dist/"; exit 1; }
echo "Checking $BASE against this repo ($(git rev-parse --short HEAD)$( [ -n "$(git status --porcelain)" ] && echo ', with uncommitted edits'))"

# 1. Every published file, byte for byte. index.html is requested by its folder address, as visitors do.
while IFS= read -r f; do
  rel="${f#dist/}"
  case "$rel" in
    _headers|404.html) continue ;;
    index.html) path="/" ;;
    */index.html) path="/${rel%index.html}" ;;
    *) path="/$rel" ;;
  esac
  code="$(fetch "$BASE$path")"
  if [ "$code" != "200" ]; then fail "$path answered $code (expected 200)"; continue; fi
  if [ "$(sha "$TMP/body")" = "$(sha "$f")" ]; then pass "$path is identical to the repo"; else fail "$path differs from the repo (old deploy, or the page was altered on the way)"; fi
  case "$rel" in *.html)
    if grep -qi '^set-cookie:' "$TMP/head"; then fail "$path sets a cookie (the privacy policy says none)"; else pass "$path sets no cookie"; fi ;;
  esac
done < <(find dist -type f | LC_ALL=C sort)

if [ "$KIND" != "local" ]; then
  # 2. An address that does not exist shows our own 404 page, with status 404.
  code="$(fetch "$BASE/no-such-page-$(date +%s)/")"
  if [ "$code" = "404" ] && [ "$(sha "$TMP/body")" = "$(sha dist/404.html)" ]; then pass "unknown address shows our own 404 page (status 404)"; else fail "unknown address answered $code or not our 404 page"; fi

  # 3. Headers from _headers.
  fetch "$BASE/privacy/" >/dev/null
  [ "$(header x-content-type-options)" = "nosniff" ] && pass "security headers are present" || fail "X-Content-Type-Options header missing"
  robots="$(header x-robots-tag)"
  if [ "$KIND" = "spare" ]; then
    case "$robots" in *noindex*) pass "spare address says noindex" ;; *) fail "spare address lacks X-Robots-Tag: noindex" ;; esac
  else
    case "$robots" in *noindex*) fail "the public site says noindex (it must be indexable)" ;; *) pass "public site is indexable (no noindex)" ;; esac
  fi

  # 4. Address without the last slash still reaches the page.
  code="$(curl -sS -m 30 -A "$UA" -o /dev/null -L -w '%{http_code} %{url_effective}' "$BASE/privacy" 2>/dev/null)"
  case "$code" in "200 $BASE/privacy"|"200 $BASE/privacy/") pass "/privacy (no slash) reaches the page" ;; *) fail "/privacy (no slash) → $code" ;; esac
fi

if [ "$KIND" = "live" ]; then
  # 5. http → https, www → main name (path kept).
  loc="$(curl -sS -m 30 -A "$UA" -o /dev/null -w '%{http_code} %{redirect_url}' "http://$HOST/privacy/" 2>/dev/null)"
  case "$loc" in 30[178]\ https://$HOST/privacy/) pass "http goes to https" ;; *) fail "http://$HOST/privacy/ → $loc" ;; esac
  loc="$(curl -sS -m 30 -A "$UA" -o /dev/null -w '%{http_code} %{redirect_url}' "https://www.$HOST/privacy/" 2>/dev/null)"
  case "$loc" in 30[18]\ https://$HOST/privacy/) pass "www goes to the main name" ;; *) fail "https://www.$HOST/privacy/ → $loc" ;; esac
fi

echo
if [ "$FAILS" -eq 0 ]; then echo "All checks passed: $BASE matches the repo."; else echo "$FAILS check(s) FAILED."; exit 1; fi

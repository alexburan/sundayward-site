#!/usr/bin/env bash
# Stores the Cloudflare access token for sundayward.com on this Mac without showing it anywhere.
#
#   bash ops/set-cloudflare-token.sh
#
# Paste the token when asked (typing is hidden) and press Enter. The script asks Cloudflare whether the token is
# valid and what it may do, then writes ~/.config/sundayward/cloudflare.env (readable only by you). The token is
# never printed, never put on a command line and never written into this repo.
set -euo pipefail

API="https://api.cloudflare.com/client/v4"
DOMAIN="sundayward.com"
DIR="$HOME/.config/sundayward"; FILE="$DIR/cloudflare.env"

echo "Cloudflare access token for $DOMAIN. Typing is hidden; paste it and press Enter."
read -r -s -p "Token: " TOKEN; echo
TOKEN="$(printf '%s' "$TOKEN" | tr -d '[:space:]')"
[ -n "$TOKEN" ] || { echo "Nothing entered, nothing changed."; exit 0; }

# The token travels in a header read from stdin, so it never appears in the list of running programs.
cf() { printf 'Authorization: Bearer %s\n' "$TOKEN" | curl -sS -m 30 -H @- "$API$1"; }
field() { python3 -I -c 'import sys,json
try: d=json.load(sys.stdin)
except Exception: print(""); sys.exit()
cur=d
for k in sys.argv[1].split("."):
    try: cur=cur[int(k)] if isinstance(cur,list) else cur[k]
    except Exception: cur=""; break
print("" if cur is None else cur)' "$1"; }
ok() { [ "$(cf "$1" | field success)" = "True" ] && echo "ok" || echo "REFUSED"; }

STATUS="$(cf /user/tokens/verify | field result.status)"
if [ "$STATUS" != "active" ]; then echo "Cloudflare does not accept this token (status: ${STATUS:-unknown}). Nothing changed."; exit 1; fi

ZONE_JSON="$(cf "/zones?name=$DOMAIN")"
ZONE_ID="$(printf '%s' "$ZONE_JSON" | field result.0.id)"
ACCOUNT_ID="$(printf '%s' "$ZONE_JSON" | field result.0.account.id)"
[ -n "$ACCOUNT_ID" ] || ACCOUNT_ID="$(cf /accounts | field result.0.id)"
if [ -z "$ACCOUNT_ID" ]; then echo "The token is valid but cannot see the account. Check the token's permissions. Nothing changed."; exit 1; fi

echo "Token accepted. What it may do:"
echo "  Website hosting (Cloudflare Pages) ....... $(ok "/accounts/$ACCOUNT_ID/pages/projects")"
if [ -n "$ZONE_ID" ]; then echo "  Address book of $DOMAIN (DNS) ..... $(ok "/zones/$ZONE_ID/dns_records?per_page=1")"
else echo "  Address book of $DOMAIN (DNS) ..... REFUSED"; fi
echo "  Redirect lists (for www) ................. $(ok "/accounts/$ACCOUNT_ID/rules/lists")"

umask 077; mkdir -p "$DIR"
{ printf 'CLOUDFLARE_API_TOKEN=%s\n' "$TOKEN"; printf 'CLOUDFLARE_ACCOUNT_ID=%s\n' "$ACCOUNT_ID"; printf 'CLOUDFLARE_ZONE_ID=%s\n' "$ZONE_ID"; } > "$FILE"
chmod 600 "$FILE"; unset TOKEN
echo
echo "Saved. Tell Claude: \"token set\"."

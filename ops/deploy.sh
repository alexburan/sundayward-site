#!/usr/bin/env bash
# Publishes sundayward.com to Cloudflare Pages straight from this Mac (GitHub is not in the path).
#
#   bash ops/deploy.sh               build dist/, upload it, then check the live site against this repo
#   bash ops/deploy.sh --build-only  only build dist/ (used by ops/check-live.sh)
#   bash ops/deploy.sh --spare       upload, then check the spare <project>.pages.dev address instead of sundayward.com
#
# dist/ is built from the explicit list below, never from "everything in the folder": README, ops/ and .git must
# not be published. The upload needs ~/.config/sundayward/cloudflare.env (written by ops/set-cloudflare-token.sh).
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT="${SUNDAYWARD_PAGES_PROJECT:-sundayward-site}"
WRANGLER_VERSION="4.163.0"            # pinned; raise deliberately, to a version at least two weeks old
ENV_FILE="$HOME/.config/sundayward/cloudflare.env"
PUBLISH_FILES="index.html 404.html _headers"
PUBLISH_DIRS="assets privacy support terms"

MODE="${1:-}"
case "$MODE" in ""|--build-only|--spare) ;; *) echo "usage: bash ops/deploy.sh [--build-only|--spare]"; exit 2;; esac

rm -rf dist && mkdir dist
for f in $PUBLISH_FILES; do cp "$f" dist/; done
for d in $PUBLISH_DIRS; do cp -R "$d" dist/; done
find dist -name .DS_Store -delete
echo "Built dist/: $(find dist -type f | wc -l | tr -d ' ') files."
[ "$MODE" = "--build-only" ] && exit 0

# The live site must equal a commit: refuse to upload uncommitted edits.
if [ -n "$(git status --porcelain)" ]; then echo "Uncommitted changes: commit first, then deploy."; exit 1; fi
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE: run  bash ops/set-cloudflare-token.sh  first."; exit 1; }
set -a; . "$ENV_FILE"; set +a
: "${CLOUDFLARE_API_TOKEN:?missing in $ENV_FILE}" "${CLOUDFLARE_ACCOUNT_ID:?missing in $ENV_FILE}"

SHA="$(git rev-parse HEAD)"
echo "Uploading commit ${SHA:0:7} to Cloudflare Pages project \"$PROJECT\"…"
npx --yes "wrangler@$WRANGLER_VERSION" pages deploy dist \
  --project-name="$PROJECT" --branch=main \
  --commit-hash="$SHA" --commit-message="$(git log -1 --format=%s)" --commit-dirty=false
unset CLOUDFLARE_API_TOKEN

echo
if [ "$MODE" = "--spare" ]; then bash ops/check-live.sh --spare "$PROJECT.pages.dev"; else bash ops/check-live.sh; fi

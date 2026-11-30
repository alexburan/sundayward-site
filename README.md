# sundayward.com

The public website for the Sundayward iPhone app: home, privacy policy, support and terms.
Plain HTML and CSS, hosted on Cloudflare Pages at https://sundayward.com (DNS is in the same Cloudflare account).

Until 30 November 2026 the site was served by GitHub Pages. It moved because GitHub hid the account from outside
visitors and every page answered "Site not found". This repo is now only the history of the files: publishing goes
from this Mac straight to Cloudflare and does not pass through GitHub.

## Publishing

```
bash ops/deploy.sh        # build dist/ from an explicit file list, upload it, then check the live site
bash ops/check-live.sh    # is the live site byte for byte what is in this repo? (the website drift check)
```

- `ops/deploy.sh` refuses to upload uncommitted edits, so the live site always equals a commit. Merge to `main`
  first, then deploy from `main`.
- `ops/set-cloudflare-token.sh` stores the Cloudflare access token in `~/.config/sundayward/cloudflare.env`
  (outside this repo, readable only by the owner). Never commit a token.
- `_headers` sets the response headers and keeps the spare `*.pages.dev` address out of search engines.

## Rules

- `assets/season.js` colours the site by the church year (a port of `season-core.ts` in `alexburan/sundayward-app`).
- No cookies, analytics or third-party requests: the font is served from `assets/`. `ops/check-live.sh` proves it
  after every deploy (identical bytes, no cookie). Keep Cloudflare features that alter pages switched off
  (Web Analytics, Email Address Obfuscation, Rocket Loader, Bot Fight Mode).
- The privacy policy must match what the app, the gateway and this website actually do. Change them together.

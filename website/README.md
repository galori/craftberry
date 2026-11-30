# Craftberry public website

Buildless landing, support, and privacy pages for `https://craftberry.app`. Public contact: `gal+craftberry@steinitz.com`.

From this directory, with a supported Node.js runtime and an authenticated Cloudflare CLI, run:

```sh
../scripts/cloudflare.sh deploy ./public --dry-run
../scripts/cloudflare.sh deploy ./public
```

The config names the separate `craftberry-website` assets-only Worker and binds the registered custom domain. It must not replace either generation-service Worker. Only `public/` is uploaded; configuration, credentials, and source notes are outside the asset directory.

The wrapper uses the installed CLI with a compatible Node runtime without changing the user's existing Node default or relying on refreshed nodenv command shims. Run `../scripts/cloudflare.sh auth login` for the initial sign-in.

Preview with `python3 -m http.server 8765 --bind 127.0.0.1 --directory public`. Before release, verify the root, `/support/`, and `/privacy/` publicly over HTTPS, and update the coming-soon wording after App Store release. Privacy content must continue to reflect the actual deployed service and retention behavior.

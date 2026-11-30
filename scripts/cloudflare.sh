#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cli="${CLOUDFLARE_CLI_PATH:-$root/server/node_modules/cf/bin/cf}"
if [[ ! -f "$cli" ]]; then
    cli="$(npm root --global)/cf/bin/cf"
fi
if [[ ! -f "$cli" ]]; then
    echo "Cloudflare CLI is not installed. Install the repository's server dependencies or npm install --global cf." >&2
    exit 1
fi

supports_cli() {
    "$1" -e 'const [major, minor] = process.versions.node.split(".").map(Number); process.exit((major === 22 && minor >= 23) || (major === 24 && minor >= 22) || (major === 26 && minor >= 12) || major > 26 ? 0 : 1)'
}

runtime="$(command -v node)"
if ! supports_cli "$runtime"; then
    for candidate in /opt/homebrew/opt/node@24/bin/node /usr/local/opt/node@24/bin/node; do
        if [[ -x "$candidate" ]] && supports_cli "$candidate"; then
            runtime="$candidate"
            break
        fi
    done
fi
if ! supports_cli "$runtime"; then
    echo "Cloudflare CLI requires a supported recent Node.js release. Install Node 24.22+ (for example, brew install node@24)." >&2
    exit 1
fi
export PATH="$(dirname "$runtime"):$PATH"
exec "$runtime" "$cli" "$@"

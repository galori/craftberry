#!/bin/sh
set -eu

if [ "${CONFIGURATION:-}" != "Release" ]; then
    exit 0
fi

info_plist="${BUILT_PRODUCTS_DIR:?}/${INFOPLIST_PATH:?}"
if [ ! -f "$info_plist" ]; then
    echo "error: Release backend validation could not find $info_plist" >&2
    exit 1
fi

allowlist="${SRCROOT:?}/Config/app-attest-bundle-versions.json"
if [ ! -f "$allowlist" ]; then
    echo "error: Release backend validation could not find $allowlist" >&2
    exit 1
fi

python3 - "$info_plist" "$allowlist" <<'PY'
import json
import plistlib
import sys
from urllib.parse import urlsplit

with open(sys.argv[1], "rb") as plist_file:
    info = plistlib.load(plist_file)

backend = info.get("BackendBaseURL")
if not isinstance(backend, str):
    backend = ""
lowered = backend.strip().lower()
try:
    parsed = urlsplit(backend.strip())
    host = (parsed.hostname or "").lower()
except ValueError:
    parsed = None
    host = ""

placeholder_hosts = {"example.com", "example.org", "example.net", "example.invalid"}
placeholder_suffixes = (
    ".example", ".example.com", ".example.org", ".example.net", ".invalid", ".test"
)
placeholder_terms = ("placeholder", "your-domain", "yourdomain", "replace-me", "change-me", "$", "<", ">")
backend_valid = (
    parsed is not None
    and parsed.scheme.lower() == "https"
    and host
    and host not in placeholder_hosts
    and host not in {"localhost", "127.0.0.1", "::1"}
    and not host.endswith(placeholder_suffixes)
    and not any(term in lowered for term in placeholder_terms)
)
if not backend_valid:
    print("error: Release builds require a real HTTPS generation endpoint in CRAFTBERRY_BACKEND_BASE_URL.", file=sys.stderr)
    raise SystemExit(1)

with open(sys.argv[2], "rb") as allowlist_file:
    allowed = [str(value).strip() for value in json.load(allowlist_file).get("allowedBundleVersions", []) if str(value).strip()]
bundle_version = str(info.get("CFBundleVersion", "")).strip()
if not allowed:
    print(f"error: {sys.argv[2]} lists no allowed bundle versions; the Worker would reject every enrollment.", file=sys.stderr)
    raise SystemExit(1)
if bundle_version not in allowed:
    print(
        f"error: CFBundleVersion {bundle_version!r} is not in {sys.argv[2]} ({', '.join(allowed)}).",
        file=sys.stderr,
    )
    raise SystemExit(1)

print(f"Release generation endpoint and App Attest bundle version {bundle_version} are configured.")
PY

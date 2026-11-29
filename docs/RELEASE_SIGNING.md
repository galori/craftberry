# Release signing and App Attest

The `Release signing (App Attest)` workflow
(`.github/workflows/release-signing.yml`) answers one question: can the signing
Mac produce a signed Release build whose signed entitlements carry App Attest?
Debug builds deliberately carry no entitlement (see #78), so this is the only
job that checks Release.

It is manual (`workflow_dispatch`) and runs on the `self-hosted` Mac that holds
the signing certificate and the iPhone. It uses the machine's existing login
keychain and stores no secrets.

## Run it

From the Actions tab, choose **Release signing (App Attest)** → **Run workflow**
on the branch you want to check, or with the GitHub CLI:

```sh
gh workflow run release-signing.yml --repo galori/craftberry --ref main
gh run watch "$(gh run list --repo galori/craftberry --workflow release-signing.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
```

Use the branch you want to check in `--ref` if it is not `main`.

The workflow:

1. checks that `xcode-select` points at a full Xcode, not Command Line Tools;
2. archives `Craftberry` with `-configuration Release -destination 'generic/platform=iOS'`
   and `-allowProvisioningUpdates`, using the project's automatic signing team;
3. verifies the code signature, then asserts the signed app has
   `com.apple.developer.devicecheck.appattest-environment`;
4. prints the embedded provisioning profile's name, team id and expiry, and
   checks the signature team matches it;
5. prints `CFBundleShortVersionString`, `CFBundleVersion`, and the
   `APP_ATTEST_ENVIRONMENT` / `APP_ATTEST_ALLOWED_BUNDLE_VERSIONS` values the
   generation service must be configured with for this build.

## What a pass means

The job succeeds only when the signed app really carries the App Attest
entitlement. A passing run prints one summary line, for example:

```
PASS: Release signed, team N3G3T6D9G9, appattest-environment=production, CFBundleVersion=1, APP_ATTEST_ALLOWED_BUNDLE_VERSIONS='1'
```

That line means: the renewed Apple Developer team can sign Release with App
Attest; the provisioning profile belongs to the same team; and the server needs
`APP_ATTEST_ALLOWED_BUNDLE_VERSIONS='1'` (plus `APP_ATTEST_ENVIRONMENT` matching
the printed environment) to accept this build's attestations. Release is
expected to print `production`; a different value still passes the presence
check but emits a warning because docs/GENERATION_SERVICE.md expects production.

A failure names the missing piece. The two common ones are a missing
entitlement (App Attest is not enabled for the `com.craftberry.app` App ID, so
the profile has no such capability) and an archive that could not sign (the
team is not active yet, or no Release profile exists).

This check does not prove enrollment end to end: it does not run the app, talk
to Apple's App Attest service, or exercise the server. It proves only that the
signed artifact carries the capability. A device enrollment still needs a real
iPhone and a configured backend.

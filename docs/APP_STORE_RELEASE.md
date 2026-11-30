# App Store release readiness

The initial 1.0 (1) upload is a preliminary build, not a release candidate. Build 2 adds the purchase flow, authenticated subscription delivery, explicit AI consent, and the required-reason privacy manifest. Do not submit until the outstanding checks below pass.

## Product settings

- US-only launch. Free download, five free online generations per installation, then Craftberry Pro.
- Product `com.craftberry.app.pro.monthly`: US$0.99/month, first month free for eligible subscribers. The app displays the price and actual trial period returned by StoreKit, not a hardcoded price.
- Saved projects remain available to open, build, and export without Pro. Both online generation and revision use the allowance. Cached examples do not call the generation service.
- Manual release after review. Public website `https://craftberry.app`; support contact `gal+craftberry@steinitz.com`. Apple review contact information is held in App Store Connect, not this repository.

## Purchase and privacy behavior

- A server `402 payment_required` opens Pro without discarding the prompt. Purchase, restore, refresh, and subscription-management controls are available from the Pro button.
- The app shares the same App Attest credential provider between generation and entitlement synchronization. Assertions bind the body, operation key, and `/v1/entitlement` route.
- Transactions are sent to the service for verification before being finished. Failed delivery remains unfinished for retry at launch or through restore. The client never grants server-side access from an unverified transaction.
- Before sending any generation or revision prompt, the app asks permission and identifies Cloudflare and OpenAI. Declining leaves saved-project functionality available. The consent is stored locally; UI tests use an isolated in-memory consent state.
- The privacy manifest declares local UserDefaults and file-timestamp access for retention and user-selected files, with no tracking. App Store privacy-label answers must still reflect service-side collection.

## Validation

Use `swift test`, `scripts/lint.sh --strict --no-cache`, a Release compiler build, and simulator `CreationViewModelTests`. The focused UI test `CraftberryUITests/testReleaseScreensAndAIConsent` exercises Pro navigation, the privacy link, explicit consent, and generation, and records welcome/consent/result screenshots. Use the large iPhone and iPad simulators for the corresponding App Store screenshot sizes.

The Apple sources for the implementation contracts are [Transaction](https://developer.apple.com/documentation/storekit/transaction), [finish](https://developer.apple.com/documentation/storekit/transaction/finish()), and [required-reason declarations](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api).

## Still required before submission

1. Authenticate Cloudflare, deploy `website/` as a separate static-assets site, and bind `craftberry.app`. Verify `/support/` and `/privacy/` publicly over HTTPS. Do not replace the generation Worker with the static website.
2. Deploy the generation service with build 2 in its App Attest allowlist. Configure the documented App Store verifier fields using the matching Apple root certificate. Do not store provider keys, tokens, or private signing material in Git.
3. Test an actual TestFlight subscription, first-month trial, restore, cancellation/expiry, and generation after the five-free limit. TestFlight transactions use Apple's Sandbox environment even though Release App Attest uses production. Configure and verify that environment deliberately; do not disable signature, bundle-ID, or product-ID checks. Switch or separate the StoreKit environment for public production before release.
4. Set App Store Server Notifications URLs and test verified notifications. Ensure actual server access follows renewals, expiration, and refunds.
5. Complete the privacy questionnaire, content-rights declaration, age rating, encryption declaration, and subscription review screenshot. Confirm website text reflects deployed behavior, and have the owner approve any factual or policy choices not established by the implementation.
6. Run the full release Minecraft device suite on the dedicated calibrated iPhone 13 Pro, then verify the actual Release build's App Attest enrollment, generation, export, and generic share behavior. Simulator/fake-client checks do not establish device acceptance or live purchases.
7. Archive the merged main revision, verify the privacy manifest and production App Attest entitlement in the archive, upload build 2 or a later unused build number, select that build, and submit the app and its first subscription together. Keep manual release selected.

The changes here do not add new Minecraft content families or change emitted packs; no new example prompts or separate Minecraft mechanic scenario is needed for the purchase/privacy increment. The full release acceptance requirement remains outstanding.

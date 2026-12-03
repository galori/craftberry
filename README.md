# Craftberry

Craftberry is an iOS app for turning a natural-language prompt into a typed, locally validated Minecraft Bedrock add-on project and compiling it into a deterministic `.mcaddon`. It supports the bounded content families listed in [`CAPABILITIES.md`](CAPABILITIES.md); requests outside the active profile fail clearly. Project delivery status and handoffs are maintained in Orca.

```text
Prompt → typed AddOnProject → local validation and asset generation
→ pinned Bedrock compiler → compilation report → .mcaddon export
```

The model produces semantic intent only. Swift owns identifiers, UUIDs, Bedrock JSON, textures, localization, archive paths, validation, and packaging.

## Run locally

1. Install full Xcode, then open `Craftberry.xcodeproj`.
2. Copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and set `OPENAI_API_KEY` for a Debug-only personal build. This key is compiled into the app: never commit, archive, TestFlight, or distribute it.
3. Select an iOS Simulator and run the `Craftberry` scheme; no development team or Minecraft installation is needed for the initial workflow.
4. Generate the supported sword project and tap **Build .mcaddon**. Export the artifact through the share sheet or save it to Files. Transfer it to a physical iPhone later for Minecraft validation.

Telemetry is off by default. If enabled in **Privacy & Data**, Craftberry stores fixed action/outcome events locally; it never records prompts, artwork, project names, or files and does not upload telemetry. Turning it off deletes stored events. Before a distributable build, configure `CRAFTBERRY_PRIVACY_CONTACT_URL` with a real HTTPS privacy contact page. Empty or example placeholder URLs fail distributable validation.

Release builds use the authenticated generation service; configuring the HTTPS service origin and Apple App Attest application setup is a separate staging step. See [docs/GENERATION_SERVICE.md](docs/GENERATION_SERVICE.md) for the runnable service and deployment requirements. Debug builds remain on the existing local personal-POC key path.

## Validate

```sh
xcodebuild -scheme Craftberry -destination 'platform=iOS Simulator,name=iPhone 16 Pro' test
xcodebuild -scheme Craftberry -destination 'generic/platform=iOS' build
```

Saved sidecar schema/profile compatibility and migration behavior are documented
in [`docs/SAVED_PROJECT_MIGRATION.md`](docs/SAVED_PROJECT_MIGRATION.md).

## Bedrock compatibility learnings

Bedrock can silently omit a custom item from the Creative inventory when its
menu_category.group is not a real, localized group key. Generic generated
items such as ingots should use the items category and omit group; namespaced
groups are reserved for keys confirmed in the pinned
[Mojang Bedrock samples](https://github.com/Mojang/bedrock-samples/tree/v1.26.30.5).
An item may still appear in generated recipe metadata while being unavailable
to the in-game Creative search, so recipe and inventory checks must both be
covered.

For every future content-family or material enhancement:

- Compare each new JSON shape and menu key with the pinned Bedrock samples
  before implementing it.
- Enable Minecraft's Content Log before importing, then treat its reported
  file and field path as the source of truth for load-time failures.
- Add compiler assertions for the exact emitted JSON and a focused physical
  E2E that searches for and uses the new item in Minecraft.
- Treat a successful coordinate tap as input delivery, not proof of navigation:
  optional Bedrock banners can move Ore UI controls. When a control has more
  than one calibrated layout, try the known positions but confirm the intended
  screen with exact OCR before continuing; keep the final assertion exact.
- When device validation reveals a new engine constraint, add the concise
  lesson here and mirror any procedural change in AGENTS.md; keep this list
  updated as the compatibility profile grows.
- Entity format 1.26.10 removed `minecraft:pushable`: emit
  `minecraft:pushable_by_entity` and `minecraft:pushable_by_block` (both `{}`,
  pinned to chicken 1.26.10). The legacy key fails the whole entity file with
  "not present in the Schema" in the Content Log.
- Custom spawn-egg items need `minecraft:entity_placer` with the entity id, or
  the egg is a generic item and using it does nothing. The egg's entity must
  also load: a rejected entity file surfaces at use time as a silent fizzle
  (no spawn, no consumption) and at summon time as an unknown-type syntax
  error, never at import.
- Do not reuse a vanilla render controller with variant arrays for custom
  entities: `controller.render.pig` errors on the missing `texture.saddled`
  variant. Ship a minimal per-entity controller plus its body texture instead.
- The iOS prediction bar displaces SwiftUI `.toolbar(placement: .keyboard)`
  content, hiding Done buttons; prompt fields that accept game terms disable
  autocorrection so predictions neither corrupt input nor remove the toolbar.
- Bedrock's chat header shows either the classic "Chat and Commands" title or a
  "My Position" coordinates/sharing variant; chat-open detection must accept
  both, since the input bar below behaves identically.
- Enchanting-table inventory cells ignore synthesized taps, double-taps, holds,
  and drags while the dialog's own buttons respond, so table-slot automation is
  not currently possible; verify enchantability through `/enchant` on the held
  item instead and assert the engine's success output.
- The in-world HUD hotbar uses a tighter slot pitch than the crafting UI's
  hotbar row; HUD slot taps need their own calibration plus a tooltip confirm.
- Block format 1.21.100 removed `minecraft:destroy_time`: emit
  `minecraft:destructible_by_mining` with `seconds_to_destroy` instead, or the
  whole block file fails with "not present in the Schema" in the Content Log.
- `blocks.json` needs a top-level `format_version` (vanilla uses `1.21.40`);
  without it the engine warns and assumes `1.1.0`.
- Feature-rule scatter `extent` requires maximum greater than minimum; `[0, 0]`
  fails the rule. Minimal valid scatter is `[0, 1]`.
- A `.mcstructure` file directly in `structures/` registers under the
  `mystructure` namespace; namespaced references need
  `structures/<namespace>/<name>.mcstructure`, or the feature reports the
  structure as not existing.
- A generated item used as a smithing transform base needs
  `minecraft:transformable_items`; an untagged item is refused by the base cell
  and returned to the hotbar, so the recipe never matches (run 46822739846
  left the cell empty; run 46832237195 passed with the tag).
- A generated item cannot be a smithing transform material: the engine requires
  `minecraft:transform_materials`, and a recipe that names a generated item
  there never loads (run 46810408444 reported "addition item must have the
  'minecraft:transform_materials' tag"). Pair a generated base with a vanilla
  material such as `minecraft:netherite_ingot`. The transform base is
  tag-driven: a generated base works once it carries
  `minecraft:transformable_items` (run 46832237195).
- The smithing trim material cell is not tag-driven. It accepts only Bedrock's
  fixed list of vanilla trim materials, so a trim recipe's addition must be one
  of those items. A generated addition fails at load with "should be a valid
  trim material, but isn't" (runs 46965915442 and 46973433432). Adding
  `minecraft:trim_materials` does not help: the same rejection stays and
  vanilla's `smithing_armor_trim` recipe then enumerates the item and fails
  too, so the validator rejects a generated trim addition.
- Brewed elixirs are scripted effects, not engine potions. Overriding
  `minecraft:potion` renames every potion in the add-on, so a drink is an
  ordinary generated item handled by `scripts/main.js`: `itemUse` removes one
  item from the player's selected slot through `minecraft:inventory` and
  `selectedSlotIndex`, then applies the validated effect. A splash drink also
  spawns `minecraft:splash_spell_emitter` and affects living entities within
  its validated radius. The script module stays on stable `@minecraft/server`
  `2.8.0`; never emit a beta or experimental module for drinks.

## Physical iPhone workflow

Prerequisites: a paired, trusted, unlocked iPhone with Developer Mode enabled, full Xcode command line tools, `jq`, and the existing development team signing setup. Device workflow output stays under `.build/ios-device`.

```sh
scripts/ios-device.sh list
scripts/ios-device.sh run
scripts/ios-device.sh test
DEVICE_ID=<xcode-device-id> scripts/ios-device.sh test
```

`run` builds a normal Debug app, installs it, and launches it on the selected iPhone. Live generation still needs `Config/Secrets.xcconfig` with `OPENAI_API_KEY`.

`test` runs the deterministic UI smoke test with the internal Debug-only `--ui-testing` launch mode. It does not need an API key, retains a timestamped `.xcresult`, and stops at the iOS share sheet. Importing the exported `.mcaddon` into Minecraft and validating gameplay remains a separate manual device acceptance step.

## Minecraft validation (standalone, not part of Craftberry's own tests)

Two more scripts drive that Minecraft-side validation without exercising Craftberry itself, on the theory that they exercise two fundamentally different control surfaces and so have to run as separate legs:

1. **`scripts/minecraft-import.sh`** — generates a fresh fixture `.mcaddon` on the Mac (via the `MinecraftFixture` Swift package executable; no device involved), serves it over a local HTTP server, and drives **Safari** (not Craftberry) via a new `MinecraftHandoffUITests` XCUITest target to download it and hand it off to Minecraft's "Open in Minecraft" import. Safari is standard UIKit, so this leg uses the same accessibility-identifier-driven XCUITest approach as `scripts/ios-device.sh`. `xcodebuild`'s `TEST_RUNNER_` environment-variable forwarding does not reach the on-device test runner app the way it does the simulator, so the script instead writes the server URL/display name into the tracked `CraftberryUITests/MinecraftImportConfig.json` before each build; expect that file to show as locally modified after a run. **Verified end-to-end on a physical iPhone**: every identifier was calibrated against live accessibility-tree dumps, and it reliably lands in Minecraft's foreground across repeated runs. One residual flake in Safari's address bar (a widely-reported XCUITest/Safari keyboard-focus race, not fixable by better element targeting alone) is absorbed by the script retrying the whole `xcodebuild test` invocation up to 3 times. After a successful handoff, a teardown block returns to Files and removes the just-downloaded `.mcaddon` (confirmed live: its context menu exposes **Remove Download**, not the generic **Delete**, since it's a Safari-download placeholder) so repeated runs don't pile up stale Downloads entries — 273 stale items had accumulated there from prior manual use before this existed. This cleanup runs regardless of test outcome and never affects the test's own pass/fail result.
2. **`scripts/minecraft-mirror-drive.sh`** — activates the imported pack in a test world and confirms it appears correctly in-game. Minecraft Bedrock's own UI runs on a custom renderer (Coherent Gameface / Ore UI), not UIKit, so it exposes no accessibility tree XCUITest can navigate. Pointer events from iPhone Mirroring (including raw Quartz clicks) work on standard iOS UI but are ignored by Ore UI; this leg therefore uses Minecraft's keyboard focus navigation (Tab/arrow keys + Return), with screenshot + Vision-framework OCR verification (`scripts/ocr.swift`). It has been exercised end-to-end on the physical iPhone: the behavior pack activated, its matching resource pack auto-activated, the world loaded with the custom sword rendering in hand and in the hotbar, and OCR matched the fixture's pack ID in the Content Log.

These two legs run sequentially, not concurrently: starting an iPhone Mirroring session locks the phone's own screen, and Xcode/XCUITest cannot talk to a locked device's UI — so leg 1 (device unlocked, driven by Xcode) must finish before leg 2 (device locked, driven by the mirror) begins.

### Coordinate-touch proof (USB only)

`scripts/minecraft-coordinate-touch.sh` is the deliberately small proof for Bedrock UI that does not expose accessibility elements. Quit iPhone Mirroring, unlock the iPhone, and connect it by USB. The test cold-launches Minecraft, waits for its main menu, taps the calibrated Play-button coordinate through XCTest, and retains before/after device screenshots in `.build/minecraft-coordinate-touch`. It uses a normalized coordinate within Minecraft's application frame, avoiding dependence on Mac mirror-window pixels. The runner exports the post-tap screenshot and requires Vision OCR to find `My World` on the resulting world list, proving that device-level XCTest input reaches a target that Mirroring's indirect pointer does not.

**Manual steps neither script can automate:**
- Starting the iPhone Mirroring session itself — there is no CLI/AppleScript/URL scheme for this; open **iPhone Mirroring.app**, select the device, and authenticate with Face ID/passcode on the phone by hand before running `minecraft-mirror-drive.sh`.
- Before `run`, replace both `REPLACE_WITH_IMPORTED_PACK_DIGITS` values in `scripts/minecraft-activation-steps.json` with a digits-only substring from the just-imported fixture name. Minecraft consumes some letters as in-game shortcuts while filtering. The keyboard focus sequence is calibrated for the existing creative world named **My World** and should be rechecked after a Minecraft UI update. The script automatically moves a mirror window whose origin is negative, preventing `screencapture -R` from silently cropping evidence images.

Direct creative-inventory lookup of the item's localized display name remains a pending device-acceptance check: the inventory grid did not respond to keyboard focus navigation in the initial calibration. The current automated assertion is the imported pack-ID match in the load-time Content Log, alongside the observed correctly rendered item.

### Full physical-device Minecraft acceptance

The physical suite checks Craftberry's Debug export path on the dedicated iPhone 13 Pro. The `redstone` scenario exports a `.mcaddon`, imports it into Minecraft, activates both pack halves in a reusable Creative world, and crafts a Redstone Ingot and Pickaxe. The other scenarios export a `.mcworld` with both packs already active, import that world, and check the named in-game output. These focused checks skip the repeated pack-activation menus.

Minecraft coordinate UI changes with the device and Minecraft release. The checked-in [MinecraftDeviceE2EConfig.json](CraftberryUITests/MinecraftDeviceE2EConfig.json) is enabled and calibrated for the dedicated iPhone 13 Pro. Quit iPhone Mirroring, keep rotation lock on, unlock the USB-connected iPhone, and run:

```sh
scripts/ios-device.sh minecraft-e2e redstone
scripts/ios-device.sh minecraft-e2e emerald
scripts/ios-device.sh minecraft-e2e-all
```

Run one focused scenario while developing. Run the full seventeen-scenario stable suite for a roadmap milestone, a broad compiler or packaging change, a Minecraft update, or a release. The `mechanic` scenario uses a scripted charm and observes its timed effect and expiry. The `migration` scenario runs app-only: it opens a committed schema-1 sidecar, revises and rebuilds it, and checks the source file and the imported texture, so it needs no Minecraft world and no coordinates. The `boss` scenario exercises a health-triggered second phase, a Survival attack, and the deterministic reward drop. The `music-record` scenario is currently blocked: custom `minecraft:record` sound-event names require the Beta APIs experiment, while Craftberry's stable profile keeps experiments off. Its physical acceptance has not been run and is not part of the stable full suite. GitHub Actions runs the stable suite nightly. A manual workflow run can select one focused scenario or the full suite. The workflow does not run the phone suite on every pull request; pull requests still run the Swift unit tests and linter.

Each prepared-world scenario removes its exact named test world before and after the run. The regular `.mcaddon` scenario reuses `craftberry test` and removes only generated packs after the run. In both paths XCTest terminates Minecraft before the Mac-side AFC cleanup. The cleanup script matches prepared test worlds by exact name, so a partial-name match cannot select another world.

### Interactive calibration (agent and LLDB)

For step-by-step calibration without timed pauses, the same plan is exposed
through two interactive frontends that share the automatic Craftberry
export/import and post-import cold launch:

- **Agent JSON controller** (`scripts/minecraft-calibrate.sh`): a resumable
  USB-only controller on `127.0.0.1:8765` via `iproxy`. See
  `docs/MINECRAFT_DEVICE_AUTOMATION.md` for the full CLI lifecycle
  (`start`, `status`, `list-steps`, `observe`, `step`, `run-until`,
  `mark-complete`, `select-step`, ad hoc `tap`/`drag`/etc., `stop`).

- **LLDB debugger console** (Xcode breakpoints on
  `MinecraftDebuggerConsole.beforeStepCheckpoint` / `afterStepCheckpoint`):
  drive the run from the Debug Area while paused. Also documented in
  `docs/MINECRAFT_DEVICE_AUTOMATION.md`.

Both replace the temporary `MINECRAFT_E2E_OBSERVE_*` pauses and the
60/45-second crafting observation sleeps, which have been removed.

The core is also exposed as the `CraftberryCore` Swift package target for isolated Swift 6 compiler tests. Current roadmap, project decisions, milestone status, and handoffs are maintained in the Orca project record at `~/workspace/repo-notes/projects/craftberry/`; [ROADMAP.md](ROADMAP.md) points to that source. See [CAPABILITIES.md](CAPABILITIES.md) for profile support and verification status and [docs/MINECRAFT_DEVICE_AUTOMATION.md](docs/MINECRAFT_DEVICE_AUTOMATION.md) for device-validation procedures.

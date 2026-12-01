import CoreGraphics
import Foundation

/// Replacement coordinates for one step on one screen. Absent fields keep the step's own value,
/// and a field the step's action does not use is ignored.
struct MinecraftStepCoordinateOverride: Decodable, Equatable {
    let x: CGFloat?
    let y: CGFloat?
    let fallbackX: CGFloat?
    let fallbackY: CGFloat?
    let endX: CGFloat?
    let endY: CGFloat?
}

/// A screen size in whole points, ordered small-first so a landscape reading of the same device
/// matches the same key.
struct MinecraftDeviceScreenSize: Equatable {
    let width: Int
    let height: Int

    init(points: CGSize) {
        let roundedWidth = Int(points.width.rounded())
        let roundedHeight = Int(points.height.rounded())
        width = min(roundedWidth, roundedHeight)
        height = max(roundedWidth, roundedHeight)
    }

    var key: String { "\(width)x\(height)" }
}

extension MinecraftE2EConfiguration {
    /// The steps this configuration runs on `screen`. With no overrides key, or no key matching the
    /// screen, this returns the configuration untouched.
    func calibrated(for screen: MinecraftDeviceScreenSize) -> MinecraftE2EConfiguration {
        guard let overrides = deviceOverrides?[screen.key] else { return self }
        return MinecraftE2EConfiguration(
            enabled: enabled,
            steps: steps.map { $0.applying(overrides[$0.name]) },
            migration: migration,
            deviceOverrides: deviceOverrides
        )
    }
}

extension MinecraftStep {
    /// This step with every coordinate `override` supplies replaced. A nil override, or one whose
    /// fields this action does not read, leaves the step as it is.
    func applying(_ override: MinecraftStepCoordinateOverride?) -> MinecraftStep {
        guard let override else { return self }
        let action: Action
        switch self.action {
        case .tap(let x, let y):
            action = .tap(x: override.x ?? x, y: override.y ?? y)
        case .pressAndHold(let x, let y, let seconds):
            action = .pressAndHold(x: override.x ?? x, y: override.y ?? y, seconds: seconds)
        case .tapIfText(let x, let y, let text):
            action = .tapIfText(x: override.x ?? x, y: override.y ?? y, text: text)
        case .tapTextRow(let x, let text):
            action = .tapTextRow(x: override.x ?? x, text: text)
        case .tapUntilText(let x, let y, let fallbackX, let fallbackY, let text):
            action = .tapUntilText(
                x: override.x ?? x,
                y: override.y ?? y,
                fallbackX: override.fallbackX ?? fallbackX,
                fallbackY: override.fallbackY ?? fallbackY,
                text: text
            )
        case .drag(let x, let y, let endX, let endY):
            action = .drag(
                x: override.x ?? x,
                y: override.y ?? y,
                endX: override.endX ?? endX,
                endY: override.endY ?? endY
            )
        case .tapUntilPixels(let x, let y, let fallbackX, let fallbackY, let expectation):
            action = .tapUntilPixels(
                x: override.x ?? x,
                y: override.y ?? y,
                fallbackX: override.fallbackX ?? fallbackX,
                fallbackY: override.fallbackY ?? fallbackY,
                expectation: expectation
            )
        case .wait, .swipeUp, .keyboardText, .numericKeyboardText, .typeText, .chatCommand,
             .assertText, .assertPixels, .teleportToLocatedBiome, .visitLocatedBiome,
             .recordPixelBaseline, .assertPixelBurst, .calibrationRequired:
            return self
        }
        return MinecraftStep(name: name, action: action)
    }
}

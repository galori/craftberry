import CoreGraphics
import XCTest
@testable import MinecraftDeviceCalibration

final class MinecraftDeviceCalibrationTests: XCTestCase {
    private func decodeConfiguration(_ json: String) throws -> MinecraftE2EConfiguration {
        try JSONDecoder().decode(MinecraftE2EConfiguration.self, from: Data(json.utf8))
    }

    private let se = MinecraftDeviceScreenSize(points: CGSize(width: 375, height: 667))
    private let seLandscape = MinecraftDeviceScreenSize(points: CGSize(width: 667, height: 375))
    private let pro = MinecraftDeviceScreenSize(points: CGSize(width: 393, height: 852))

    func testAConfigurationWithoutOverridesKeepsItsSteps() throws {
        let configuration = try decodeConfiguration(
            """
            {
              "enabled": true,
              "steps": [{"name": "Tap CREATE", "action": "tap", "x": 0.178, "y": 0.5736}]
            }
            """
        )

        XCTAssertNil(configuration.deviceOverrides)
        XCTAssertEqual(configuration.calibrated(for: se).steps, configuration.steps)
    }

    func testAMatchingOverrideMovesOnlyItsStep() throws {
        let configuration = try decodeConfiguration(
            """
            {
              "enabled": true,
              "steps": [
                {"name": "Tap Create new world", "action": "tap", "x": 0.838, "y": 0.288},
                {"name": "Wait for the world list", "action": "wait", "seconds": 1}
              ],
              "deviceOverrides": {
                "375x667": {"Tap Create new world": {"x": 0.5, "y": 0.44}}
              }
            }
            """
        )

        XCTAssertEqual(configuration.calibrated(for: se).steps, [
            MinecraftStep(name: "Tap Create new world", action: .tap(x: 0.5, y: 0.44)),
            MinecraftStep(name: "Wait for the world list", action: .wait(seconds: 1))
        ])
    }

    func testAKeyThatDoesNotMatchTheScreenChangesNothing() throws {
        let configuration = try decodeConfiguration(
            """
            {
              "enabled": true,
              "steps": [{"name": "Tap Create new world", "action": "tap", "x": 0.838, "y": 0.288}],
              "deviceOverrides": {
                "375x667": {"Tap Create new world": {"x": 0.5, "y": 0.44}}
              }
            }
            """
        )

        XCTAssertEqual(configuration.calibrated(for: pro).steps, configuration.steps)
        XCTAssertEqual(
            configuration.calibrated(for: MinecraftDeviceScreenSize(points: CGSize(width: 390, height: 844))).steps,
            configuration.steps
        )
    }

    func testALandscapeReadingOfTheSameScreenMatchesItsPortraitKey() throws {
        let configuration = try decodeConfiguration(
            """
            {
              "enabled": true,
              "steps": [{"name": "Tap Create new world", "action": "tap", "x": 0.838, "y": 0.288}],
              "deviceOverrides": {
                "375x667": {"Tap Create new world": {"x": 0.5, "y": 0.44}}
              }
            }
            """
        )

        XCTAssertEqual(configuration.calibrated(for: seLandscape).steps, configuration.calibrated(for: se).steps)
    }

    func testAnOverrideWithNoUsableEntryLeavesTheStepAlone() throws {
        let configuration = try decodeConfiguration(
            """
            {
              "enabled": true,
              "steps": [
                {"name": "Tap CREATE", "action": "tap", "x": 0.178, "y": 0.5736},
                {"name": "Wait for the world list", "action": "wait", "seconds": 1}
              ],
              "deviceOverrides": {
                "375x667": {
                  "Wait for the world list": {"x": 0.5},
                  "Scroll the sidebar down": {"y": 0.5}
                }
              }
            }
            """
        )

        XCTAssertEqual(configuration.calibrated(for: se).steps, [
            MinecraftStep(name: "Tap CREATE", action: .tap(x: 0.178, y: 0.5736)),
            MinecraftStep(name: "Wait for the world list", action: .wait(seconds: 1))
        ])
    }

    func testAnOverrideSuppliesOnlyTheCoordinatesItNames() throws {
        let configuration = try decodeConfiguration(
            """
            {
              "enabled": true,
              "steps": [
                {"name": "Scroll the sidebar down", "action": "drag", "x": 0.15, "y": 0.88, "endX": 0.15, "endY": 0.2}
              ],
              "deviceOverrides": {
                "375x667": {"Scroll the sidebar down": {"endY": 0.3}}
              }
            }
            """
        )

        XCTAssertEqual(configuration.calibrated(for: se).steps, [
            MinecraftStep(name: "Scroll the sidebar down", action: .drag(x: 0.15, y: 0.88, endX: 0.15, endY: 0.3))
        ])
    }
}

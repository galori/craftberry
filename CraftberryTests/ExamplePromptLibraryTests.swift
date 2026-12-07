#if canImport(UIKit)
import XCTest
@testable import Craftberry

final class ExamplePromptLibraryTests: XCTestCase {
    func testLibraryIsLargeEnoughToFeelFresh() {
        XCTAssertGreaterThanOrEqual(ExamplePromptLibrary.all.count, 30)
    }

    func testPromptTextIsUniqueAndPresentable() {
        var seen = Set<String>()
        for prompt in ExamplePromptLibrary.all {
            XCTAssertFalse(prompt.emoji.isEmpty, "\(prompt.text) is missing an emoji")
            XCTAssertFalse(prompt.text.isEmpty)
            XCTAssertLessThanOrEqual(prompt.text.count, 72, "\(prompt.text) is too long for one suggestion row")
            XCTAssertTrue(seen.insert(prompt.text).inserted, "Duplicate prompt: \(prompt.text)")
        }
    }

    /// Every suggested prompt must stay inside the active capability profile, so tapping one
    /// never lands the user in `.unsupported`.
    func testEveryPromptNamesASupportedVanillaMaterial() {
        for prompt in ExamplePromptLibrary.all {
            let text = prompt.text.lowercased()
            // Biome prompts name a surface block, not an ingot material.
            XCTAssertTrue(
                text.contains("biome") || Self.materialKeywords.contains { text.contains($0) },
                "\(prompt.text) does not name a material the profile supports"
            )
        }
    }

    func testEverySupportedMaterialIsSuggestedAtLeastOnce() {
        let corpus = ExamplePromptLibrary.all.map { $0.text.lowercased() }
        for keyword in Self.materialKeywords {
            XCTAssertTrue(
                corpus.contains { $0.contains(keyword) },
                "No example prompt exercises \(keyword)"
            )
        }
    }

    /// Guards the AGENTS.md rule that new capabilities bring new example prompts with them.
    func testEachSupportedProjectKindIsWellRepresented() {
        let corpus = ExamplePromptLibrary.all.map { $0.text.lowercased() }
        let toolSets = corpus.filter { $0.contains("tool set") }
        let weaponSets = corpus.filter { $0.contains("weapon set") }
        let armorSets = corpus.filter { $0.contains("armor set") }
        let consumableSets = corpus.filter { $0.contains("consumable set") }
        let blockSets = corpus.filter { $0.contains("block set") }
        let hostileEntitySets = corpus.filter { $0.contains("hostile") && ($0.contains("entity set") || $0.contains("mob set") || $0.contains("creature set")) }
        let bossEntitySets = corpus.filter { $0.contains("boss") && ($0.contains("phase") || $0.contains("encounter")) }
        let tameableEntitySets = corpus.filter { $0.contains("tameable") && ($0.contains("companion") || $0.contains("creature") || $0.contains("pet")) }
        let mechanicSets = corpus.filter { $0.contains("charm") }
        let effectEntitySets = corpus.filter { $0.contains("creature") && ($0.contains("chime") || $0.contains("bell") || $0.contains("zap")) }
        let biomeSets = corpus.filter { $0.contains("biome") }
        let ingotSets = corpus.filter { $0.contains("ingot") }
        XCTAssertGreaterThanOrEqual(toolSets.count, 4)
        XCTAssertGreaterThanOrEqual(weaponSets.count, 4)
        XCTAssertGreaterThanOrEqual(armorSets.count, 4)
        XCTAssertGreaterThanOrEqual(consumableSets.count, 4)
        XCTAssertGreaterThanOrEqual(blockSets.count, 4)
        XCTAssertGreaterThanOrEqual(hostileEntitySets.count, 4)
        XCTAssertGreaterThanOrEqual(bossEntitySets.count, 3)
        XCTAssertGreaterThanOrEqual(tameableEntitySets.count, 4)
        XCTAssertGreaterThanOrEqual(mechanicSets.count, 3)
        XCTAssertGreaterThanOrEqual(effectEntitySets.count, 3)
        XCTAssertGreaterThanOrEqual(biomeSets.count, 3)
        XCTAssertGreaterThanOrEqual(ingotSets.count, 4)
    }

    func testExperimentsOffWelcomePromptsDoNotOfferBetaGatedMusicRecords() {
        XCTAssertFalse(ExamplePromptLibrary.all.contains { prompt in
            let text = prompt.text.lowercased()
            return text.contains("music record") || text.contains("music disc")
        })
    }

    func testCropPromptsSurfaceVisibleGrowthAndHarvesting() {
        let cropPrompts = ExamplePromptLibrary.all
            .map { $0.text.lowercased() }
            .filter { $0.contains("crop set") }
        XCTAssertGreaterThanOrEqual(cropPrompts.count, 4)
        XCTAssertGreaterThanOrEqual(cropPrompts.filter { $0.contains("grow") || $0.contains("growth") }.count, 4)
        XCTAssertGreaterThanOrEqual(cropPrompts.filter { $0.contains("harvest") || $0.contains("produce") }.count, 4)
    }

    func testSelectionReturnsTheRequestedNumberOfDistinctPrompts() {
        var generator = SeededGenerator(seed: 7)
        let selection = ExamplePromptLibrary.selection(count: 3, using: &generator)
        XCTAssertEqual(selection.count, 3)
        XCTAssertEqual(Set(selection.map(\.id)).count, 3)
    }

    func testSelectionNeverRepeatsThePromptsAlreadyOnScreen() {
        var generator = SeededGenerator(seed: 99)
        var current = ExamplePromptLibrary.selection(count: 3, using: &generator)
        for _ in 0..<40 {
            let next = ExamplePromptLibrary.selection(count: 3, excluding: current, using: &generator)
            XCTAssertTrue(Set(next.map(\.id)).isDisjoint(with: Set(current.map(\.id))))
            current = next
        }
    }

    func testSelectionIsDeterministicForAGivenGeneratorSeed() {
        var first = SeededGenerator(seed: 2026)
        var second = SeededGenerator(seed: 2026)
        XCTAssertEqual(
            ExamplePromptLibrary.selection(count: 3, using: &first).map(\.id),
            ExamplePromptLibrary.selection(count: 3, using: &second).map(\.id)
        )
    }

    func testSelectionFallsBackToTheFullLibraryWhenExclusionsLeaveTooFew() {
        var generator = SeededGenerator(seed: 1)
        let selection = ExamplePromptLibrary.selection(
            count: 3,
            excluding: ExamplePromptLibrary.all,
            using: &generator
        )
        XCTAssertEqual(selection.count, 3)
    }

    /// Derived from the profile catalog so a newly supported material immediately fails
    /// `testEverySupportedMaterialIsSuggestedAtLeastOnce` until prompts are added for it.
    private static let materialKeywords: [String] = GeneratedVanillaItemCatalog.materialSources
        .compactMap { identifier in
            identifier
                .replacingOccurrences(of: "minecraft:", with: "")
                .split(separator: "_")
                .first
                .map(String.init)
        }
        .sorted()
}

/// SplitMix64 — small, deterministic, and dependency-free.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
#endif

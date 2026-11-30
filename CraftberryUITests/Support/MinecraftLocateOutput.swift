import Foundation

/// Reads the position out of Bedrock's `/locate biome` reply. Two shapes are in use:
/// "The nearest craftberry:x is at block -1596, 63, -1537 (2353 blocks away)" (live, run
/// 46434064017) and the older "The nearest craftberry:x is at (-1234, ~, 567) (1300 blocks away)".
/// OCR varies the delimiters (parentheses, angle quotes, nothing), so only the words and integers
/// matter.
enum MinecraftLocateOutput {
    static func coordinates(in recognizedText: String) -> (x: Int, z: Int)? {
        guard let marker = recognizedText.range(of: "is at", options: .caseInsensitive) else { return nil }
        let tail = recognizedText[marker.upperBound...].prefix(160)
        // The first three comma-separated fields are x, y, z, whatever brackets OCR put around
        // them. z is the first integer in the third field, never the distance that follows it.
        let fields = tail.split(separator: ",", maxSplits: 2, omittingEmptySubsequences: false)
        guard fields.count == 3,
              let x = firstInteger(in: fields[0]),
              isYField(fields[1]),
              let z = firstInteger(in: fields[2]) else { return nil }
        return (x, z)
    }

    /// The distance in Bedrock's locate reply, e.g. "(2353 blocks away)" or "(1 block away)".
    /// OCR may wrap the distance across lines, so whitespace inside it is free.
    static func distance(in recognizedText: String) -> Int? {
        guard let match = recognizedText.range(
            of: #"[0-9]+\s*blocks?\s*away"#,
            options: [.regularExpression, .caseInsensitive]
        ) else { return nil }
        return Int(recognizedText[match].prefix { $0.isNumber })
    }

    private static func firstInteger(in field: Substring) -> Int? {
        field.range(of: #"-?[0-9]+"#, options: .regularExpression).flatMap { Int(field[$0]) }
    }

    /// Bedrock prints "~" for y in the parenthesised form; the live form prints a number.
    private static func isYField(_ field: Substring) -> Bool {
        field.contains("~") || firstInteger(in: field) != nil
    }
}

/// What the biome visit does with the newest measurement. Pure so the convergence rule has Mac
/// tests: every hop must reduce the distance, and the loop stops after `maximumHops`.
enum MinecraftBiomeVisitDecision: Equatable {
    case arrived(distance: Int)
    case hop(nextHop: Int)
    case noProgress(hop: Int, previousDistance: Int, distance: Int)
    case exhausted(hops: Int, distance: Int)
}

enum MinecraftBiomeVisit {
    static func decide(
        distance: Int,
        previousDistance: Int?,
        hopsTaken: Int,
        maximumBlocks: Int,
        maximumHops: Int
    ) -> MinecraftBiomeVisitDecision {
        if distance < maximumBlocks { return .arrived(distance: distance) }
        if let previousDistance, distance >= previousDistance {
            return .noProgress(hop: hopsTaken, previousDistance: previousDistance, distance: distance)
        }
        if hopsTaken >= maximumHops { return .exhausted(hops: hopsTaken, distance: distance) }
        return .hop(nextHop: hopsTaken + 1)
    }
}

import Foundation

/// Reads the position out of Bedrock's `/locate biome` reply. Two shapes are in use:
/// "The nearest craftberry:x is at block -1596, 63, -1537 (2353 blocks away)" (live, run
/// 46434064017) and the older "The nearest craftberry:x is at (-1234, ~, 567) (1300 blocks away)".
enum MinecraftLocateOutput {
    static func coordinates(in recognizedText: String) -> (x: Int, z: Int)? {
        guard let marker = recognizedText.range(of: "is at", options: .caseInsensitive) else { return nil }
        var tail = recognizedText[marker.upperBound...].drop(while: { $0.isWhitespace })
        // The live reply names the position with the word "block"; it is not part of the numbers.
        if tail.lowercased().hasPrefix("block") {
            tail = tail.dropFirst("block".count)
        }

        // Older reply: the coordinates are the first parenthesised group; the second is the
        // distance. A missing closing paren means OCR dropped it, so reject instead of reading
        // the distance as z.
        if tail.first == "(" {
            guard let close = tail.firstIndex(of: ")") else { return nil }
            // A missing coordinate ")" makes the distance group's ")" the first one. A valid reply
            // always follows the coordinates with the distance group, so require text after it.
            let rest = tail[tail.index(after: close)...].drop(while: { $0.isWhitespace })
            guard !rest.isEmpty else { return nil }
            let group = tail[tail.index(after: tail.startIndex)..<close]
            let numbers = group.split { !($0.isNumber || $0 == "-") }.compactMap { Int($0) }
            // Bedrock prints "~" for y in the parenthesised form; accept both shapes.
            switch numbers.count {
            case 2: return (numbers[0], numbers[1])
            case 3: return (numbers[0], numbers[2])
            default: return nil
            }
        }

        // Live reply: the first comma-separated triple before the distance's "(" is x, y, z.
        // Require all three fields so a shortened reply cannot invent a position.
        let group = tail.prefix(120).prefix(while: { $0 != "(" })
        let parts = group.split(separator: ",", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3,
              let x = Int(parts[0].trimmingCharacters(in: .whitespacesAndNewlines)),
              let z = Int(parts[2].trimmingCharacters(in: .whitespacesAndNewlines))
        else { return nil }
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

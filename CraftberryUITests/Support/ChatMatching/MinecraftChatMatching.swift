import CoreGraphics
import Foundation

/// One line of screen text as OCR read it, with its vertical position in the oriented screenshot.
///
/// Coordinates are normalized `0...1` with `0` at the top edge, so a chat line that rendered later
/// sits below (a larger `bottom` than) the lines above it.
struct MinecraftOCRLine: Equatable {
    let text: String
    let top: CGFloat
    let bottom: CGFloat

    init(text: String, top: CGFloat, bottom: CGFloat) {
        self.text = text
        self.top = top
        self.bottom = bottom
    }

    /// Vision reports bounding boxes with a bottom-left origin; convert to the top-down space a
    /// Minecraft chat log grows in.
    init(text: String, boundingBox: CGRect) {
        self.init(text: text, top: 1 - boundingBox.maxY, bottom: 1 - boundingBox.minY)
    }
}

/// One place an expected phrase was read, with the bottom edge of its last line.
struct MinecraftChatMatch: Equatable {
    let text: String
    let bottom: CGFloat
    let lineCount: Int
}

/// Decides whether an `assertText` phrase is on screen *now*, rather than left over from an
/// earlier step.
///
/// Minecraft's chat overlay keeps older lines, so matching the whole screen lets a repeated
/// message (`has 1 items that match the criteria` after a second `/clear`) pass a step whose own
/// command never produced it. Every candidate must therefore be new since the baseline OCR taken
/// immediately before the command: it either adds an occurrence of that phrase, or sits strictly
/// below the bottom of the pre-command text.
///
/// The match is also allowed to span consecutive OCR lines because Minecraft wraps a long chat
/// reply at the panel width. Live run 46124610130 showed the settled chat as
/// `Noor has 1 items that match the` / `criteria`, which is why a per-line substring check missed
/// a line that was plainly on screen.
enum MinecraftChatMatching {
    /// A wrapped chat message is at most three lines at the calibrated chat width: a `/clear`
    /// reply wraps twice and the longest `/testfor` replies wrap three times. A longer window
    /// would start joining unrelated messages.
    static let maximumWrappedLines = 3

    /// OCR jitter across two screenshots of the same pixels, as a fraction of screen height.
    static let baselineTolerance: CGFloat = 0.01

    /// The newest occurrence of any expected phrase that is new since `baseline`.
    ///
    /// `baseline` is empty when no command preceded the assertion; then every occurrence counts,
    /// which is the whole-screen behavior non-chat assertions (dialogs, tooltips) rely on.
    ///
    /// `baselineExpired` says the chat HUD has had time to clear the copy `baseline` read. Its
    /// line cannot still be on screen by then, so an identical reply that lands in the same slot
    /// is still new — run 46203583071 showed two `/testfor` replies with the same text, where the
    /// first had faded before the second arrived and the old count-and-position rules rejected
    /// the reply that was plainly on screen.
    static func newestMatch(
        for expected: [String],
        in lines: [MinecraftOCRLine],
        baseline: [MinecraftOCRLine],
        baselineExpired: Bool = false
    ) -> MinecraftChatMatch? {
        let baselineBottom = baseline.map(\.bottom).max()
        var newest: MinecraftChatMatch?

        for phrase in expected {
            let before = occurrences(of: phrase, in: baseline)
            let now = occurrences(of: phrase, in: lines)
            for occurrence in now {
                let appearedBelowCommand = baselineBottom.map {
                    occurrence.bottom > $0 + baselineTolerance
                } ?? true
                let appearedAgain = now.count > before.count
                guard appearedBelowCommand || appearedAgain || baselineExpired else { continue }
                if newest == nil || occurrence.bottom > newest!.bottom {
                    newest = occurrence
                }
            }
        }
        return newest
    }

    /// Every occurrence of `expected`, in reading order.
    ///
    /// The shortest window that matches is used, and the match must end inside the window's last
    /// line. Without both rules a phrase on one line would also be counted inside every longer
    /// window that follows it, and an unrelated line above a wrapped reply could be glued to the
    /// front of it (`Days played: 1` + the reply looked like one three-line message).
    static func occurrences(of expected: String, in lines: [MinecraftOCRLine]) -> [MinecraftChatMatch] {
        let needle = normalize(expected)
        guard !needle.isEmpty else { return [] }

        var found: [MinecraftChatMatch] = []
        for end in lines.indices {
            for length in 1...maximumWrappedLines {
                let start = end - length + 1
                guard start >= 0 else { break }

                var joined = ""
                var lastLineStart = 0
                for offset in start...end {
                    if offset == end { lastLineStart = joined.count }
                    if offset > start { joined += " " }
                    joined += normalize(lines[offset].text)
                }
                guard let range = joined.range(
                    of: needle,
                    options: [.caseInsensitive, .diacriticInsensitive]
                ) else { continue }
                let matchEnd = joined.distance(from: joined.startIndex, to: range.upperBound)
                guard matchEnd > lastLineStart else { continue }

                found.append(MinecraftChatMatch(text: joined, bottom: lines[end].bottom, lineCount: length))
                break
            }
        }
        return found
    }

    private static func normalize(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

import Foundation

/// Lays out what waxen prints: one indent, one label column, one width.
/// Colour is the only difference between a terminal and a file.
struct Page {
    static let maximumWidth = 76
    static let indent = "  "

    let style: TerminalStyle
    /// Prose wraps here.
    let width: Int
    /// The terminal's own width, or nil when the output goes to a file.
    let columns: Int?
    private(set) var lines: [String] = []

    init(color: Bool, columns: Int?) {
        style = TerminalStyle(enabled: color)
        width = min(Self.maximumWidth, max(columns ?? Self.maximumWidth, 24))
        self.columns = columns
    }

    var text: String { lines.joined(separator: "\n") + "\n" }

    mutating func blank() {
        if let last = lines.last, !last.isEmpty { lines.append("") }
    }

    mutating func headline(_ glyph: String, _ text: String) {
        marked(glyph, text, indent: "", bold: true)
    }

    mutating func item(_ glyph: String, _ text: String) {
        marked(glyph, text, indent: Self.indent, bold: false)
    }

    private mutating func marked(_ glyph: String, _ text: String, indent: String, bold: Bool) {
        let wrapped = wrap(text, width: width - indent.count - 2, indent: "")
        for (index, line) in wrapped.enumerated() {
            lines.append(indent + (index == 0 ? "\(glyph) " : Self.indent) + (bold ? style.bold(line) : line))
        }
    }

    mutating func section(_ title: String) {
        blank()
        lines.append(style.bold(title))
        lines.append("")
    }

    mutating func paragraph(_ text: String, depth: Int = 1, first: String = "", dim: Bool = false) {
        let indent = String(repeating: Self.indent, count: depth)
        let wrapped = wrap(text, width: width, indent: indent, firstPrefix: first)
        lines += dim ? wrapped.map(style.dim) : wrapped
    }

    mutating func facts(_ facts: [(label: String, value: String)], labelWidth: Int) {
        for fact in facts {
            let label = fact.label.padding(toLength: max(labelWidth, fact.label.count), withPad: " ", startingAt: 0)
            let hanging = String(repeating: " ", count: Self.indent.count + label.count + 2)
            for (index, line) in wrap(fact.value, width: width, indent: hanging).enumerated() {
                let value = line.dropFirst(hanging.count)
                lines.append(index == 0 ? "\(Self.indent)\(style.dim(label))  \(value)" : line)
            }
        }
    }

    /// Another tool's output, untouched apart from the indent. In a terminal,
    /// long lines fold at its edge so the indent survives.
    mutating func raw(_ source: String, _ output: String) {
        blank()
        lines.append(style.dim(Self.indent + printable(source)))
        let indent = Self.indent + Self.indent
        for line in output.split(whereSeparator: \.isNewline) {
            let clean = printable(String(line).replacingOccurrences(of: "\t", with: "    "))
            guard !clean.allSatisfy(\.isWhitespace) else { continue }
            guard let columns else {
                lines.append(indent + clean)
                continue
            }
            lines += chop(clean, width: max(columns - indent.count, 16)).map { indent + $0 }
        }
    }
}

struct TerminalStyle {
    let enabled: Bool

    func glyph(_ kind: VerdictKind) -> String {
        switch kind {
        case .trusted: return good
        case .cautious, .unsigned: return caution
        case .tampered, .broken: return bad
        case .unknown: return unsure
        }
    }

    func glyph(_ status: FindingStatus) -> String {
        switch status {
        case .passed: return good
        case .warning: return caution
        case .failed: return bad
        case .skipped, .unavailable, .inconclusive: return unsure
        }
    }

    func bold(_ text: String) -> String { paint(text, "1") }
    func dim(_ text: String) -> String { paint(text, "2") }

    private var good: String { paint("✓", "32") }
    private var caution: String { paint("●", "33") }
    private var bad: String { paint("✗", "31") }
    private var unsure: String { paint("?", "90") }

    private func paint(_ text: String, _ code: String) -> String {
        enabled ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text
    }
}

/// Wraps prose to a readable width so indentation survives in narrow
/// terminals. A word too long for a line of its own is cut to fit.
func wrap(_ text: String, width: Int = Page.maximumWidth, indent: String, firstPrefix: String = "") -> [String] {
    var lines: [String] = []
    var current = indent + firstPrefix
    let continuation = indent + String(repeating: " ", count: firstPrefix.count)
    let room = max(width - continuation.count, 8)
    var lineHasWord = false
    for whole in printable(text).split(separator: " ", omittingEmptySubsequences: true) {
        for word in chop(String(whole), width: room) {
            if lineHasWord && displayWidth(current) + 1 + displayWidth(word) > width {
                lines.append(current)
                current = continuation + word
            } else {
                current += (lineHasWord ? " " : "") + word
            }
            lineHasWord = true
        }
    }
    lines.append(current)
    return lines
}

func chop(_ text: String, width: Int) -> [String] {
    guard displayWidth(text) > width else { return [text] }
    var pieces: [String] = []
    var piece = ""
    var used = 0
    for character in text {
        let size = displayWidth(String(character))
        if used + size > width, !piece.isEmpty {
            pieces.append(piece)
            piece = ""
            used = 0
        }
        piece.append(character)
        used += size
    }
    if !piece.isEmpty { pieces.append(piece) }
    return pieces
}

/// Columns a terminal uses. Chinese, Japanese, Korean and emoji take two.
func displayWidth(_ text: String) -> Int {
    text.reduce(0) { total, character in
        guard let scalar = character.unicodeScalars.first?.value else { return total }
        switch scalar {
        case 0x1100...0x115F, 0x2E80...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x1F300...0x1FAFF, 0x20000...0x3FFFD:
            return total + 2
        default:
            return total + 1
        }
    }
}

/// A file name can hold anything, also codes that move the cursor or turn
/// text around. Those are shown as a mark instead of being obeyed.
func printable(_ text: String) -> String {
    var result = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
        let reversesText = (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
        if scalar.properties.generalCategory == .control || reversesText {
            result.append("\u{FFFD}")
        } else {
            result.append(scalar)
        }
    }
    return String(result)
}

/// "Checking MyApp.app…", kept to one line so it can be erased again.
public struct CheckingLine {
    public let text: String
    public let erase: String

    public init(path: String, columns: Int) {
        let name = printable(URL(fileURLWithPath: path).lastPathComponent)
        let room = max((columns > 0 ? columns : 80) - displayWidth("Checking …") - 1, 1)
        let pieces = chop(name, width: room)
        text = "Checking \(pieces.count > 1 ? pieces[0] : name)…"
        erase = "\r" + String(repeating: " ", count: displayWidth(text)) + "\r"
    }
}

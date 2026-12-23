import Foundation

public struct ReportRenderer {
    private let builder: VerdictBuilder

    public init(builder: VerdictBuilder = VerdictBuilder()) {
        self.builder = builder
    }

    /// `columns` is the terminal's width, or nil when the output goes to a file or a pipe.
    public func render(
        _ report: DiagnosticReport,
        options: CLIOptions,
        color: Bool = false,
        columns: Int? = nil
    ) throws -> String {
        let color = color && !options.noColor
        if options.json {
            return try renderJSON(report)
        }
        if options.share {
            return renderShare(report)
        }
        if options.command == .evidence {
            return renderDetails(report, color: color, columns: columns, evidenceOnly: true)
        }
        if options.details {
            return renderDetails(report, color: color, columns: columns)
        }
        return renderVerdict(report, color: color, columns: columns)
    }

    // MARK: - Verdict

    /// The default view: one answer a non-developer can act on.
    public func renderVerdict(_ report: DiagnosticReport, color: Bool = false, columns: Int? = nil) -> String {
        var page = Page(color: color, columns: columns)
        let verdict = builder.build(from: report)
        answer(verdict, on: &page, labelWidth: verdict.facts.map(\.label.count).max() ?? 0)
        if report.target.exists {
            let command = "More: waxen \(shellQuoted(printable(report.target.inputPath))) --details"
            page.blank()
            page.paragraph(displayWidth(command) + 2 <= page.width ? command : "More: add --details", dim: true)
        }
        return page.text
    }

    private func answer(_ verdict: Verdict, on page: inout Page, labelWidth: Int) {
        page.headline(page.style.glyph(verdict.kind), verdict.headline)
        page.blank()
        page.paragraph(verdict.explanation)
        if !verdict.facts.isEmpty {
            page.blank()
            page.facts(verdict.facts.map { ($0.label, $0.value) }, labelWidth: labelWidth)
        }
        if let step = verdict.userStep {
            page.blank()
            page.paragraph(step, first: "→ ")
        }
        if let fix = verdict.developerFix, verdict.kind != .trusted, verdict.kind != .unknown {
            page.blank()
            page.paragraph("If you made this \(verdict.noun): \(fix)", dim: true)
        }
    }

    // MARK: - Details

    /// The same answer, then every check behind it, then Apple's own words.
    public func renderDetails(
        _ report: DiagnosticReport,
        color: Bool = false,
        columns: Int? = nil,
        evidenceOnly: Bool = false
    ) -> String {
        var page = Page(color: color, columns: columns)
        let verdict = builder.build(from: report)
        let labelWidth = VerdictBuilder.appleLabel.count
        if !evidenceOnly {
            answer(verdict, on: &page, labelWidth: labelWidth)
            page.section("Checks")
            checks(report, shownFix: verdict.developerFix, on: &page)
        }
        for section in DetailSections(report: report, builder: builder).all(verdict: evidenceOnly ? nil : verdict) {
            page.section(section.title)
            page.facts(section.facts, labelWidth: labelWidth)
        }
        if !evidenceOnly, !report.diagnosis.limitations.isEmpty {
            page.section("Limits")
            report.diagnosis.limitations.forEach { page.paragraph($0) }
        }
        let outputs = AppleOutput.all(in: report)
        if !outputs.isEmpty {
            page.section("What Apple's tools said")
            outputs.forEach { page.raw($0.source, $0.output) }
        }
        return page.text
    }

    private func checks(_ report: DiagnosticReport, shownFix: String?, on page: inout Page) {
        // Problems first. A check that passed needs no more than its name.
        var shownFixes = Set([shownFix].compactMap { $0 })
        let order: [FindingStatus] = [.failed, .warning, .unavailable, .inconclusive, .skipped, .passed]
        // The mark is on the disk image or installer. That the app inside has none would read as a contradiction.
        let marked = report.findings.contains { $0.id == "container.quarantine" }
        let findings = report.findings.filter { !(marked && $0.id == "quarantine.absent") }
        for status in order {
            for finding in findings where finding.status == status {
                page.item(page.style.glyph(status), finding.title)
                guard status != .passed else { continue }
                page.paragraph(AppleOutput.withoutTemporaryPaths(finding.explanation, in: report), depth: 2)
                for action in finding.suggestedActions {
                    let fix = "\(action.title). \(action.detail)"
                    if shownFixes.insert(fix).inserted { page.paragraph("To fix: \(fix)", depth: 2) }
                }
                let doubt = finding.confidence == .confirmed ? "" : ", \(finding.confidence.rawValue) confidence"
                page.paragraph(finding.id + doubt, depth: 2, dim: true)
                page.blank()
            }
        }
    }

    // MARK: - Share

    /// Markdown for a GitHub issue or chat. Contains file names, never full paths.
    public func renderShare(_ report: DiagnosticReport) -> String {
        let verdict = builder.build(from: report)
        var lines: [String] = []
        lines.append("### waxen: \(verdict.headline)")
        lines.append("")
        var subject = "**\(markdownEscaped(verdict.appName))**"
        if report.container != nil {
            let containerName = URL(fileURLWithPath: report.target.inputPath).lastPathComponent
            if containerName != verdict.appName {
                subject += " (inside \(markdownEscaped(containerName)))"
            }
        }
        lines.append(subject)
        lines.append("")
        lines.append(markdownEscaped(verdict.explanation))
        lines.append("")
        lines.append("- **Verdict:** `\(verdict.kind.rawValue)`")
        for fact in verdict.facts {
            lines.append("- **\(fact.label):** \(markdownEscaped(fact.value))")
        }
        if let findingID = verdict.findingID {
            lines.append("- **Finding:** `\(findingID)`")
        }
        if let fix = verdict.developerFix, verdict.kind != .trusted {
            lines.append("")
            lines.append("**For the developer:** \(fix)")
        }
        lines.append("")
        lines.append("<sub>waxen \(report.toolVersion) · macOS \(report.environment.operatingSystem) · \(report.environment.hostArchitecture)</sub>")
        return lines.joined(separator: "\n") + "\n"
    }

    public func renderJSON(_ report: DiagnosticReport) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(JSONReport(report: report, verdict: builder.build(from: report)))
        guard let output = String(data: data, encoding: .utf8) else {
            throw RendererError.encodingFailed
        }
        return output + "\n"
    }
}

/// The report as it is, with the plain-language answer next to it.
private struct JSONReport: Encodable {
    let report: DiagnosticReport
    let verdict: Verdict

    private enum Key: CodingKey { case verdict }

    func encode(to encoder: Encoder) throws {
        try report.encode(to: encoder)
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(verdict, forKey: .verdict)
    }
}

private enum RendererError: Error {
    case encodingFailed
}

func shellQuoted(_ path: String) -> String {
    let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-~+@%"))
    if !path.isEmpty, path.unicodeScalars.allSatisfy(safe.contains) {
        return path
    }
    return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func markdownEscaped(_ text: String) -> String {
    var escaped = ""
    for character in text {
        if "\\`*_[]<>|#".contains(character) {
            escaped.append("\\")
        }
        escaped.append(character)
    }
    return escaped
}

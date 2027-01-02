#if Command
    package import Fleet

    import struct Swift.String

    extension Fleet.CI.Validation {
        package struct Readme: Sendable {
            package let family: Family?
            package let swept: Bool

            package init(family: Family?, swept: Bool = false) {
                self.family = family
                self.swept = swept
            }
        }
    }

    extension Fleet.CI.Validation.Readme {
        static func readmePath(family: Family, repository: Fleet::Fleet.Repository.Slug) -> String {
            guard family == .profile else { return "README.md" }
            return repository.name == ".github"
                ? "profile/README.md"
                : ".github/profile/README.md"
        }

        static func strippingCodeBlocks(_ text: String) -> String {
            let parts = text.split(separator: "```", omittingEmptySubsequences: false)
            var result = ""
            var isInside = false
            for part in parts {
                if !isInside { result += part }
                isInside = !isInside
            }
            if !isInside, let unclosed = parts.last { result += "```" + unclosed }
            return result
        }

        static func splitLines(_ text: String) -> [Substring] {
            let lines = text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
            return lines.last?.isEmpty == true ? lines.dropLast() : lines
        }

        static func prefix(_ text: some StringProtocol, _ limit: Int) -> String {
            var starts = 0
            var kept: [UInt8] = []
            for byte in text.utf8 {
                if byte & 0xC0 != 0x80 {
                    if starts == limit { break }
                    starts += 1
                }
                kept.append(byte)
            }
            return String(decoding: kept, as: UTF8.self)
        }

        static func citation(in text: String) -> String? {
            for part in text.split(separator: "[", omittingEmptySubsequences: false).dropFirst() {
                let identifier = part.prefix { $0 != "]" }
                if identifier.count < part.count, isRuleID(identifier) { return "[\(identifier)]" }
            }
            return nil
        }

        private static func isRuleID(_ text: Substring) -> Bool {
            let segments = text.split(separator: "-", omittingEmptySubsequences: false)
            let names = segments.dropLast()
            guard let number = segments.last, let family = names.first else { return false }
            let suffix = number.drop { $0.isASCII && $0.isNumber }
            return suffix.count < number.count && suffix.count <= 1
                && suffix.allSatisfy { $0.isASCII && $0.isLowercase }
                && names.allSatisfy { name in
                    name.first?.isNumber == false
                        && name.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
                }
                && (ruleFamilies.contains(String(family)) || ruleFamilies.contains(names.prefix(2).joined(separator: "-")))
        }

        static func status(in content: String) -> String? {
            var rest = content.drop { $0 != ">" }
            while !rest.isEmpty {
                let label = rest.dropFirst().drop { $0.isWhitespace }
                if label.hasPrefix(statusLabel) {
                    let text = label.dropFirst(statusLabel.count)
                    let value = text.prefix { $0 != "*" }
                    if !value.isEmpty, text.dropFirst(value.count).hasPrefix("**") { return value.trimmedWhitespace }
                }
                rest = rest.dropFirst().drop { $0 != ">" }
            }
            return nil
        }

        static func universal(
            _ repository: Fleet::Fleet.Repository.Slug,
            content: String
        ) -> [Fleet::Fleet.CI.Validation.Finding] {
            var findings: [Fleet.CI.Validation.Finding] = []
            let lines = splitLines(content)
            let nonblank = lines.filter {
                !$0.trimmedWhitespace.isEmpty
            }
            let stripped = strippingCodeBlocks(content)
            let h1Count = splitLines(stripped)
                .count { $0.headingLevel == 1 }
            if h1Count == 0 {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-017",
                        message: "README.md: missing H1 title (first heading must be `# `)"
                    )
                )
            } else if h1Count > 1 {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-017",
                        message: "README.md: \(h1Count) H1 headings found; exactly one required"
                    )
                )
            }
            if let first = nonblank.first, first.headingLevel != 1 {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-017",
                        message: "README.md: first non-empty line is not H1 "
                            + "(got \(Fleet::Fleet.CI.Validation.quoted(prefix(first, 80))))"
                    )
                )
            }
            if let citation = citation(in: stripped) {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-026",
                        message: "README.md: contains internal rule-ID citation \(citation) "
                            + "(forbidden in published READMEs)"
                    )
                )
            }
            return findings
        }

        static func familyE(
            _ subject: Fleet::Fleet.CI.Validation.Subject,
            content: String
        ) -> [Fleet::Fleet.CI.Validation.Finding] {
            var findings: [Fleet.CI.Validation.Finding] = []
            let repository = subject.repository.name
            let lines = splitLines(content)
            if let first = lines.first(where: { !$0.trimmedWhitespace.isEmpty }),
                first.trimmedWhitespace != "# \(repository)"
            {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: subject.repository,
                        rule: "README-161",
                        message: "README.md: first line is "
                            + Fleet::Fleet.CI.Validation.quoted(prefix(first, 80))
                            + "; it must be `# \(repository)`"
                    )
                )
            }
            for forbidden in ["## Roadmap", "## TODO", "## Changelog"]
            where content.contains(forbidden) {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: subject.repository,
                        rule: "README-016",
                        message: "README.md: contains forbidden section "
                            + Fleet::Fleet.CI.Validation.quoted(forbidden)
                    )
                )
            }
            return findings
        }

        static func familyC(
            _ repository: Fleet::Fleet.Repository.Slug,
            content: String
        ) -> [Fleet::Fleet.CI.Validation.Finding] {
            var findings: [Fleet.CI.Validation.Finding] = []
            if content.contains("## Installation") {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-137",
                        message: "README.md: process README has `## Installation` section (forbidden)"
                    )
                )
            }
            if content.hasPrefix("![") {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-137",
                        message: "README.md: process README has badges (forbidden)"
                    )
                )
            }
            if content.contains("## Quick Start") {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-137",
                        message: "README.md: process README has `## Quick Start` (forbidden)"
                    )
                )
            }
            let lineCount = splitLines(content).count
            if lineCount > 80 {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-138",
                        message: "README.md: process README is \(lineCount) lines (>80 suggests "
                            + "content should relocate per [README-138])"
                    )
                )
            }
            return findings
        }

        static func familyF(
            _ repository: Fleet::Fleet.Repository.Slug,
            content: String
        ) -> [Fleet::Fleet.CI.Validation.Finding] {
            var findings: [Fleet.CI.Validation.Finding] = []
            let extraH2 = splitLines(content).filter {
                $0.headingLevel == 2 && !$0.contains("## License")
            }
            if let first = extraH2.first {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-150",
                        message: "README.md: Family F README has extra ## sections "
                            + "(first: \(Fleet::Fleet.CI.Validation.quoted(prefix(first, 60)))); "
                            + "should be H1 + status blockquote only"
                    )
                )
            }
            if let status = status(in: content), !statusValues.contains(status) {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-151",
                        message:
                            "README.md: Family F status \(Fleet::Fleet.CI.Validation.quoted(status)) "
                            + "not in canonical set \(Fleet::Fleet.CI.Validation.list(statusValues.sorted()))"
                    )
                )
            }
            return findings
        }

        static func familyG(
            _ repository: Fleet::Fleet.Repository.Slug,
            content: String
        ) -> [Fleet::Fleet.CI.Validation.Finding] {
            guard repository.description != "\(Fleet.organization)/.github" else {
                return []
            }
            var findings: [Fleet.CI.Validation.Finding] = []
            for line in splitLines(content) where (line.headingLevel ?? 0) >= 2 {
                let heading = line.trimmedWhitespace
                guard heading != "## Start here" else { continue }
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-117",
                        message: "README.md: contains section "
                            + Fleet::Fleet.CI.Validation.quoted(heading)
                            + "; a profile's only section is `## Start here`"
                    )
                )
            }
            if content.contains("```") {
                findings.append(
                    Fleet.CI.Validation.Finding(
                        repository: repository,
                        rule: "README-117",
                        message: "README.md: contains a code block"
                    )
                )
            }
            return findings
        }
    }

    extension Fleet.CI.Validation.Readme.Family {
        package static func holding(stated: String?, offersProduct: Bool) -> Self? {
            if let stated { return Self(rawValue: stated) }
            return offersProduct ? .package : nil
        }
    }

    extension Fleet.CI.Validation.Readme {
        static let statusValues: Set<String> = [
            "Pre-implementation", "Namespace-reservation", "Unnecessary", "Archived",
        ]

        static let statusLabel = "**Status:"

        static let ruleFamilies: Set<String> = [
            "API", "ARCH", "AUDIT", "BENCH", "BLOG", "CI", "COLLAB", "CONV", "COPY", "DOC", "EXP", "FREVIEW", "GH-REPO",
            "GIT", "HANDOFF", "IDX", "IMPL", "INFRA", "INST-TEST", "LEG", "MEM", "META", "MOD", "NL-WET", "PATTERN",
            "PLAT", "PRIM", "README", "REFL", "RELEASE", "RES", "RL", "SAVE", "SEM", "SKILL", "SOC", "SUPER",
            "SWIFT-TEST", "TEST",
        ]

        package func findings(in subject: Fleet.CI.Validation.Subject) -> [Fleet.CI.Validation.Finding] {
            guard let family else {
                return [
                    Fleet.CI.Validation.Finding(
                        repository: subject.repository,
                        rule: "README-family-unset",
                        message: "rule.codes' inventory states no readme family for the repository; "
                            + "cannot apply per-family rules; `rule codes readme --help` lists the families"
                    )
                ]
            }
            if family.isExempt {
                return []
            }

            let relative = Self.readmePath(family: family, repository: subject.repository)
            let content: String?
            do {
                content = try subject.text(at: relative)
            } catch {
                return [
                    Fleet.CI.Validation.Finding(
                        repository: subject.repository,
                        rule: "README-read-failed",
                        message: "\(subject.path(relative)): could not be read"
                    )
                ]
            }
            guard let content else {
                if family == .placeholder || swept && family != .profile {
                    return []
                }
                return [
                    Fleet.CI.Validation.Finding(
                        repository: subject.repository,
                        rule: "README-presence",
                        message: "family=\(family) but README not found at expected path "
                            + relative
                    )
                ]
            }

            var findings = Self.universal(subject.repository, content: content)
            switch family {
            case .package:
                findings += Self.familyE(subject, content: content)

            case .process:
                findings += Self.familyC(subject.repository, content: content)

            case .placeholder:
                findings += Self.familyF(subject.repository, content: content)

            case .profile:
                findings += Self.familyG(subject.repository, content: content)

            case .free, .vendored:
                break
            }
            return findings
        }
    }
#endif

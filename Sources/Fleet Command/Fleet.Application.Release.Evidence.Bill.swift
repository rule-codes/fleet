#if Command
    import Fleet
    import JSON

    extension Fleet.Application.Release.Evidence {
        enum Bill {}
    }

    extension Fleet.Application.Release.Evidence.Bill {
        static func text(
            of part: Fleet.Application.Release.Evidence.Part,
            among parts: [Swift.String: Fleet.Application.Release.Evidence.Part],
            history: Fleet.Application.Release.Evidence.History
        ) throws(Fleet::Fleet.Error) -> Swift.String {
            var waiting = [part.key]
            var taken: Swift.Set<Swift.String> = [part.key]
            var relations: [(from: Swift.String, to: Swift.String)] = []
            while let key = waiting.popLast() {
                for dependency in parts[key]?.dependencies ?? [] {
                    relations.append((key, dependency))
                    if taken.insert(dependency).inserted { waiting.append(dependency) }
                }
            }
            let packages = try taken.sorted().map { key throws(Fleet::Fleet.Error) in try entry(key, parts[key]) }
            let relationships =
                [relationship("SPDXRef-DOCUMENT", "DESCRIBES", identifier(part.key))]
                + relations.sorted { ($0.from, $0.to) < ($1.from, $1.to) }.map { relationship(identifier($0.from), "DEPENDS_ON", identifier($0.to)) }
            let tool = "Tool: rule-\(Fleet.Application.Version.built.isEmpty ? "built-without-a-commit" : Fleet.Application.Version.built)"
            let document = JSON.object([
                ("spdxVersion", .string("SPDX-2.3")),
                ("dataLicense", .string("CC0-1.0")),
                ("SPDXID", .string("SPDXRef-DOCUMENT")),
                ("name", .string("\(part.name)-\(part.version)")),
                ("documentNamespace", .string("https://rule.codes/spdx/\(part.name)/\(part.version)/\(part.sha)")),
                ("creationInfo", .object([("created", .string(history.released)), ("creators", .array([.string(tool)]))])),
                ("comment", .string(comment)),
                ("packages", .array(packages)),
                ("relationships", .array(relationships)),
            ])
            return document.serialize() + "\n"
        }

        static let comment =
            "Every package the manifests name, also one that only a trait or a test takes. "
            + "A licence is what the words of the licence file say, and is not a review of the package."

        static func identifier(_ key: Swift.String) -> Swift.String {
            "SPDXRef-Package-" + Swift.String(key.map { $0.isLetter || $0.isNumber || $0 == "." ? $0 : "-" })
        }

        private static func relationship(_ from: Swift.String, _ kind: Swift.String, _ to: Swift.String) -> JSON {
            .object([("spdxElementId", .string(from)), ("relationshipType", .string(kind)), ("relatedSpdxElement", .string(to))])
        }

        private static func entry(_ key: Swift.String, _ part: Fleet.Application.Release.Evidence.Part?) throws(Fleet::Fleet.Error) -> JSON {
            let unread = Fleet.Application.Release.Evidence.License(identifier: "NOASSERTION", comment: "the list of this release does not name this package, so it was not read")
            let license = try part.map { part throws(Fleet::Fleet.Error) in try Fleet.Application.Release.Evidence.License(of: part.checkout) } ?? unread
            var members: [(Swift.String, JSON)] = [
                ("SPDXID", .string(identifier(key))),
                ("name", .string(part.map { "\($0.owner)/\($0.name)" } ?? key)),
                ("downloadLocation", .string(part.map { "git+https://github.com/\($0.owner)/\($0.name)@\($0.sha)" } ?? "NOASSERTION")),
                ("filesAnalyzed", .bool(false)),
                ("licenseConcluded", .string("NOASSERTION")),
                ("licenseDeclared", .string(license.identifier)),
                ("licenseComments", .string(license.comment)),
                ("copyrightText", .string("NOASSERTION")),
            ]
            if let version = part?.version, !version.isEmpty { members.append(("versionInfo", .string(version))) }
            return .object(members)
        }
    }
#endif

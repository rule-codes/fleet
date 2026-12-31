#if Command
    package import Fleet

    extension Fleet.Readme {
        package enum Finding: Sendable, Hashable {
            case differs
            case foreign([Swift.String])
            case handwritten([Swift.String])
            case interfaceStale
            case lost(Fleet.Readme.Kept)
            case unstated(Swift.String)
        }
    }

    extension Fleet.Readme.Finding {
        package static let own: Swift.String = "README.md holds text the generator does not write"

        package var code: Swift.String {
            switch self {
            case .differs: "README-GENERATED"
            case .foreign, .handwritten: "README-HANDWRITTEN"
            case .interfaceStale: "README-INTERFACE-STALE"
            case .lost(.start): "README-START"
            case .lost(.leftOut): "README-LEFT-OUT"
            case .lost(.notice): "README-NOTICE"
            case .unstated: "README-INDEPENDENCE"
            }
        }

        package var message: Swift.String {
            switch self {
            case .differs:
                "README.md is not the README `rule codes readme` writes; write it with the generator."

            case .foreign(let lines):
                "README.md holds text in a part that the generator writes, so --write leaves the file as it is: "
                    + "\(Self.shown(lines)). Move what must stay to a section of its own, and delete the rest; then the generator writes the README again."

            case .handwritten(let lines):
                "\(Self.own), so --write renews its licence line and leaves the rest as it is: "
                    + "\(Self.shown(lines)). Move what must stay to `## Start`, NOTICE.md, what rule.codes states as left out, the description it holds "
                    + "or the code, and delete the rest; then the generator writes the README again."

            case .interfaceStale:
                "rule.codes' interface record is of a commit with other sources, so the README is not compared with it; "
                    + "the next sweep records the interface of this one."

            case .lost(let kept):
                "README.md has no `\(kept.rawValue)` section, but an earlier version held one; \(kept.reason). "
                    + "`rule codes readme --write` puts it back word for word."

            case .unstated(let line):
                "README.md does not say in its first ten lines that the package is not affiliated with the one it is named for; "
                    + "`rule codes readme --write` adds \(Fleet.Readme.code(line)) below the title and changes no other text."
            }
        }

        package static func shown(_ lines: [Swift.String]) -> Swift.String {
            let more = lines.count > 3 ? " and \(lines.count - 3) more lines" : ""
            return lines.prefix(3).map { Fleet.Readme.code(Swift.String($0.prefix(60))) }.joined(separator: ", ") + more
        }
    }
#endif

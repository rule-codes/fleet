#if Command
    package import Cardinal
    package import File_System
    import Product_Macro
    package import Fleet
    import Standard_Library_Extensions
    package import Text

    extension Fleet.Rename {
        @Memberwise
        package struct Site: Sendable, Hashable {
            package let path: File.Path
            package let line: Text.Line.Number
            package let column: Text.Line.Column
            package let old: Swift.String
            package let new: Swift.String
            @Default(false)
            package let rewrite: Swift.Bool
        }
    }

    extension Fleet.Rename.Site {
        package static func all(in output: Swift.String) -> [Fleet.Rename.Site] {
            var seen: Swift.Set<Self> = []
            var sites: [Self] = []
            for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
                guard let site = Self(line: Self.plain(Swift.String(line))), seen.insert(site).inserted else { continue }
                sites.append(site)
            }
            return sites
        }

        private static let severities = [": warning: '", ": error: '"]

        private static let phrases = [
            "' is deprecated: renamed to '",
            "' is deprecated: replaced by '",
            "' has been renamed to '",
            "' has been replaced by '",
        ]

        private static let markers: [(Swift.String, Swift.String)] = severities.flatMap { severity in
            phrases.map { (severity, $0) }
        }

        private init?(line: Swift.String) {
            for (severity, renamed) in Self.markers {
                guard let head = Fleet.Rename.Halves(line[...], around: severity),
                    let names = Fleet.Rename.Halves(head.after, around: renamed),
                    let new = Fleet.Rename.Halves(names.after, around: "'")?.before, !new.isEmpty,
                    let (path, number, column) = Self.place(head.before)
                else { continue }
                self.init(path: path, line: number, column: column, old: Swift.String(names.before), new: Swift.String(new))
                return
            }
            let marker = "' is deprecated: rewrite: "
            guard let head = Self.severities.lazy.compactMap({ Fleet.Rename.Halves(line[...], around: $0) }).first,
                let names = Fleet.Rename.Halves(head.after, around: marker)
            else { return nil }
            let text = Fleet.Rename.Halves(names.after, around: " [#")?.before ?? names.after
            guard !text.isEmpty, let (path, number, column) = Self.place(head.before) else { return nil }
            self.init(path: path, line: number, column: column, old: Swift.String(names.before), new: Swift.String(text), rewrite: true)
        }

        private static func place(
            _ head: Swift.Substring
        ) -> (File.Path, Text.Line.Number, Text.Line.Column)? {
            let place = head.split(separator: ":", omittingEmptySubsequences: false)
            guard place.count >= 3, let column = place.last.flatMap({ Swift.UInt($0) }),
                let number = place.dropLast().last.flatMap({ Swift.UInt($0) })
            else { return nil }
            let path: File.Path
            do throws(File.Path.Error) {
                path = try File.Path(place.dropLast(2).joined(separator: ":"))
            } catch {
                return nil
            }
            return (path, Text.Line.Number(number), Text.Line.Column(_unchecked: Cardinal(column)))
        }

        private static func plain(_ line: Swift.String) -> Swift.String {
            guard line.contains("\u{1B}") else { return line }
            var result = ""
            var escaped = false
            for character in line {
                if escaped {
                    if character == "m" { escaped = false }
                    continue
                }
                if character == "\u{1B}" {
                    escaped = true
                    continue
                }
                result.append(character)
            }
            return result
        }
    }
#endif

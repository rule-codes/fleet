#if Command
    import Product_Macro
    package import Fleet
    internal import Standard_Library_Extensions

    extension Fleet.Sweep.XUnit {
        @Memberwise
        package struct Failure: Swift.Sendable, Swift.Hashable {
            package var suite: Swift.String
            package var name: Swift.String
            package var message: Swift.String
        }
    }

    extension Fleet.Sweep.XUnit {
        package static func failures(in reports: [Swift.String]) -> [Fleet.Sweep.XUnit.Failure] {
            var failures: [Failure] = []
            for report in reports {
                var current: (suite: Swift.String, name: Swift.String)?
                elements(in: report) { element, after in
                    if element.hasPrefix("<testcase") {
                        current = (plain(attribute("classname", in: element)), plain(attribute("name", in: element)))
                    } else if element.hasPrefix("<failure") || element.hasPrefix("<error"), let failed = current {
                        var message = plain(attribute("message", in: element))
                        if message.isEmpty { message = plain(after.prefix { $0 != "<" }) }
                        failures.append(.init(suite: failed.suite, name: failed.name, message: message))
                        current = nil
                    }
                }
            }
            return failures
        }

        static func plain(_ text: Swift.Substring) -> Swift.String {
            let references = [("lt;", "<"), ("gt;", ">"), ("quot;", "\""), ("apos;", "'"), ("#10;", " "), ("amp;", "&")]
            let parts = text.split(separator: "&", omittingEmptySubsequences: false)
            var plain = Swift.String(parts.prefix(1).joined())
            for part in parts.dropFirst() {
                let known = references.first { part.hasPrefix($0.0) }
                plain += known.map { $0.1 + part.dropFirst($0.0.count) } ?? "&" + part
            }
            return plain.split(whereSeparator: \.isNewline).joined(separator: " ")
        }
    }
#endif

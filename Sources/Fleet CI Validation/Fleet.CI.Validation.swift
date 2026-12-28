#if Command
    import Byte
    import File_System
    package import Fleet

    import struct Swift.String

    extension Fleet.CI {
        package enum Validation {}
    }

    extension Fleet.CI.Validation {

        internal static func text(at path: File.Path) -> Swift.String? {
            do throws(Either<File.System.Read.Full.Error, Never>) {
                return try File(path).read.full { bytes in
                    var storage = [Byte]()
                    storage.reserveCapacity(bytes.count)
                    for index in bytes.indices {
                        storage.append(bytes[index])
                    }
                    return Swift.String(decoding: storage, as: Swift.UTF8.self)
                }
            } catch {
                return nil
            }
        }

        static func quoted(_ value: String) -> String {
            var escaped = ""
            for character in value {
                switch character {
                case "\\": escaped += "\\\\"
                case "\n": escaped += "\\n"
                case "\t": escaped += "\\t"
                case "\r": escaped += "\\r"
                default: escaped.append(character)
                }
            }
            if escaped.contains("'") && !escaped.contains("\"") {
                return "\"\(escaped)\""
            }
            return "'\(String(escaped.flatMap { $0 == "'" ? "\\'" : "\($0)" }))'"
        }

        static func list(_ values: [String]) -> String {
            "[\(values.map(quoted).joined(separator: ", "))]"
        }
    }
#endif

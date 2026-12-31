#if Command
    internal import Fleet

    extension Fleet.Counted {
        package enum Standard {}
    }

    extension Fleet.Counted.Standard {
        static let common: Swift.Set<Swift.String> = [
            "Copyable", "Escapable", "Sendable", "SendableMetatype", "Equatable", "Hashable", "Codable", "Encodable",
            "Decodable", "CustomStringConvertible", "CustomDebugStringConvertible", "CustomReflectable",
        ]

        static let numeric: Swift.Set<Swift.String> = [
            "Comparable", "Numeric", "AdditiveArithmetic", "Strideable", "ExpressibleByIntegerLiteral",
            "LosslessStringConvertible", "BitwiseCopyable", "CVarArg",
        ]

        static let integer: Swift.Set<Swift.String> = ["BinaryInteger", "FixedWidthInteger"]

        static let collection: Swift.Set<Swift.String> = [
            "Sequence", "Collection", "BidirectionalCollection", "RangeReplaceableCollection",
        ]

        static let candidates: [Candidate] = [
            .init(
                spelled: "Int",
                protocols: common.union(numeric).union(integer).union(["SignedInteger", "SignedNumeric"]),
                associated: ["Magnitude": "UInt", "Stride": "Int", "IntegerLiteralType": "Int", "Words": "Int.Words"]
            ),
            .init(
                spelled: "UInt",
                protocols: common.union(numeric).union(integer).union(["UnsignedInteger"]),
                associated: ["Magnitude": "UInt", "Stride": "Int", "IntegerLiteralType": "UInt", "Words": "UInt.Words"]
            ),
            .init(
                spelled: "UInt8",
                protocols: common.union(numeric).union(integer).union(["UnsignedInteger"]),
                associated: ["Magnitude": "UInt8", "Stride": "Int", "IntegerLiteralType": "UInt8", "Words": "UInt8.Words"]
            ),
            .init(
                spelled: "Double",
                protocols: common.union(numeric).union([
                    "SignedNumeric", "FloatingPoint", "BinaryFloatingPoint", "ExpressibleByFloatLiteral",
                ]),
                associated: [
                    "Magnitude": "Double", "Stride": "Double", "Exponent": "Int", "IntegerLiteralType": "Int64",
                    "FloatLiteralType": "Double",
                ]
            ),
            .init(
                spelled: "Bool",
                protocols: common.union(["LosslessStringConvertible", "ExpressibleByBooleanLiteral", "BitwiseCopyable"]),
                associated: [:]
            ),
            .init(
                spelled: "Array<E>",
                protocols: common.union(collection).union([
                    "RandomAccessCollection", "MutableCollection", "ExpressibleByArrayLiteral",
                ]),
                associated: [
                    "Element": "E", "Index": "Int", "SubSequence": "ArraySlice<E>", "Indices": "Range<Int>",
                    "Iterator": "IndexingIterator<Array<E>>",
                ]
            ),
            .init(
                spelled: "String",
                protocols: common.union(collection).union([
                    "Comparable", "StringProtocol", "TextOutputStream", "TextOutputStreamable", "ExpressibleByStringLiteral",
                    "ExpressibleByUnicodeScalarLiteral", "ExpressibleByExtendedGraphemeClusterLiteral",
                    "ExpressibleByStringInterpolation", "LosslessStringConvertible",
                ]),
                associated: ["Element": "Character", "SubSequence": "Substring", "Index": "String.Index", "Iterator": "String.Iterator"]
            ),
            .init(
                spelled: "Set<E>",
                protocols: common.union(["Sequence", "Collection", "SetAlgebra", "ExpressibleByArrayLiteral"]),
                associated: ["Element": "E", "Index": "Set<E>.Index", "SubSequence": "Slice<Set<E>>", "Iterator": "Set<E>.Iterator"]
            ),
            .init(
                spelled: "SystemRandomNumberGenerator",
                protocols: ["Copyable", "Escapable", "Sendable", "SendableMetatype", "RandomNumberGenerator", "BitwiseCopyable"],
                associated: [:]
            ),
            .init(
                spelled: "CancellationError",
                protocols: ["Copyable", "Escapable", "Sendable", "SendableMetatype", "Error", "Equatable", "Hashable"],
                associated: [:]
            ),
            .init(
                spelled: "ContinuousClock",
                protocols: ["Copyable", "Escapable", "Sendable", "SendableMetatype", "Clock", "BitwiseCopyable"],
                associated: ["Duration": "Duration"]
            ),
            .init(
                spelled: "AsyncStream<E>",
                protocols: ["Copyable", "Escapable", "Sendable", "SendableMetatype", "AsyncSequence"],
                associated: ["Element": "E", "Failure": "Never"]
            ),
            .init(
                spelled: "Never",
                protocols: [
                    "Copyable", "Escapable", "Sendable", "SendableMetatype", "Error", "Equatable", "Hashable", "Comparable",
                    "BitwiseCopyable",
                ],
                associated: [:]
            ),
        ]

        static let lengths: [Swift.Int] = [32, 64]

        static let texts: [Swift.String: (label: Swift.String?, text: Swift.String)] = [
            "Email.Address": (nil, "a@example.com"), "IETF.RFC.6531.Mailbox": (nil, "a@example.com"),
            "IETF.RFC.3339.FullDate": (nil, "2026-01-01"), "IETF.RFC.1123.Domain": (nil, "example.com"),
            "Git.Ref.Name": (nil, "refs/heads/main"), "Git.Object.ID": (nil, "0123456789abcdef0123456789abcdef01234567"),
            "IETF.RFC.7515.Header": ("algorithm", "RS256"),
        ]

        static let empty = "Counted_Sequence"

        static let sequence = Candidate(
            spelled: empty,
            protocols: ["Copyable", "Escapable", "Sendable", "SendableMetatype", "AsyncSequence"],
            associated: [:]
        )

        static let primaries: [Swift.String: [Swift.String]] = [
            "Sequence": ["Element"], "Collection": ["Element"], "BidirectionalCollection": ["Element"],
            "RandomAccessCollection": ["Element"], "RangeReplaceableCollection": ["Element"],
            "MutableCollection": ["Element"], "SetAlgebra": ["Element"], "Clock": ["Duration"],
            "AsyncSequence": ["Element", "Failure"],
        ]

        static let protocols: Swift.Set<Swift.String> = candidates.reduce(into: []) { $0.formUnion($1.protocols) }

        static let generics: [Swift.String: Fleet.Counted.Shape] = [
            "Array": .init(parameters: ["Element"], requirements: []),
            "ContiguousArray": .init(parameters: ["Element"], requirements: []),
            "ArraySlice": .init(parameters: ["Element"], requirements: []),
            "Set": .init(parameters: ["Element"], requirements: [.init(subject: "Element", protocols: ["Hashable"])]),
            "Dictionary": .init(parameters: ["Key", "Value"], requirements: [.init(subject: "Key", protocols: ["Hashable"])]),
            "KeyValuePairs": .init(parameters: ["Key", "Value"], requirements: []),
            "Optional": .init(parameters: ["Wrapped"], requirements: []),
            "Result": .init(parameters: ["Success", "Failure"], requirements: [.init(subject: "Failure", protocols: ["Error"])]),
            "Range": .init(parameters: ["Bound"], requirements: [.init(subject: "Bound", protocols: ["Comparable"])]),
            "ClosedRange": .init(parameters: ["Bound"], requirements: [.init(subject: "Bound", protocols: ["Comparable"])]),
        ]

        static let literals: [Swift.String: Swift.String] = [
            "Int": "1", "Int8": "1", "Int16": "1", "Int32": "1", "Int64": "1", "Int128": "1",
            "UInt": "1", "UInt8": "1", "UInt16": "1", "UInt32": "1", "UInt64": "1", "UInt128": "1",
            "Double": "1.5", "Float": "1.5", "Float16": "1.5", "Float80": "1.5", "Bool": "true", "Void": "()", "()": "()",
            "String": "\"a\"", "Substring": "\"a\"", "Character": "\"a\"", "StaticString": "\"a\"", "Unicode.Scalar": "\"a\"", "UnicodeScalar": "\"a\"", "IntegerLiteralType": "1",
            "FloatLiteralType": "1.5", "CancellationError": "Swift.CancellationError()", "Hasher": "Swift.Hasher()",
            "ContinuousClock": "Swift.ContinuousClock()",
            "SystemRandomNumberGenerator": "Swift.SystemRandomNumberGenerator()",
            "Substring.UTF8View": "Swift.Substring(\"a\").utf8", "String.UTF8View": "Swift.String(\"a\").utf8",
            "[UInt8]": "[1, 2, 3]", "[Int]": "[1, 2, 3]", "[String]": "[\"a\", \"b\"]",
        ]
    }

    extension Fleet.Counted.Standard {
        static let literalProtocols: [(name: Swift.String, literal: Swift.String)] = [
            ("ExpressibleByIntegerLiteral", "1"), ("ExpressibleByFloatLiteral", "1.5"), ("ExpressibleByBooleanLiteral", "true"),
            ("ExpressibleByStringLiteral", "\"a\""), ("ExpressibleByExtendedGraphemeClusterLiteral", "\"a\""),
            ("ExpressibleByUnicodeScalarLiteral", "\"a\""), ("ExpressibleByArrayLiteral", "[]"), ("ExpressibleByDictionaryLiteral", "[:]"),
        ]

        static func literal(conforming protocols: Swift.Set<Swift.String>) -> Swift.String? {
            literalProtocols.first { protocols.contains($0.name) }?.literal
        }
    }

    extension Fleet.Counted.Standard {
        static let interface = "HTTP.Interface"

        static let answered = ["Byte", "HTTP", "HTTP_Router", "HTTP_Router_Interface"]

        static func answering(_ type: Swift.String) -> Swift.String {
            "\(type)(sending: { (_: HTTP.Router.Request) async throws(Swift.Never) -> HTTP.Router.Response in "
                + "HTTP.Router.Response(status: .ok, headers: [], content: [Byte(bitPattern: 0x7B), Byte(bitPattern: 0x7D)]) })"
        }
    }

    extension Fleet.Counted.Standard {
        static let upload = "HTTP.Body.Multipart.File"

        static let uploaded = ["Byte", "HTTP", "HTTP_Router", "HTTP_Router_Multipart"]

        static func uploading(_ type: Swift.String) -> Swift.String {
            "\(type)(name: \"a\", content: [Byte(bitPattern: 0x61)])"
        }
    }

    extension Fleet.Counted.Standard {
        static let atoms: [Swift.String: Swift.String] = [
            "Cardinal": "1", "Ordinal": "1", "Rational": "1", "ASCII.Code": "65",
        ]

        package static func atom(_ type: Swift.String) -> Swift.String? {
            let plain = Fleet.Counted.unqualified(type)
            if plain == "Byte" { return "\(type)(bitPattern: 1)" }
            if let literal = atoms[plain] { return literal }
            guard plain.hasPrefix("Tagged<"), plain.hasSuffix(">"),
                let arguments = Fleet.Counted.parts(Swift.String(plain.dropFirst("Tagged<".count).dropLast())),
                arguments.count == 2
            else { return nil }
            let underlying = Swift.String(arguments[1].drop { $0.isWhitespace })
            if let literal = literals[underlying] { return literal.contains("(") ? nil : literal }
            return atoms[underlying]
        }
    }
#endif

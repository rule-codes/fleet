#if Command && !os(Windows)
    import File_System
    import Guidance
    import JSON
    import Kernel
    import Path
    import Fleet
    @testable import Fleet_Delivery
    import Fleet_Hook
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Time

    extension Fleet.Delivery {
        struct Fixture {
            let scratch: Fleet.Shell.Scratch

            init() throws { scratch = try Fleet.Shell.Scratch() }
        }
    }

    extension Fleet.Delivery.Fixture {
        static let long = Swift.String(repeating: "Give the data work to the database. ", count: 4)

        static let unknown = """
            [{"id":"rule-codes-architecture/R11","classes":["statute","statuteComposition"]},\
            {"id":"rule-codes-architecture/LG1-LG3","classes":["application"]},\
            {"id":"rule-codes-forks","classes":["fork"]},{"id":"rule-codes-forks/F1-F14","classes":["fork"]}]
            """

        static func served(_ texts: [Swift.String: Swift.String], unknown: Swift.String? = nil) -> Swift.String {
            let parts = texts.sorted { $0.key < $1.key }.map { id, text in
                "{\"id\":\(JSON.string(id).serialize()),\"text\":\(JSON.string(text).serialize()),\"facts\":[\"target ending in SQL\"]}"
            }
            let unjudged = unknown.map { ",\"unknown\":\($0)" } ?? ""
            return "{\"release\":\"host 1\",\"parts\":[\(parts.joined(separator: ","))],\"past\":0\(unjudged)}"
        }

        static let guide = "How to write typed SQL: the guide that stands before the judgements of the text."
        static let data = "[S1]: Whatever SQL can do, SQL does, in the statement itself and never in Swift."

        static func table(_ parts: [JSON], named: [(Swift.String, Swift.String)] = [], past: Swift.Int = 0) -> Swift.String {
            let named = named.map { JSON.object([("id", .string($0.0)), ("text", .string($0.1))]) }
            return "{\"release\":\"host 1\",\"parts\":\(JSON.array(parts).serialize()),\"named\":\(JSON.array(named).serialize()),\"past\":\(past)}"
        }

        static func part(
            _ id: Swift.String,
            _ text: Swift.String,
            guide: Swift.String? = nil,
            home: Swift.Bool = true,
            words: [Swift.String] = [],
            names: [Swift.String] = []
        ) -> JSON {
            .object([
                ("id", .string(id)), ("text", .string(text)), ("facts", .array([])), ("guide", .string(guide ?? id)), ("home", .bool(home)),
                ("words", .array(words.map { .string($0) })), ("names", .array(names.map { .string($0) })),
            ])
        }

        func writes(_ text: Swift.String, to path: Swift.String = "Sources/Shop/A.swift", tool: Swift.String = "Write") -> Fleet.Hook.Call {
            let stated: (Swift.String, JSON) =
                switch tool {
                case "Edit": ("new_string", .string(text))
                case "MultiEdit": ("edits", .array([.object([("old_string", .string("a")), ("new_string", .string(text))])]))
                default: ("content", .string(text))
                }
            return .init(
                session: "s",
                agent: nil,
                event: "PreToolUse",
                tool: tool,
                input: .object([("file_path", .string(scratch.package + "/" + path)), stated]),
                folder: scratch.shop
            )
        }

        static func version(_ text: Swift.String) -> Swift.String { Guidance.Fitting(id: "", text: text, facts: []).version }

        static func held(_ answer: Fleet.Hook.Answer?) -> Swift.String? {
            guard case .denied(let text)? = answer else { return nil }
            return text
        }

        var root: Swift.String { scratch.root.path.description + "/store" }

        func hook(
            root: Swift.String? = nil,
            now: @escaping () -> Time.Instant = Time.Instant.realtime,
            ask: @escaping (Swift.String) -> Swift.String?
        ) -> Fleet.Delivery.Hook {
            .init(store: .init(root: root ?? self.root, now: now), home: scratch.home) { query, _ in ask(query) }
        }

        func write(_ event: Swift.String = "PreToolUse", agent: Swift.String? = nil, target: Swift.String = "Shop SQL") -> Fleet.Hook.Call {
            call(event, tool: "Write", agent: agent, input: ("file_path", scratch.package + "/Sources/\(target)/New.swift"))
        }

        func bash(_ command: Swift.String, in folder: File.Directory? = nil) -> Fleet.Hook.Call {
            call("PreToolUse", tool: "Bash", agent: nil, input: ("command", command), folder: folder)
        }

        func four() throws -> Fleet.Hook.Call {
            let names = ["A", "B", "C", "D"]
            for name in names { try scratch.make("shop/\(name)/Package.swift", "") }
            return bash(names.map { "echo x > \($0)/Sources/\($0)/New.swift" }.joined(separator: "; "))
        }

        private func call(
            _ event: Swift.String,
            tool: Swift.String,
            agent: Swift.String?,
            input: (Swift.String, Swift.String),
            folder: File.Directory? = nil
        ) -> Fleet.Hook.Call {
            .init(
                session: "s",
                agent: agent,
                event: event,
                tool: tool,
                input: .object([(input.0, JSON.string(input.1))]),
                folder: folder ?? scratch.shop
            )
        }
    }
#endif

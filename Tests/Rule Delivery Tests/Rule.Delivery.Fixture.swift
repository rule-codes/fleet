#if Command && !os(Windows)
    import File_System
    import Guidance
    import JSON
    import Kernel
    import Path
    import Rule
    @testable import Rule_Delivery
    import Rule_Hook
    import Rule_Shell
    import Rule_Shell_Test_Support
    import Time

    extension Rule.Delivery {
        struct Fixture {
            let scratch: Rule.Shell.Scratch

            init() throws { scratch = try Rule.Shell.Scratch() }
        }
    }

    extension Rule.Delivery.Fixture {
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

        static func version(_ text: Swift.String) -> Swift.String { Guidance.Fitting(id: "", text: text, facts: []).version }

        static func held(_ answer: Rule.Hook.Answer?) -> Swift.String? {
            guard case .denied(let text)? = answer else { return nil }
            return text
        }

        var root: Swift.String { scratch.root.path.description + "/store" }

        func hook(
            root: Swift.String? = nil,
            now: @escaping () -> Time.Instant = Time.Instant.realtime,
            ask: @escaping (Swift.String) -> Swift.String?
        ) -> Rule.Delivery.Hook {
            .init(store: .init(root: root ?? self.root, now: now), home: scratch.home) { query, _ in ask(query) }
        }

        func write(_ event: Swift.String = "PreToolUse", agent: Swift.String? = nil, target: Swift.String = "Shop SQL") -> Rule.Hook.Call {
            call(event, tool: "Write", agent: agent, input: ("file_path", scratch.package + "/Sources/\(target)/New.swift"))
        }

        func bash(_ command: Swift.String, in folder: Swift.String? = nil) -> Rule.Hook.Call {
            call("PreToolUse", tool: "Bash", agent: nil, input: ("command", command), folder: folder)
        }

        func four() throws -> Rule.Hook.Call {
            let names = ["A", "B", "C", "D"]
            for name in names { try scratch.make("shop/\(name)/Package.swift", "") }
            return bash(names.map { "echo x > \($0)/Sources/\($0)/New.swift" }.joined(separator: "; "))
        }

        private func call(
            _ event: Swift.String,
            tool: Swift.String,
            agent: Swift.String?,
            input: (Swift.String, Swift.String),
            folder: Swift.String? = nil
        ) -> Rule.Hook.Call {
            .init(
                session: "s",
                agent: agent,
                event: event,
                tool: tool,
                input: .object([(input.0, JSON.string(input.1))]),
                folder: folder ?? scratch.package
            )
        }
    }
#endif

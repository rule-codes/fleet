#if Command
    internal import Source
    package import Source_Swift

    extension Source.Swift.Plan.Refusal {
        package static let byHand = "its call is counted by hand, so no growth is measured"
        package static let unprinted = "its call printed no count"
        package static let refused = "the compiler refused its call"
        package static let stopped = "its call stopped the run"
        package static let timedOut = "its call timed out"
        package static let threw = "no value to call it with: the one built for it threw"
        package static let silent = "its hand-written call printed no count"
        package static let unbuilt = "its hand-written file does not compile"
        package static let unlinked = "its dynamic library does not build: SwiftPM gives a package it links there a module name with a space"
        package static let unbound = "its owner is generic in a way the tool cannot read, so no type fills a generic parameter of its call"
    }

    extension Source.Swift.Plan.Refusal {
        package static func refused(growth message: Swift.String?) -> Swift.String {
            "the compiler refused its call with a collection or string of \(Source.Swift.Plan.Growth.size) elements" + (message.map { ": \($0)" } ?? "")
        }
    }

    extension Source.Swift.Plan.Refusal {
        package static func reason(refused message: Swift.String?) -> Swift.String {
            guard let message, message.hasPrefix("generic parameter '"), message.hasSuffix("' could not be inferred") else { return refused }
            return unbound
        }
    }
#endif

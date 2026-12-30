#if Command
    package import Fleet

    extension Fleet.Standard {
        package enum Finding: Hashable {
            case empty(Swift.String)
            case handmade(Swift.String)
            case open(Clause)
            case unknown(Clause.ID)
            case repeated(Clause.ID)
            case codeless(Clause.ID)
            case testless(Clause.ID)
            case unreached(Clause.ID)
            case undeclared(Swift.String, clause: Clause.ID)
            case untested(Swift.String, clause: Clause.ID)
            case ambiguous(Swift.String, clause: Clause.ID)
            case unpassed(Swift.String, clause: Clause.ID)
            case unrun(Swift.String, clause: Clause.ID)
            case unreasoned(Clause.ID, reason: Swift.String)
            case unexplained(Clause.ID, reason: Reason)
            case closed(Clause.ID, issue: Swift.String)
        }
    }

    extension Fleet.Standard.Finding: Swift.CustomStringConvertible {
        package var description: Swift.String {
            switch self {
            case .empty(let document): "the list of \(document) holds no clause, so nothing is shown: write one by hand under \"list\""
            case .handmade(let document): "the list of \(document) is read from the document itself: delete \"list\""
            case .open(let clause): "\(clause.id) (\(clause.title)): neither shown nor left out"
            case .unknown(let id): "\(id): the document has no such clause"
            case .repeated(let id): "\(id): stated more than once"
            case .codeless(let id): "\(id): shown without code"
            case .testless(let id): "\(id): shown without a test"
            case .unreached(let id): "\(id): its tests run no public code of the package"
            case .undeclared(let code, let id): "\(id): no public type, function, computed property or case \(code)"
            case .untested(let test, let id): "\(id): no test \"\(test)\""
            case .ambiguous(let test, let id): "\(id): more than one test \"\(test)\"; write its suite and a slash before it"
            case .unpassed(let test, let id): "\(id): the test \"\(test)\" did not pass"
            case .unrun(let code, let id): "\(id): its tests do not run \(code)"

            case .unreasoned(let id, let reason):
                "\(id): \(reason.isEmpty ? "left out without a reason" : "\"\(reason)\" is no reason"); the reasons are "
                    + Fleet.Standard.Reason.allCases.map { "\"\($0.spelled)\"" }.joined(separator: ", ")

            case .unexplained(let id, .later): "\(id): \"not done yet\" needs \"issue\", such as \"rule-codes/Issues#303\""
            case .unexplained(let id, let reason): "\(id): \"\(reason.spelled)\" needs \"\(reason.asks)\""
            case .closed(let id, let issue): "\(id): \"not done yet\", but \(issue) is closed"
            }
        }
    }
#endif

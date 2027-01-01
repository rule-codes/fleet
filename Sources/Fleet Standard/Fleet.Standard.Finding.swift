#if Command
    package import Fleet

    extension Fleet.Standard {
        package enum Finding: Hashable {
            case empty(Document)
            case open(Clause)
            case unknown(Clause.ID)
            case repeated(Clause.ID)
            case unreached(Clause.ID)
            case unpassed(Swift.String, clause: Clause.ID)
            case unreasoned(Clause.ID, reason: Swift.String)
            case unexplained(Clause.ID, reason: Reason)
            case closed(Clause.ID, issue: Swift.String)
            case idle(Clause.ID)
        }
    }

    extension Fleet.Standard.Finding: Swift.CustomStringConvertible {
        package var description: Swift.String {
            switch self {
            case .empty(let document): "no clause is read from the text of \(document), so nothing is shown"
            case .open(let clause): "\(clause.id) (\(clause.title)): neither shown nor left out"
            case .unknown(let id): "\(id): the document has no such \(id.isChapter ? "chapter" : "clause")"
            case .repeated(let id): "\(id): stated more than once"
            case .unreached(let id): "\(id): its tests run no public code of the package"
            case .unpassed(let test, let id): "\(id): the test \"\(test)\" did not pass"

            case .unreasoned(let id, let reason):
                "\(id): \(reason.isEmpty ? "left out without a reason" : "\"\(reason)\" is no reason"); the reasons are "
                    + Fleet.Standard.Reason.allCases.filter { $0.fits(id) }.map { "\"\($0.spelled)\"" }.joined(separator: ", ")

            case .unexplained(let id, .later): "\(id): \"not done yet\" needs its open issue as the detail, such as \"rule-codes/Issues#303\""
            case .unexplained(let id, let reason): "\(id): \"\(reason.spelled)\" needs a detail"
            case .closed(let id, let issue): "\(id): \"not done yet\", but \(issue) is closed"
            case .idle(let id): "\(id): nothing in it is left out, because each clause of it is stated by itself or by a chapter within it"
            }
        }
    }
#endif

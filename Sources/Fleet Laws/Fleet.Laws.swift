#if Command
    internal import Source
    internal import Source_Swift
    package import Git
    package import Fleet

    extension Fleet {
        // UNFROZEN: the laws record is still being designed and will gain fields.
        package struct Laws: Sendable, Hashable {
            package let functions: [Function]
            package let protocols: [Subject]
            package let unjudged: [Subject]

            package init(functions: [Function] = [], protocols: [Subject] = [], unjudged: [Subject] = []) {
                self.functions = functions
                self.protocols = protocols
                self.unjudged = unjudged
            }
        }
    }

    extension Fleet.Laws {
        package typealias Source = (file: Git.Path, text: Swift.String)

        package init(supports: [Source], libraries: [Source] = [], dependencies: [Source] = []) {
            let supporting = supports.map { Visitor.read($0, isSupport: true) }
            var types = Source::Source.Swift.Types()
            for source in supports + libraries { types.merge(Source::Source.Swift.types(in: source.text)) }
            let names = Names(
                supporting + libraries.map { Visitor.read($0, isSupport: false) },
                dependencies: dependencies.filter { $0.text.contains("typealias") }.map { Visitor.read($0, isSupport: false) },
                types: types
            )
            let functions = supporting.flatMap(\.functions).map { found in
                var function = found.function
                function.protocols = names.protocols(of: found).sorted()
                return function
            }
            let subjects = names.subjects
            func sorted(testable: Swift.Bool) -> [Subject] {
                subjects.filter { $0.isTestable == testable }.map(\.subject).sorted { ($0.name, $0.file) < ($1.name, $1.file) }
            }
            self.init(
                functions: functions.sorted { ($0.name, $0.file, $0.line) < ($1.name, $1.file, $1.line) },
                protocols: sorted(testable: true),
                unjudged: sorted(testable: false)
            )
        }

        package var names: [Swift.String] { Swift.Set(functions.map(\.name)).sorted() }

        package func laws(of subject: Subject) -> [Function] {
            functions.filter { $0.protocols.contains(subject.name) }
        }
    }
#endif

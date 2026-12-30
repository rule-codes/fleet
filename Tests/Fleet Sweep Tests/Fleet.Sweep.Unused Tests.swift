#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Unused Tests` {
        let sha = Git.Object.ID(rawValue: "000000000000000000000000000000000000000a")

        @Test func `the dependents are the repositories of the graph that name the repository, sorted`() {
            let graph: [Fleet.Composition.Plan.Node] = [
                .init(name: "a", kind: nil, files: 1, dependencies: []),
                .init(name: "c", kind: nil, files: 1, dependencies: ["a", "b"]),
                .init(name: "b", kind: nil, files: 1, dependencies: ["a"]),
                .init(name: "d", kind: nil, files: 1, dependencies: ["b"]),
            ]
            #expect(Fleet.Sweep.Unused.dependents(of: "a", in: graph) == ["b", "c"])
            #expect(Fleet.Sweep.Unused.dependents(of: "d", in: graph).isEmpty)
        }

        @Test func `the line counts the unused names from the package line`() {
            let output = """
                {"module":"A","symbol":"A.f()","kind":"method","word":"f","state":"unused","dependents":[]}
                {"package":"a","dependents":["b","c"],"symbols":4,"unused symbols":1,"names":3,"unused names":1}
                """
            let line = Fleet.Sweep.Unused.line(name: "a", sha: sha, status: 0, output: output, error: "")
            #expect(String(line["state"]) == "green")
            #expect(String(line["detail"]) == "1 of 3 public names used by none of 2 dependents")
            #expect(Int(line["unused names"]) == 1)
            let short = Fleet.Sweep.Unused.line(name: "a", sha: sha, status: 0, output: output, error: "", missing: 2)
            #expect(String(short["detail"]) == "1 of 3 public names used by none of 2 dependents; 2 dependents not fetched")
        }

        @Test func `a run that printed no package line is notrun with its first error`() {
            let line = Fleet.Sweep.Unused.line(name: "a", sha: sha, status: 2, output: "", error: "\nrule codes unused: Package.swift names no package\n")
            #expect(String(line["state"]) == "notrun")
            #expect(String(line["detail"]) == "rule codes unused: Package.swift names no package")
            let silent = Fleet.Sweep.Unused.line(name: "a", sha: sha, status: 0, output: "{\"module\":\"A\"}", error: "")
            #expect(String(silent["detail"]) == "rule codes unused --json ended with 0")
        }
    }

    extension `Fleet.Sweep.Unused Tests` {
        @Test func `the last whole package line counts, with nothing it leaves out`() {
            let output = #"{"package":"a","names":2}"# + "\n{\"package\":\"a\"}\n{broken"
            let line = Fleet.Sweep.Unused.line(name: "a", sha: nil, status: 0, output: output, error: "")
            #expect(String(line["detail"]) == "0 of 2 public names used by none of 0 dependents")
            #expect(String(line["sha"]).isEmpty)
            #expect(String(Fleet.Sweep.Unused.notrun(name: "a", sha: nil, detail: "b")["sha"]).isEmpty)
            #expect(String(Fleet.Sweep.Unused.notrun(name: "a", sha: sha, detail: "b")["sha"]) == sha?.description)
        }

        @Test func `a line names its owner or its owners once, and a value that is no object stays`() throws {
            let line = try JSON.parse(#"{"name":"a","owner":"x","owners":{"z":"y"}}"#)
            #expect(line.owned(by: "o").serialize() == #"{"name":"a","owners":{"z":"y"},"owner":"o"}"#)
            #expect(line.owned(by: ["b": "2", "a": "1"]).serialize() == #"{"name":"a","owners":{"a":"1","b":"2"}}"#)
            #expect(JSON.string("a").owned(by: "o").serialize() == #""a""#)
            #expect(JSON.string("a").owned(by: ["a": "1"]).serialize() == #""a""#)
        }
    }
#endif

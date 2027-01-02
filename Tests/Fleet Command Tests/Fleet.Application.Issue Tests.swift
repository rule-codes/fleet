#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Issue {
        @Suite(.instance, .hang) struct Test {
            typealias Issue = Fleet.Application.Issue

            @Test
            func `an issue is named as owner, name and number, wherever it stands in a text`() {
                #expect(Issue.named(in: "see (rule-codes/Issues#303), o/n.x#7: done") == [.init(repository: "rule-codes/Issues", number: "303"), .init(repository: "o/n.x", number: "7")])
                #expect(Issue.named(in: "o/n#7th") == [.init(repository: "o/n", number: "7")])
                for text in ["#7", "n#7", "/n#7", "o/#7", "o/n/x#7", "o/n#x", "o/n#7#8", "o/n"] { #expect(Issue.named(in: text).isEmpty, "\(text)") }
                #expect(
                    Issue.linked(in: "https://github.com/o/n.x/issues/12#a, https://github.com/o/n/pull/3 and github.com/o_p/n-q/issues/7/x")
                        == [.init(repository: "o/n.x", number: "12"), .init(repository: "o_p/n-q", number: "7")]
                )
                for text in ["github.com/o/n/issues/", "github.com/o/n/issues/x1", "github.com//n/issues/1", "github.com/o/n x/issues/1", "github.com/o/\u{e9}/issues/1", "o/n/issues/1"] {
                    #expect(Issue.linked(in: text).isEmpty, "\(text)")
                }
            }

            @Test
            func `an answer states whether an issue is open, and only one that is not there is closed without it`() {
                #expect(Issue.state(answer: #"{"state": "open"}"#, said: "") == .open)
                #expect(Issue.state(answer: #"{"state": "other"}"#, said: "") == .unread)
                #expect(Issue.state(answer: "no JSON", said: "") == .unread)
                #expect(Issue.state(answer: nil, said: "The requested URL returned error: 404") == .closed)
                #expect(Issue.state(answer: nil, said: "The requested URL returned error: 500") == .unread)
            }

            @Test
            func `the state is asked of gh, and of GitHub without a sign-in where gh does not say it`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("gh", "case \"$*\" in *o/kept/*) echo closed;; *o/odd/*) echo what;; *) echo open; exit 1;; esac")
                try stage.tool("curl", "case \"$*\" in *o/odd/*) echo '{\"state\": \"open\"}';; *) echo '{\"state\": \"closed\"}';; esac")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        #expect(await Issue.state(of: .init(repository: "o/kept", number: "1")) == .closed)
                        #expect(await Issue.state(of: .init(repository: "o/odd", number: "2")) == .open)
                        #expect(await Issue.state(of: .init(repository: "o/refused", number: "3")) == .closed)
                        #expect(await Issue.state(of: .init(repository: "a\0b", number: "4")) == .unread)
                    }
                }
                let calls = try stage.calls
                #expect(calls.first == "gh api repos/o/kept/issues/1 --jq .state")
                #expect(calls.last?.hasSuffix(" https://api.github.com/repos/o/refused/issues/3") == true)
                #expect(calls.count == 5)
            }
        }
    }
#endif

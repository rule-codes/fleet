#if Command && !os(Windows)
    import Rule
    @testable import Rule_Delivery
    import Testing

    extension Rule.Delivery.Host {
        @Suite struct Test {
            @Test func `the address is the one stated, else that of rule.codes`() {
                #expect(Rule.Delivery.Host.address(stated: "http://localhost") == "http://localhost")
                #expect([nil, ""].map(Rule.Delivery.Host.address) == .init(repeating: "https://rule.codes/guidance.json", count: 2))
            }

            @Test(.timeLimit(.minutes(1)))
            func `the host is asked with its address and the time in thousandths`() {
                let asked = Rule.Delivery.Host.ask("http://localhost?a=1", within: .milliseconds(20_050), by: "/bin/echo")
                #expect(asked == "--silent --fail --location --max-time 20.050 http://localhost?a=1\n")
            }

            @Test(.timeLimit(.minutes(1)), arguments: ["/usr/bin/false", "/nowhere/curl"])
            func `a program that fails or is not there gives no answer`(program: Swift.String) {
                #expect(Rule.Delivery.Host.ask("http://localhost", within: .seconds(20), by: program) == nil)
            }

            @Test func `the longest time is no fault`() {
                #expect(Rule.Delivery.Host.ask("http://localhost", within: .init(secondsComponent: .max, attosecondsComponent: 0), by: "/nowhere/curl") == nil)
            }
        }
    }
#endif

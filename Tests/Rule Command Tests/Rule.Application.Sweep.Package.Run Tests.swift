#if Command
    import Process
    import Rule
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Sweep.Package.Run {
        @Suite struct Test {
            static let warning = "warning: '--build-system native' has been deprecated and will be removed in a future release"

            @Test
            func `a log without an error line gives its last lines, not the build system's warning`() {
                let log = "Compiling A\r\nBuild complete\r\n\r\n\(Self.warning)\r\n"
                #expect(Rule.Application.Sweep.Package.Run.firstError(in: log) == nil)
                #expect(Rule.Application.Sweep.Package.Run.last(in: log) == "Build complete")
                let ending = Rule.Application.Sweep.Package.Run.ending(of: "test", with: .exited(code: 1), in: log)
                #expect(ending.hasSuffix("the last lines:\nCompiling A\nBuild complete"))
                #expect(!ending.contains("deprecated"))
            }

            @Test
            func `a fatal error is the first error`() {
                let log = "\(Self.warning)\nLINK : fatal error LNK1181: cannot open input file 'z.lib'\n"
                #expect(Rule.Application.Sweep.Package.Run.firstError(in: log) == "LINK : fatal error LNK1181: cannot open input file 'z.lib'")
            }

            @Test
            func `a log that holds only the warning says that the step wrote nothing`() {
                let ending = Rule.Application.Sweep.Package.Run.ending(of: "build", with: .exited(code: 1), in: Self.warning)
                #expect(ending.hasSuffix(" and wrote nothing"))
            }
        }
    }
#endif

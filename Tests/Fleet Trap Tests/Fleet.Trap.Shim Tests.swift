#if Command
    import Fleet
    import Fleet_Trap
    import Testing

    @Suite struct `Fleet.Trap.Shim Tests` {
        static func total(_ line: Swift.String) -> Swift.Set<Swift.String> { Fleet.Trap.Shim.total(in: [(name: "M", text: line)]) }

        @Test func `a function takes every value only where it takes and gives plain numbers`() {
            #expect(Self.total("static inline double low(double x) { return __builtin_sin(x); }") == ["c:M@F@low"])
            #expect(Self.total("static inline long double low(long double x) { return __builtin_sinl(x); }") == ["c:M@F@low"])
            for line in [
                "(double x) { return __builtin_sin(x); }",
                "low(double x) { return __builtin_sin(x); }",
                "static inline int low(double x) { return __builtin_sin(x); }",
                "static inline double low(int x) { return __builtin_sin(x); }",
                "static inline double low(short double x) { return __builtin_sin(x); }",
                "static inline double low(x) { return __builtin_sin(x); }",
                "static inline double low(double *x) { return __builtin_sin(x); }",
                "static inline double low(double x) * { return __builtin_sin(x); }",
                "static inline double low(double x) { return __builtin_sin(y); }",
                "static inline double low(double x) { return other(x); }",
            ] {
                #expect(Self.total(line).isEmpty, "\(line)")
            }
        }

        @Test func `a function written twice takes every value only where both do`() {
            let good = "static inline double low(double x) { return __builtin_sin(x); }"
            #expect(Self.total("\(good)\n\(good)") == ["c:M@F@low"])
            #expect(Self.total("\(good)\nstatic inline double low(double x) { return other(x); }").isEmpty)
        }

        @Test func `a function over several lines takes every value only where its whole body hands them on`() {
            let head = "#define LOW static inline\nextern \"C\" {\n"
            #expect(Self.total("\(head)LOW double low(double x) {\n    return __builtin_sin(x);\n}\n}") == ["c:M@F@low"])
            for body in [
                "{\n    *(int *)0 = 1;\n    return __builtin_sin(x);\n}", "{\n    return __builtin_sin(x) + other(x);\n}", "{\n    if (x) { other(x); }\n    { return __builtin_sin(x); }\n}",
                "{\n#if A\n    return other(x);\n#else\n    return __builtin_sin(x);\n#endif\n}", "{\n    return __builtin_sin(x);\n",
            ] {
                #expect(Self.total("\(head)LOW double low(double x) \(body)").isEmpty, "\(body)")
            }
        }
    }
#endif

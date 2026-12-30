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
    }
#endif

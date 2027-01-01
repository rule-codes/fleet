#if Command && os(Linux)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Secrets.building Tests` {
        static let shim = """
            #include <valgrind/memcheck.h>
            static inline __attribute__((always_inline)) void mark(void *bytes, unsigned long count) {
                (void)VALGRIND_MAKE_MEM_UNDEFINED(bytes, count); (void)VALGRIND_CHECK_MEM_IS_DEFINED(bytes, count);
                __asm__ volatile("" : : "r"(bytes) : "memory");
            }
            static inline __attribute__((always_inline)) void release(void *bytes, unsigned long count) {
                (void)VALGRIND_CHECK_MEM_IS_DEFINED(bytes, count); (void)VALGRIND_MAKE_MEM_DEFINED(bytes, count);
                __asm__ volatile("" : : "r"(bytes) : "memory");
            }

            """

        static let source = """
            #include "../CPU Shims/include/secret.h"
            volatile int sink;
            static const int table[256] = {1};
            __attribute__((noinline)) int branching(int key) {
                mark(&key, sizeof key);
                if (key & 1) sink = 1;
                release(&key, sizeof key);
                return key;
            }
            __attribute__((noinline)) int looking(int key) {
                mark(&key, sizeof key);
                int found = table[key & 255];
                release(&found, sizeof found);
                return found;
            }
            __attribute__((noinline)) int steady(int key, int count) {
                mark(&key, sizeof key);
                for (int turn = 0; turn < count; turn++) key = key * 3 + 1;
                release(&key, sizeof key);
                return key;
            }
            __attribute__((noinline)) int copied(int key) {
                int copy = key;
                mark(&copy, sizeof copy);
                if (key & 1) sink = 1;
                return key;
            }

            """

        static func build(_ calls: Swift.String, in stage: Fleet.Application.Stage) async throws {
            try stage.write("// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"Kit\", targets: [.target(name: \"Kit\")])\n", to: "kit/Package.swift")
            try stage.write(shim, to: "kit/Sources/CPU Shims/include/secret.h")
            try stage.write(source, to: "kit/Sources/Kit/kit.c")
            try stage.write(
                "int branching(int); int looking(int); int steady(int, int); int copied(int);\nint main(int count, char **words) { \(calls) return 0; }\n",
                to: "kit/Tests/Kit Tests/main.c"
            )
            let products = "\(stage.root)/kit/.build/out/Products/Release"
            let objects = "\(stage.root)/kit/.build/out/Intermediates.noindex/Kit.build/Release/Objects"
            try Fleet.Application.Compose.make(products)
            try Fleet.Application.Compose.make(objects)
            let kit = "\(stage.root)/kit"
            for words in [
                ["clang", "-c", "-O1", "-gdwarf-4", "\(kit)/Sources/Kit/kit.c", "-o", "\(objects)/kit.o"],
                ["clang", "-O1", "-gdwarf-4", "\(kit)/Tests/Kit Tests/main.c", "\(objects)/kit.o", "-o", "\(products)/Kit Tests-test-runner"],
            ] {
                let ran = try await Fleet.Application.Sweep.Lint.run(words)
                try #require(ran.code == 0, "\(ran.err)")
            }
        }

        @Test(.hang)
        func `code that branches on a secret or looks it up in a table fails, at its line`() async throws {
            let stage = try Fleet.Application.Stage()
            try await Self.build("branching(count); looking(count);", in: stage)
            let ran = try await stage.run("secrets", "--run", exit: 1, in: "kit")
            #expect(ran.out.hasPrefix("kit (Release, a compiler its object files do not name): 2 marks ran; 2 lines depended on a secret (branch 1, address 1); 0 unknown; 0 traps; 1 releases; "))
            #expect(ran.out.contains("    branch Sources/Kit/kit.c:6 in branching; marked at Sources/Kit/kit.c:5"))
            #expect(ran.out.contains("    address Sources/Kit/kit.c:12 in looking; marked at Sources/Kit/kit.c:11"))
            let unread = try await stage.run("secrets", "--run", "--unread", exit: 1, in: "kit")
            #expect(unread.out.contains("    branch Sources/Kit/kit.c:6 in branching; marked at Sources/Kit/kit.c:5\n"))
            #expect(!unread.out.contains("the reading"))
        }

        @Test(.hang)
        func `code that only counts in public and calculates with the secret passes`() async throws {
            let stage = try Fleet.Application.Stage()
            try await Self.build("steady(count, count + 9);", in: stage)
            let ran = try await stage.run("secrets", "--run", in: "kit")
            #expect(ran.out.hasPrefix("kit (Release, a compiler its object files do not name): 1 marks ran; 0 lines depended on a secret (branch 0, address 0); 0 unknown; 0 traps; 1 releases; "))
        }

        @Test(.hang)
        func `a mark on a copy that the code does not use does not pass`() async throws {
            let stage = try Fleet.Application.Stage()
            try await Self.build("copied(count);", in: stage)
            #expect(try await stage.run("secrets", "--run", exit: 1, in: "kit").out.contains("not proven: "))
        }

        @Test(.hang)
        func `the test runner of each test target runs, and the run is reported once`() async throws {
            let stage = try Fleet.Application.Stage()
            try await Self.build("steady(count, count + 9);", in: stage)
            let kit = "\(stage.root)/kit"
            try stage.write("int branching(int);\nint main(int count, char **words) { branching(count); return 0; }\n", to: "kit/Tests/More Tests/main.c")
            let more = ["clang", "-O1", "-gdwarf-4", "\(kit)/Tests/More Tests/main.c", "\(kit)/.build/out/Intermediates.noindex/Kit.build/Release/Objects/kit.o"]
            let ran = try await Fleet.Application.Sweep.Lint.run(more + ["-o", "\(kit)/.build/out/Products/Release/More Tests-test-runner"])
            try #require(ran.code == 0, "\(ran.err)")
            let report = try await stage.run("secrets", "--run", exit: 1, in: "kit")
            #expect(report.out.hasPrefix("kit (Release, a compiler its object files do not name): 2 marks ran; 1 lines depended on a secret (branch 1, address 0); 0 unknown; 0 traps; 2 releases; "))
        }

        @Test(.hang)
        func `a run without a mark, with a test that fails or without tests ends with the status 2`() async throws {
            let stage = try Fleet.Application.Stage()
            try await Self.build("", in: stage)
            #expect(try await stage.run("secrets", "--run", exit: 2, in: "kit").err.contains("no mark ran: build the tests with swift build --build-tests"))
            try await Self.build("return 3;", in: stage)
            #expect(try await stage.run("secrets", "--run", exit: 2, in: "kit").err.contains("the tests did not pass under valgrind (3)"))
            Fleet.Application.Sweep.remove("\(stage.root)/kit/.build/out/Products")
            #expect(try await stage.run("secrets", "--run", exit: 2, in: "kit").err.contains("0 test runners under .build/out/Products/Release"))
        }
    }
#endif

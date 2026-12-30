#if Command
    import Fleet

    extension Fleet.Application.Traps {
        struct Invocation {
            let module: Swift.String
            let program: [Swift.String]
            var stamp = ""
        }
    }

    extension Fleet.Application.Traps.Invocation {
        static func read(_ output: Swift.String) -> [Fleet.Application.Traps.Invocation] {
            var seen: Swift.Set<Swift.String> = []
            return output.split(separator: "\n").compactMap { line in
                guard let marker = line.firstRange(of: "builtin-SwiftDriver -- ") else { return nil }
                let words = Self.words(line[marker.upperBound...])
                guard let program = Self.rewritten(words), let module = words.drop(while: { $0 != "-module-name" }).dropFirst().first,
                    seen.insert(module).inserted
                else { return nil }
                return .init(module: module, program: program)
            }
        }

        var list: Swift.String? {
            program.first { $0.hasPrefix("@") && $0.hasSuffix(".SwiftFileList") }.map { Swift.String($0.dropFirst()) }
        }

        var target: Fleet.Application.Traps.Log.Target? { list.flatMap(Fleet.Application.Traps.Log.Target.init(list:)) }

        var state: Swift.String { (program + [stamp]).joined(separator: "\n") }

        func sources() throws(Fleet::Fleet.Error) -> [Swift.String]? {
            guard let list else { return nil }
            let sources = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(list))
                .split(separator: "\n")
                .map { Self.words($0).joined(separator: " ") }
            guard let first = sources.first, !first.contains("/checkouts/swift-") else { return nil }
            return sources
        }

        static func file(of document: Swift.String) -> Swift.String? {
            let marker = "\"filename\":\""
            guard let rest = document.split(separator: marker, maxSplits: 1, omittingEmptySubsequences: false).dropFirst().first else { return nil }
            var file = ""
            var escaped = false
            for character in rest {
                if escaped {
                    file.append(character)
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    return file
                } else {
                    file.append(character)
                }
            }
            return nil
        }

        static func documents(_ output: Swift.String) -> [Swift.String] {
            let bytes = Swift.Array(output.utf8)
            let marker = Swift.Array("{\"_kind\":\"source_file\"".utf8)
            var documents: [Swift.String] = []
            var start = 0
            var depth: Swift.UInt = 0
            var quoted = false
            var escaped = false
            for (index, byte) in bytes.enumerated() {
                if depth == 0 {
                    guard byte == 0x7B, bytes.dropFirst(index).starts(with: marker) else { continue }
                    start = index
                    depth = 1
                } else if escaped {
                    escaped = false
                } else if quoted {
                    if byte == 0x5C { escaped = true } else if byte == 0x22 { quoted = false }
                } else if byte == 0x22 {
                    quoted = true
                } else if byte == 0x7B {
                    depth &+= 1
                } else if byte == 0x7D {
                    depth &-= 1
                    guard depth == 0 else { continue }
                    documents.append(Swift.String(decoding: bytes.prefix(index).dropFirst(Swift.max(start, 0)), as: Swift.UTF8.self) + "}")
                }
            }
            return documents
        }

        static func words(_ line: Swift.Substring) -> [Swift.String] {
            var words: [Swift.String] = []
            var word = ""
            var escaped = false
            for character in line {
                if escaped {
                    word.append(character)
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == " " {
                    if !word.isEmpty { words.append(word) }
                    word = ""
                } else {
                    word.append(character)
                }
            }
            if !word.isEmpty { words.append(word) }
            return words
        }

        static func quoted(_ line: Swift.Substring) -> [Swift.String] {
            var words: [Swift.String] = []
            var word = ""
            var quoted = false
            var escaped = false
            for character in line {
                if escaped {
                    word.append(character)
                    escaped = false
                } else if character == "'" {
                    quoted = !quoted
                } else if quoted {
                    word.append(character)
                } else if character == "\\" {
                    escaped = true
                } else if character == " " {
                    if !word.isEmpty { words.append(word) }
                    word = ""
                } else {
                    word.append(character)
                }
            }
            if !word.isEmpty { words.append(word) }
            return words
        }

        func alone(_ files: [Swift.String], of sources: [Swift.String], at list: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            let planned = try await Fleet.Application.Sweep.Lint.run(program + ["-driver-filelist-threshold=\(Swift.Int32.max)", "-###"])
            let jobs = (planned.out + "\n" + planned.err).split(separator: "\n").map(Self.quoted)
            guard let job = jobs.first(where: { $0.contains("-frontend") && $0.contains("-primary-file") }) else {
                throw .unmeasured("the compiler named no call of its own for one file of \(module)")
            }
            try Fleet.Application.Compose.write(sources.joined(separator: "\n"), at: list)
            let inputs = Swift.Set(sources)
            let common = job.filter { $0 != "-primary-file" && !inputs.contains($0) }
            var printed: [Swift.String] = []
            var left = files[...]
            while !left.isEmpty {
                let some = left.prefix(4)
                left = left.dropFirst(4)
                let results = await withTaskGroup(of: (Swift.Int, Result<[Swift.String], Fleet::Fleet.Error>).self) { tasks in
                    for (number, file) in some.enumerated() {
                        let call = common + ["-filelist", list, "-primary-file", file]
                        tasks.addTask {
                            do throws(Fleet::Fleet.Error) {
                                let dumped = try await Fleet.Application.Sweep.Lint.run(call)
                                return (number, .success(Self.documents(dumped.out + "\n" + dumped.err)))
                            } catch {
                                return (number, .failure(error))
                            }
                        }
                    }
                    var results: [(Swift.Int, Result<[Swift.String], Fleet::Fleet.Error>)] = []
                    for await result in tasks { results.append(result) }
                    return results.sorted { $0.0 < $1.0 }
                }
                for (_, result) in results {
                    switch result {
                    case .success(let documents): printed += documents
                    case .failure(let error): throw error
                    }
                }
            }
            return printed
        }

        static func rewritten(_ words: [Swift.String]) -> [Swift.String]? {
            let flags: Swift.Set<Swift.String> = [
                "-c", "-enable-batch-mode", "-incremental", "-save-temps", "-color-diagnostics", "-emit-dependencies", "-emit-module",
                "-serialize-diagnostics", "-emit-objc-header", "-experimental-emit-module-separately", "-disable-cmo",
                "-emit-const-values", "-whole-module-optimization", "-warnings-as-errors",
            ]
            let pairs: Swift.Set<Swift.String> = [
                "-output-file-map", "-emit-module-path", "-const-gather-protocols-list", "-emit-objc-header-path", "-index-store-path",
            ]
            var result: [Swift.String] = []
            var skip = false
            for word in words {
                if skip {
                    skip = false
                } else if pairs.contains(word) {
                    skip = true
                } else if !flags.contains(word), !(word.hasPrefix("-j") && Swift.Int(word.dropFirst(2)) != nil) {
                    result.append(word)
                }
            }
            guard !result.isEmpty else { return nil }
            return result + ["-Xllvm", "-assert-continue", "-dump-ast", "-dump-ast-format", "json"]
        }
    }
#endif

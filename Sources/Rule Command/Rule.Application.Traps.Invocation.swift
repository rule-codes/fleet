#if Command
    import Rule

    extension Rule.Application.Traps {
        struct Invocation {
            let module: Swift.String
            let program: [Swift.String]
        }
    }

    extension Rule.Application.Traps.Invocation {
        static func read(_ output: Swift.String) -> [Rule.Application.Traps.Invocation] {
            var seen: Swift.Set<Swift.String> = []
            return output.split(separator: "\n").compactMap { line in
                guard let marker = line.firstRange(of: "builtin-SwiftDriver -- ") else { return nil }
                let words = Self.words(line[marker.upperBound...])
                guard let program = Self.rewritten(words), let name = words.firstIndex(of: "-module-name"), name + 1 < words.count,
                    seen.insert(words[name + 1]).inserted
                else { return nil }
                return .init(module: words[name + 1], program: program)
            }
        }

        static func documents(_ output: Swift.String) -> [Swift.String] {
            var documents: [Swift.String] = []
            var bytes = Swift.Array(output.utf8)[...]
            let marker = Swift.Array("{\"_kind\":\"source_file\"".utf8)
            while let start = bytes.indices.first(where: { bytes[$0...].starts(with: marker) }) {
                var depth = 0
                var quoted = false
                var escaped = false
                var end = start
                while end < bytes.endIndex {
                    let byte = bytes[end]
                    end += 1
                    if escaped {
                        escaped = false
                    } else if quoted {
                        if byte == UInt8(ascii: "\\") { escaped = true } else if byte == UInt8(ascii: "\"") { quoted = false }
                    } else if byte == UInt8(ascii: "\"") {
                        quoted = true
                    } else if byte == UInt8(ascii: "{") {
                        depth += 1
                    } else if byte == UInt8(ascii: "}") {
                        depth -= 1
                        if depth == 0 { break }
                    }
                }
                guard depth == 0 else { break }
                documents.append(Swift.String(decoding: bytes[start..<end], as: Swift.UTF8.self))
                bytes = bytes[end...]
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
                    quoted.toggle()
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

        func alone(_ files: [Swift.String], of sources: [Swift.String], at list: Swift.String) async throws(Rule::Rule.Error) -> [Swift.String] {
            let planned = try await Rule.Application.Sweep.Lint.run(program + ["-driver-filelist-threshold=\(Swift.Int32.max)", "-###"])
            let jobs = (planned.out + "\n" + planned.err).split(separator: "\n").map(Self.quoted)
            guard let job = jobs.first(where: { $0.contains("-frontend") && $0.contains("-primary-file") }) else {
                throw .unmeasured("the compiler named no call of its own for one file of \(module)")
            }
            try Rule.Application.Compose.write(sources.joined(separator: "\n"), at: list)
            let inputs = Swift.Set(sources)
            let common = job.filter { $0 != "-primary-file" && !inputs.contains($0) }
            var printed: [Swift.String] = []
            for first in stride(from: 0, to: files.count, by: 4) {
                let results = await withTaskGroup(of: (Swift.Int, Result<[Swift.String], Rule::Rule.Error>).self) { tasks in
                    for (number, file) in files[first..<Swift.min(first + 4, files.count)].enumerated() {
                        let call = common + ["-filelist", list, "-primary-file", file]
                        tasks.addTask {
                            do throws(Rule::Rule.Error) {
                                let dumped = try await Rule.Application.Sweep.Lint.run(call)
                                return (number, .success(Self.documents(dumped.out + "\n" + dumped.err)))
                            } catch {
                                return (number, .failure(error))
                            }
                        }
                    }
                    var results: [(Swift.Int, Result<[Swift.String], Rule::Rule.Error>)] = []
                    for await result in tasks { results.append(result) }
                    return results.sorted { $0.0 < $1.0 }
                }
                for result in results { printed += try result.1.get() }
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

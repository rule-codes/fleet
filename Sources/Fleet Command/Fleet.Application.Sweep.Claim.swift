#if Command
    import Byte
    package import Command
    import Console
    import Environment
    import IETF_RFC_4648
    import ISO_8601_1
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Time

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Claim: Sendable, Command::Command.`Protocol` {
            package var kind: Swift.String = ""
            package var platform: Swift.String = ""
            package var repository: Swift.String = ""
            package var branch: Swift.String = "sweeps"
            package var name: Swift.String = "Coen ten Thije Boonkkamp"
            package var email: Swift.String = "coen@coenttb.com"
        }
    }

    extension Fleet.Application.Sweep.Claim {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "claim",
                abstract: "Claim the start of a platform's whole sweep on one kind of runner, at least an hour after the last.",
                discussion: """
                    It writes the time to starts/<kind>/<platform> on the branch --branch of --repository (default: \
                    GITHUB_REPOSITORY) and pushes it, through gh with GH_TOKEN. GitHub's clock gives the time. The exit \
                    status is 1, and nothing is claimed, when another platform of the same kind claimed a whole sweep \
                    less than an hour ago: that sweep waits for a later census run. A write that another claim beat reads \
                    the branch again, so of two claims at once one goes and one waits. Any other failure exits 0: a claim \
                    that cannot be read or written never stops a sweep.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.kind, name: .long(.literal("kind")), placeholder: "kind", help: .init(abstract: "The kind of runner: linux, macos or windows."))
                Command::Command.Option(\.platform, name: .long(.literal("platform")), placeholder: "platform", help: .init(abstract: "The platform whose whole sweep starts."))
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "The repository that holds the branch (default: GITHUB_REPOSITORY).")
                )
                Command::Command.Option(\.branch, name: .long(.literal("branch")), placeholder: "branch", help: .init(abstract: "The branch that holds the claims (default: sweeps)."))
                Command::Command.Option(\.name, name: .long(.literal("name")), placeholder: "name", help: .init(abstract: "The commit's author (default: Coen ten Thije Boonkkamp)."))
                Command::Command.Option(\.email, name: .long(.literal("email")), placeholder: "address", help: .init(abstract: "The commit author's email address (default: coen@coenttb.com)."))
            }
        }

        package static func waits(for platform: Swift.String, kind: Swift.String, starts: [(platform: Swift.String, at: Swift.String)], now: Swift.Int) -> Swift.String? {
            for start in starts where start.platform != platform {
                guard let since = seconds(start.at) else { continue }
                if Swift.Duration.seconds(now) - .seconds(since) < .seconds(3_600) {
                    return "The whole \(start.platform) sweep started at \(start.at), less than an hour ago, on the same \(kind) runners: this whole sweep waits for a later census run."
                }
            }
            return nil
        }

        package static func seconds(_ text: Swift.String) -> Swift.Int? {
            let trimmed = Swift.String(text.filter { !$0.isWhitespace })
            let value: ISO.`8601`.`1`.DateTime
            do throws(ISO.`8601`.`1`.DateTime.Parser.Error) {
                value = try ISO.`8601`.`1`.DateTime(trimmed)
            } catch {
                return nil
            }
            return Swift.Int(exactly: value.instant.seconds)
        }

        package static func text(_ seconds: Swift.Int) -> Swift.String? {
            do throws(ISO.`8601`.`1`.DateTime.Error) {
                return ISO.`8601`.`1`.DateTime.Formatter.format(try .init(Time.Instant(secondsSinceUnixEpoch: Swift.Int64(seconds))))
            } catch {
                return nil
            }
        }

        static let months = [
            "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
        ]

        package static func date(headers: Swift.String) -> Swift.Int? {
            for line in headers.split(whereSeparator: \.isNewline) {
                guard line.lowercased().hasPrefix("date:") else { continue }
                let words = line.dropFirst(5).split(separator: " ").map(Swift.String.init)
                guard words.count == 6,
                    let day = Swift.Int(words[1]),
                    let month = months[words[2].lowercased()],
                    let year = Swift.Int(words[3])
                else { return nil }
                let time = words[4].split(separator: ":").compactMap { Swift.Int($0) }
                guard time.count == 3 else { return nil }
                do throws(ISO.`8601`.`1`.DateTime.Error) {
                    let value = try ISO.`8601`.`1`.DateTime(
                        year: year,
                        month: month,
                        day: day,
                        hour: time[0],
                        minute: time[1],
                        second: time[2]
                    )
                    return Swift.Int(exactly: value.instant.seconds)
                } catch {
                    return nil
                }
            }
            return nil
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let repository = self.stated
            guard !kind.isEmpty, !platform.isEmpty, !repository.isEmpty else {
                Console.Output.error("rule codes sweep claim: --kind, --platform and a repository are needed\n")
                Process.Exit.normal(2)
            }
            Process.Exit.normal(await claim(in: repository))
        }

        package mutating func claimed() async -> Swift.Bool {
            await claim(in: stated) == 0
        }

        private var stated: Swift.String {
            repository.isEmpty ? Environment.read("GITHUB_REPOSITORY") ?? "" : repository
        }

        func claim(in repository: Swift.String, clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()) async -> Swift.Int32 {
            let directory = "repos/\(repository)/contents/starts/\(kind)"
            for attempt in 1...5 {
                let listing = await Self.gh(["api", "-i", "\(directory)?ref=\(branch)"])
                let parts = Self.split(listing.out)
                guard let now = Self.date(headers: parts.headers), let stamp = Self.text(now) else {
                    print("The branch \(branch) could not be read; the whole sweep goes on without a claim.")
                    return 0
                }
                var entries: [JSON] = []
                if listing.code == 0 {
                    do throws(JSON.Error) {
                        entries = try JSON.parse(parts.body).array ?? []
                    } catch {
                        print("The branch \(branch) could not be read; the whole sweep goes on without a claim.")
                        return 0
                    }
                } else if !parts.headers.contains(" 404") {
                    print("The branch \(branch) could not be read; the whole sweep goes on without a claim.")
                    return 0
                }
                var starts: [(platform: Swift.String, at: Swift.String)] = []
                var own = ""
                for entry in entries where Swift.String(entry["type"]) == "file" {
                    let name = Swift.String(entry["name"])
                    if name == platform {
                        own = Swift.String(entry["sha"])
                        continue
                    }
                    let file = await Self.gh(["api", "-H", "Accept: application/vnd.github.raw", "\(directory)/\(name)?ref=\(branch)"])
                    if file.code == 0 { starts.append((name, file.out)) }
                }
                if let line = Self.waits(for: platform, kind: kind, starts: starts, now: now) {
                    print(line)
                    return 1
                }
                var arguments = [
                    "api", "-X", "PUT", "\(directory)/\(platform)",
                    "-f", "message=The whole \(platform) sweep starts on the \(kind) runners",
                    "-f", "content=\([Byte](utf8: stamp + "\n").base64.encoded())",
                    "-f", "branch=\(branch)",
                    "-f", "committer[name]=\(name)",
                    "-f", "committer[email]=\(email)",
                ]
                if !own.isEmpty { arguments += ["-f", "sha=\(own)"] }
                if await Self.gh(arguments).code == 0 {
                    print("Claimed the whole \(platform) sweep's start on the \(kind) runners at \(stamp).")
                    return 0
                }
                do { try await clock.sleep(for: .seconds(attempt * 2)) } catch {}
            }
            print("The claim could not be written; the whole sweep goes on without one.")
            return 0
        }

        static func split(_ text: Swift.String) -> (headers: Swift.String, body: Swift.String) {
            let normal = Swift.String(text.map { $0 == "\r\n" ? "\n" : $0 })
            guard let blank = normal.firstRange(of: "\n\n") else { return (normal, "") }
            return (Swift.String(normal[..<blank.lowerBound]), Swift.String(normal[blank.upperBound...]))
        }

        static func gh(_ arguments: [Swift.String]) async -> (code: Swift.Int, out: Swift.String) {
            do throws(Fleet::Fleet.Error) {
                let run = try await Fleet.Application.Sweep.Lint.run(["gh"] + arguments)
                return (run.code, run.out)
            } catch {
                return (-1, "")
            }
        }
    }
#endif

#if Command
    internal import Cardinal
    package import Git
    package import JSON
    package import Fleet
    internal import Fleet_Policy
    package import Sweep

    extension Fleet.Sweep {
        package struct Lint: Swift.Sendable, Swift.Equatable {
            package var findings: [(tool: Swift.String, count: Swift.Int)]
            package var notes: [(tool: Swift.String, count: Swift.Int)]
            package var rules: [Count]
            package var unmeasured: [Swift.String]
            package var measurements: Swift.Int
            package var reason: Swift.String
            package var sites: [Site]

            package init(report: JSON, root: Swift.String) {
                let measurements = report["measurements"].array ?? []
                let measured = measurements.filter { Swift.String($0["verdict"]["state"]) != "unmeasured" }
                var found: [Count] = []
                var silenced: [Count] = []
                var sites: [Site] = []
                for measurement in measured {
                    let tool = Swift.String(measurement["engine"])
                    for finding in measurement["verdict"]["findings"].array ?? [] {
                        let severity = finding["severity"].isNull ? "warning" : Swift.String(finding["severity"])
                        found.append(.init(tool: tool, rule: Self.name(of: finding), severity: severity, findings: 0))
                        if Site.kept.contains(severity), let site = Site(tool: tool, rule: Self.name(of: finding), severity: severity, finding: finding, root: root) {
                            sites.append(site)
                        }
                    }
                    for suppression in measurement["suppressions"].array ?? [] {
                        silenced.append(.init(tool: tool, rule: Self.name(of: suppression), severity: "suppressed", findings: 0))
                    }
                }
                let unmeasured = measurements.filter { Swift.String($0["verdict"]["state"]) == "unmeasured" }
                let tools = Swift.Set(measured.map { Swift.String($0["engine"]) }).sorted()
                self.findings = tools.map { tool in (tool, found.filter { $0.tool == tool && $0.severity != "note" }.count) }
                self.notes = tools.map { tool in (tool, found.filter { $0.tool == tool && $0.severity == "note" }.count) }
                self.rules = Swift.Dictionary(grouping: found + silenced) { $0 }.map { key, same in
                    var rule = key
                    rule.findings = same.count
                    return rule
                }.sorted { ($0.tool, $0.rule, $0.severity) < ($1.tool, $1.rule, $1.severity) }
                self.unmeasured = Swift.Set(unmeasured.map { Swift.String($0["engine"]) }).sorted()
                self.measurements = measurements.count
                self.sites = Site.ordered(sites)
                self.reason =
                    unmeasured.first.map { measurement in
                        let reason = measurement["verdict"]["reasons"].array?.first ?? .null
                        return "\(Swift.String(measurement["engine"])): \(Swift.String(reason["code"])) \(Swift.String(reason["detail"]))"
                    } ?? ""
            }
        }
    }

    extension Fleet.Sweep.Lint {
        static func name(of finding: JSON) -> Swift.String {
            let token = Swift.String(finding["rule"]["token"])
            let identifier = Swift.String(finding["identifier"])
            return !token.isEmpty ? token : !identifier.isEmpty ? identifier : "unknown"
        }

        package var complete: Swift.Bool { measurements > 0 && unmeasured.isEmpty }

        package var counted: [Swift.String: Swift.Int] {
            Swift.Dictionary(grouping: rules.filter { $0.severity != "note" && $0.severity != "suppressed" }) { "\($0.tool) \($0.rule)" }
                .mapValues { Fleet.Sweep.sum($0.map(\.findings)) }
        }

        package var total: Swift.Int { Fleet.Sweep.sum(findings.map(\.count)) }

        package var needsDependencies: Swift.Bool {
            let products = Fleet.Policy.current.tokens(on: .dependency)
            return rules.contains { $0.tool == "swift-linter" && products.contains($0.rule) && $0.severity != "suppressed" }
        }

        package func line(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            source: Swift.Int,
            package: Swift.Int,
            first: Swift.String,
            packageFirst: Swift.String,
            seconds: Swift.Int
        ) -> Sweep::Sweep.Lint.Reading {
            func counts(_ pairs: [(tool: Swift.String, count: Swift.Int)]) -> [Swift.String: Cardinal] {
                .init(pairs.map { ($0.tool, Cardinal(UInt(clamping: $0.count))) }, uniquingKeysWith: { $0.add.saturating($1) })
            }
            return .init(
                name: name,
                owner: owner,
                sha: sha,
                measured: complete && source != 2,
                source: source,
                findings: counts(findings),
                notes: counts(notes),
                rules: rules.map { .init(tool: $0.tool, rule: $0.rule, severity: $0.severity, findings: Cardinal(UInt(clamping: $0.findings))) },
                tools: unmeasured,
                unmeasured: Cardinal(UInt(clamping: unmeasured.count)),
                reason: Swift.String((reason.isEmpty ? first : reason).prefix(300)),
                package: package,
                first: Swift.String(packageFirst.prefix(300)),
                seconds: Cardinal(UInt(clamping: seconds)),
                sites: sites.map(\.written)
            )
        }

        package static func excepted(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            detail: Swift.String,
            package: Swift.Int,
            packageFirst: Swift.String
        ) -> Sweep::Sweep.Lint.Left {
            .init(name: name, owner: owner, sha: sha, detail: detail, reason: detail, package: package, first: Swift.String(packageFirst.prefix(300)))
        }

        package static func unfetched(name: Swift.String, owner: Swift.String, sha: Git.Object.ID) -> Sweep::Sweep.Lint.Left {
            .init(name: name, owner: owner, sha: sha, detail: "not fetched")
        }
    }

    extension Fleet.Sweep.Lint {
        package static func == (lhs: Self, rhs: Self) -> Swift.Bool {
            lhs.findings.elementsEqual(rhs.findings) { $0 == $1 } && lhs.notes.elementsEqual(rhs.notes) { $0 == $1 }
                && lhs.rules == rhs.rules && lhs.unmeasured == rhs.unmeasured && lhs.measurements == rhs.measurements
                && lhs.reason == rhs.reason && lhs.sites == rhs.sites
        }
    }
#endif

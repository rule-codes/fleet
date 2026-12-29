#if Command
    internal import File_System
    internal import Package_Manager_Model
    package import Fleet

    extension Fleet.Composition {
        package struct Workspace: Swift.Sendable, Swift.Equatable {
            package var groups: [Group]
            package var builds: [Reference]
            package var tests: [Reference]
            package var run: Swift.String
        }
    }

    extension Fleet.Composition.Workspace {
        package init(
            _ settings: Settings,
            groups: [Group],
            members: [Swift.String: Fleet.Composition.Member],
            fetched: [Fleet.Composition.Member],
            root: Swift.String
        ) throws(Fleet.Error) {
            let linking = Swift.Set(settings.document.groups.filter(\.isLinked).map(\.name))
            let listed = groups.flatMap { group in
                group.locations.compactMap { location in members[location].map { (location, $0, linking.contains(group.name)) } }
            }
            let uncompiled = Swift.Set(settings.document.uncompiled.map { "\($0.package)/\($0.target)" })
            let own = Swift.Set(listed.map(\.1.name))
            let on = Demand.met(by: fetched.filter { !own.contains($0.name) } + listed.map(\.1))
            var builds: [Reference] = []
            var linked: [Reference] = []
            var tests: [Reference] = []
            for (location, member, isLinked) in listed {
                let traits = Swift.Set(member.manifest.traits.map(\.name))
                let gate = Gate(declared: traits, on: on["\(member.name)"] ?? [])
                let folder = location.split(separator: "/").last.map(Swift.String.init) ?? location
                for target in member.manifest.targets {
                    let reference = Reference(name: "\(target.name)", container: location)
                    switch target.kind {
                    case .regular, .executable: builds.append(reference)

                    case .test:
                        guard !uncompiled.contains("\(folder)/\(reference.name)") else { continue }
                        let tested = "\(root)/\(location)/\(target.path?.string ?? "Tests/\(target.name)")"
                        if try !gate.isShut(File.Directory(try Fleet.Composition.path(tested))) { tests.append(reference) }

                    case .plugin, .binary, .system, .macro: continue
                    }
                }
                for product in member.manifest.products where isLinked && product.kind == .executable {
                    linked.append(.init(name: "\(product.name)", container: location))
                }
            }
            linked += settings.document.executables.map { .init(name: $0.name, container: $0.package) }
            for host in settings.document.hosts {
                let scheme = "\(root)/\(host.project)/xcshareddata/xcschemes/\(host.name).xcscheme"
                let text = try Fleet.Composition.text(at: try Fleet.Composition.path(scheme))
                guard let identifier = Self.identifier(in: text) else {
                    throw .configuration("\(scheme) names no target by its identifier")
                }
                linked.append(.init(name: host.name, container: host.project, identifier: identifier, product: "\(host.name).app"))
            }
            self.init(
                groups: groups + [.init(name: "Hosts", locations: settings.document.hosts.map(\.project))],
                builds: builds + linked,
                tests: tests,
                run: settings.document.run
            )
        }
    }

    extension Fleet.Composition.Workspace {
        private static func identifier(in scheme: Swift.String) -> Swift.String? {
            var rest = scheme[...]
            while let mark = rest.firstRange(of: "BlueprintIdentifier = \"") {
                rest = rest[mark.upperBound...]
                let digits = rest.prefix { "0123456789ABCDEF".contains($0) }
                if digits.count == 24, rest.dropFirst(24).hasPrefix("\"") { return Swift.String(digits) }
            }
            return nil
        }
    }

    extension Fleet.Composition.Workspace {
        package var contents: Swift.String {
            var text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <Workspace
                   version = "1.0">

                """
            for group in groups {
                text += "   <Group\n      location = \"container:\"\n      name = \"\(group.name)\">\n"
                for location in group.locations {
                    text += "      <FileRef\n         location = \"group:\(location)\">\n      </FileRef>\n"
                }
                text += "   </Group>\n"
            }
            return text + "</Workspace>\n"
        }

        package var scheme: Swift.String {
            var text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <Scheme
                   LastUpgradeVersion = "2710"
                   version = "1.3">
                   <BuildAction
                      parallelizeBuildables = "YES"
                      buildImplicitDependencies = "YES">
                      <BuildActionEntries>

                """
            for reference in builds {
                text += """
                             <BuildActionEntry
                                buildForTesting = "YES"
                                buildForRunning = "YES"
                                buildForProfiling = "NO"
                                buildForArchiving = "NO"
                                buildForAnalyzing = "YES">
                    \(reference.xml(indent: 15))
                             </BuildActionEntry>

                    """
            }
            text += """
                      </BuildActionEntries>
                   </BuildAction>
                   <TestAction
                      buildConfiguration = "Debug"
                      selectedDebuggerIdentifier = ""
                      selectedLauncherIdentifier = "Xcode.IDEFoundation.Launcher.PosixSpawn"
                      shouldUseLaunchSchemeArgsEnv = "NO">
                      <Testables>

                """
            for reference in tests {
                text += """
                             <TestableReference
                                skipped = "NO"
                                parallelizable = "NO">
                    \(reference.xml(indent: 12))
                             </TestableReference>

                    """
            }
            return text + """
                      </Testables>
                   </TestAction>
                   <LaunchAction
                      buildConfiguration = "\(run)"
                      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
                      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
                      launchStyle = "0"
                      useCustomWorkingDirectory = "NO"
                      ignoresPersistentStateOnLaunch = "NO"
                      debugDocumentVersioning = "YES"
                      debugServiceExtension = "internal"
                      allowLocationSimulation = "YES">
                   </LaunchAction>
                   <ProfileAction
                      buildConfiguration = "Release"
                      shouldUseLaunchSchemeArgsEnv = "YES"
                      savedToolIdentifier = ""
                      useCustomWorkingDirectory = "NO"
                      debugDocumentVersioning = "YES">
                   </ProfileAction>
                   <AnalyzeAction
                      buildConfiguration = "Debug">
                   </AnalyzeAction>
                   <ArchiveAction
                      buildConfiguration = "Release"
                      revealArchiveInOrganizer = "YES">
                   </ArchiveAction>
                </Scheme>

                """
        }
    }
#endif

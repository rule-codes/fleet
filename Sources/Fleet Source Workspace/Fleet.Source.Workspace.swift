#if Command
    internal import Byte
    package import File_System
    package import Git
    package import Git_Client
    internal import NIST_FIPS_180
    internal import Package_Manager_Model
    package import Fleet
    internal import Fleet_Source_Policy
    package import Source_Measurement

    extension Fleet.Source {
        package enum Workspace {}
    }

    extension Fleet.Source.Workspace {
        package static func subject(
            repository: Fleet::Fleet.Repository.Slug,
            revision: Git.Object.ID,
            root: Swift.String,
            using git: Git.Client = .init()
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Subject {
            let directory = try path(root)
            let head: Git.Object.ID
            let dirty: Swift.Bool
            do throws(Git.Client.Error) {
                head = try git.head(at: directory)
                dirty = try !git.status(at: directory).isEmpty
            } catch {
                throw .filesystem("cannot bind source package \(repository): \(error)")
            }
            guard head == revision else {
                throw .configuration("source package HEAD is \(head), expected \(revision)")
            }
            guard !dirty else {
                throw .configuration("source package has changes outside revision \(revision)")
            }
            return try subject(identity: "\(repository)@\(revision)", root: root, using: git)
        }

        package static func subject(
            identity: Swift.String,
            root: Swift.String,
            using git: Git.Client = .init()
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Subject {
            let directory = try path(root)
            let paths: [Swift.String]
            do throws(Git.Client.Error) { paths = try git.paths(at: directory) } catch {
                throw .filesystem("cannot enumerate Git paths for \(identity): \(error)")
            }
            let present = paths.filter { path in
                let stat = File.Path(checking: path).map { File(directory / $0).stat }
                return stat?.isFile != false || stat?.isSymlink != false
            }
            return try subject(identity: identity, root: File.Directory(directory), paths: present)
        }

        package static func subject(
            identity: Swift.String,
            root: File.Directory,
            paths: [Swift.String]
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Subject {
            let rootPath = root.path.description
            guard root[file: File.Path.Component(unchecked: "Package.swift")].stat.isFile else {
                throw .configuration("source member manifest is missing at \(rootPath)")
            }
            let rootComponents = Array(try canonical(root.path).components)

            var sources: [Git.Path] = []
            for path in paths where path.hasSuffix(".swift") {
                guard let tracked = Git.Path(rawValue: path) else {
                    throw .configuration("invalid source artifact path \(path)")
                }
                sources.append(tracked)
            }
            var packages: [Nested] = []
            for path in sources where path.description.hasSuffix("/Package.swift") {
                let manifest = try bytes(of: File(root.path / (try Self.path(path.description))))
                guard Package.Manifest.recognizes(manifest),
                    let folder = Git.Path(rawValue: path.components.dropLast().joined(separator: "/"))
                else { continue }
                packages.append(.init(folder: folder, manifest: manifest, among: sources))
            }
            var candidates: Swift.Set<Git.Path> = ["Package.swift"]
            let upstream = repository(of: identity).map { "\($0.owner)" == Fleet::Fleet.forks } ?? false
            for path in sources
            where !packages.contains(where: { $0.holds(path) })
                && !(upstream && path.isWithin("Tests"))
            {
                candidates.insert(path)
            }
            let controls =
                repository(of: identity).map { Fleet::Fleet.Source.Policy.current.controls(negativeFor: $0) } ?? [:]
            for path in controls.keys.sorted() where !paths.isEmpty && !candidates.contains(path) {
                throw .configuration("declared negative control is not a source artifact: \(path)")
            }
            var canonicalFiles: Swift.Set<Swift.String> = []
            var artifacts: [Fleet::Fleet.Source.Artifact] = []
            for path in candidates.sorted() {
                let file = File(root.path / (try Self.path(path.description)))
                if upstream, file.stat.isSymlink { continue }
                guard file.stat.isFile, !file.stat.isSymlink else {
                    throw .filesystem("source artifact is missing or not a regular file: \(path)")
                }
                let canonical = try canonical(file.path)
                let fileComponents = Array(canonical.components)
                guard fileComponents.count > rootComponents.count,
                    fileComponents.prefix(rootComponents.count).elementsEqual(rootComponents)
                else { throw .configuration("source artifact escapes workspace member: \(path)") }
                guard canonicalFiles.insert(canonical.description).inserted else {
                    throw .configuration("duplicate canonical source artifact: \(path)")
                }
                artifacts.append(
                    .init(
                        path: path,
                        kind: .swift,
                        purpose: controls[path].map {
                            .control(
                                .init(
                                    identity: $0.identity,
                                    predicate: $0.rule,
                                    expectation: .findings($0.findings)
                                )
                            )
                        } ?? .governedSource,
                        provenance: .authored,
                        digest: .init(NIST.FIPS.`180`.SHA256.digest(try bytes(of: file)).hex)
                    )
                )
            }
            return .init(identity: identity, root: rootPath, artifacts: artifacts)
        }

        private static func repository(of identity: Swift.String) -> Fleet::Fleet.Repository.Slug? {
            Fleet::Fleet.Repository.Slug(identity.prefix { $0 != "@" })
        }

        static func path(_ text: Swift.String) throws(Fleet::Fleet.Error) -> File.Path {
            do throws(File.Path.Error) {
                return try File.Path(text)
            } catch {
                throw .filesystem("\(text) is not a path: \(error)")
            }
        }

        static func canonical(_ path: File.Path) throws(Fleet::Fleet.Error) -> File.Path {
            do throws(File.System.Canonical.Error) {
                return try File.System.Canonical.resolve(path)
            } catch {
                throw .filesystem("cannot canonicalize \(path): \(error)")
            }
        }

        static func bytes(of file: File) throws(Fleet::Fleet.Error) -> [Byte] {
            do throws(Either<File.System.Read.Full.Error, Never>) {
                return try file.read.full { span in
                    var result: [Byte] = []
                    result.reserveCapacity(span.count)
                    for index in span.indices { result.append(span[index]) }
                    return result
                }
            } catch {
                throw .filesystem("cannot read source artifact \(file): \(error)")
            }
        }
    }
#endif

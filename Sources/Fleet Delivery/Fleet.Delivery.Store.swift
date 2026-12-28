#if Command && !os(Windows)
    import File_System
    import Kernel
    import Fleet
    import Fleet_Shell
    package import Time

    extension Fleet.Delivery {
        package struct Store {
            package let root: Swift.String
            package let now: () -> Time.Instant

            package init(root: Swift.String, now: @escaping () -> Time.Instant) {
                self.root = root
                self.now = now
            }
        }
    }

    extension Fleet.Delivery.Store {
        package static func root(stated: Swift.String?, home: Swift.String) -> Swift.String {
            stated ?? home + "/.local/state/guidance-delivery"
        }

        func path(_ parts: Swift.String...) -> Swift.String { ([root] + parts).joined(separator: "/") }

        func file(_ parts: Swift.String...) -> File.Path? { File.Path(checking: ([root] + parts).joined(separator: "/")) }

        func made(_ folder: File.Directory?) -> Swift.Bool {
            guard let folder else { return false }
            do {
                try folder.create.recursive()
                return true
            } catch {
                return false
            }
        }

        func write(_ text: Swift.String, _ path: File.Path?) {
            guard let path, made(File.Path(checking: Fleet.Shell.folder(of: path.description)).map(File.Directory.init)) else { return }
            do {
                try File(path).write.atomic(text, options: .init(durability: .none))
            } catch {
                return
            }
        }

        func remove(_ path: File.Path?) {
            guard let path else { return }
            do {
                if Fleet.Shell.Disk.isFolder(path) {
                    try File.Directory(path).delete.recursive()
                } else {
                    try File(path).delete.existing()
                }
            } catch {
                return
            }
        }

        func age(_ path: File.Path?) -> Swift.Duration? {
            guard let path else { return nil }
            do {
                return now() - (try File(path).stat.info.times.modification)
            } catch {
                return nil
            }
        }

        func isOlder(_ path: File.Path?, than bound: Swift.Duration) -> Swift.Bool { age(path).map { $0 > bound } ?? true }

        package var isOff: Swift.Bool { Fleet.Shell.Disk.holds(file("off")) }
        package func off() { write("", file("off")) }
        package func on() { remove(file("off")) }

        func tidy() {
            guard isOlder(file("tidied"), than: .seconds(86_400)) else { return }
            write("", file("tidied"))
            for (part, limit) in [("sessions", Swift.Duration.seconds(1_209_600)), ("answers", .seconds(2_592_000))] {
                let entries: [File.Directory.Entry]
                do {
                    entries = try File.Directory(validating: path(part)).entries()
                } catch {
                    continue
                }
                for entry in entries {
                    let held = file(part, entry.name.description)
                    if let age = age(held), age > limit { remove(held) }
                }
            }
        }
    }
#endif

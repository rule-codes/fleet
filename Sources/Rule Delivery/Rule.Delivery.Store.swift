#if Command && !os(Windows)
    import Environment
    import File_System
    import Kernel
    package import Rule
    import Rule_Shell
    package import Time

    extension Rule.Delivery {
        package struct Store {
            package let root: Swift.String
            package let now: () -> Time.Instant

            package init(root: Swift.String, now: @escaping () -> Time.Instant) {
                self.root = root
                self.now = now
            }
        }
    }

    extension Rule.Delivery.Store {
        package static func current(home: Swift.String) -> Rule.Delivery.Store {
            Self(root: Environment.read("GUIDANCE_DELIVERY_HOME") ?? home + "/.local/state/guidance-delivery", now: Time.Instant.realtime)
        }

        func path(_ parts: Swift.String...) -> Swift.String { ([root] + parts).joined(separator: "/") }

        func made(_ folder: Swift.String) -> Swift.Bool {
            do {
                try File.Directory(validating: folder).create.recursive()
                return true
            } catch {
                return Rule.Shell.Disk.isFolder(folder)
            }
        }

        func write(_ text: Swift.String, _ path: Swift.String) {
            guard made(Rule.Shell.folder(of: path)) else { return }
            do {
                try File(try File.Path(path)).write.atomic(text, options: .init(durability: .none))
            } catch {
                return
            }
        }

        func remove(_ path: Swift.String) {
            do {
                if Rule.Shell.Disk.isFolder(path) {
                    try File.Directory(validating: path).delete.recursive()
                } else {
                    try File(try File.Path(path)).delete.existing()
                }
            } catch {
                return
            }
        }

        func age(_ path: Swift.String) -> Swift.Duration? {
            do {
                return now() - (try File(try File.Path(path)).stat.info.times.modification)
            } catch {
                return nil
            }
        }

        func isOlder(_ path: Swift.String, than bound: Swift.Duration) -> Swift.Bool { age(path).map { $0 > bound } ?? true }

        package var isOff: Swift.Bool { Rule.Shell.Disk.holds(path("off")) }
        package func off() { write("", path("off")) }
        package func on() { remove(path("off")) }

        func tidy() {
            guard isOlder(path("tidied"), than: .seconds(86_400)) else { return }
            write("", path("tidied"))
            for (part, days) in [("sessions", 14), ("answers", 30)] {
                let entries: [File.Directory.Entry]
                do {
                    entries = try File.Directory(validating: path(part)).entries()
                } catch {
                    continue
                }
                for entry in entries {
                    let held = path(part, entry.name.description)
                    if let age = age(held), age > .seconds(days * 86_400) { remove(held) }
                }
            }
        }
    }
#endif

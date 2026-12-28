#if Command
    import File_System
    import Fleet

    extension Fleet.Application.Fork {
        enum Pins: Swift.Sendable, Swift.Equatable {
            case absent
            case kept
            case removed
        }
    }

    extension Fleet.Application.Fork.Pins {
        static let file = "Package.resolved"

        init(of clone: Swift.String) throws(Fleet::Fleet.Error) {
            self = File(try Fleet.Application.Compose.path("\(clone)/\(Self.file)")).stat.isFile ? .kept : .absent
        }

        mutating func remove(from clone: Swift.String, after failure: Swift.String) {
            for held in [Self.file, ".build"] { Fleet.Application.Sweep.remove("\(clone)/\(held)") }
            print(
                "the original does not build with the versions its \(Self.file) pins (\(failure)), "
                    + "so it is built once more without that file"
            )
            self = .removed
        }
    }
#endif

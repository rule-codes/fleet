#if Command && !os(Windows)
    package import Byte
    import File_System
    internal import Rule

    extension Rule.Shell {
        package enum Disk {}
    }

    extension Rule.Shell.Disk {
        private static let bound = 400_000

        package static func bytes(_ path: Swift.String) -> [Byte]? {
            guard let path = File.Path(checking: path) else { return nil }
            do throws(File.System.Read.Full.Error) {
                return try File(path).read.existing()
            } catch {
                return nil
            }
        }

        package static func text(_ path: Swift.String) -> Swift.String? {
            bytes(path).map { Swift.String(decoding: $0.map(\.bitPattern), as: Swift.UTF8.self) }
        }

        static func script(_ path: Swift.String) -> Swift.String? {
            guard let location = File.Path(checking: path), File(location).stat.isFile, let text = text(path), text.utf8.count < bound else {
                return nil
            }
            return text
        }

        package static func holds(_ path: Swift.String) -> Swift.Bool {
            File.Path(checking: path).map { File($0).stat.exists } ?? false
        }

        package static func isFolder(_ path: Swift.String) -> Swift.Bool {
            File.Path(checking: path).map { File($0).stat.isDirectory } ?? false
        }
    }
#endif

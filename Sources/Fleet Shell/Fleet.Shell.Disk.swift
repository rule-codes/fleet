#if Command && !os(Windows)
    package import Byte
    package import File_System
    internal import Fleet

    extension Fleet.Shell {
        package enum Disk {}
    }

    extension Fleet.Shell.Disk {
        private static let bound = 400_000

        package static func bytes(_ path: File.Path?) -> [Byte]? {
            guard let path else { return nil }
            do throws(File.System.Read.Full.Error) {
                return try File(path).read.existing()
            } catch {
                return nil
            }
        }

        package static func text(_ path: File.Path?) -> Swift.String? {
            bytes(path).map { Swift.String(decoding: $0.map(\.bitPattern), as: Swift.UTF8.self) }
        }

        static func script(_ path: File.Path?) -> Swift.String? {
            guard let path, File(path).stat.isFile, let text = text(path), text.utf8.count < bound else {
                return nil
            }
            return text
        }

        package static func holds(_ path: File.Path?) -> Swift.Bool {
            path.map { File($0).stat.exists } ?? false
        }

        package static func isFolder(_ path: File.Path?) -> Swift.Bool {
            path.map { File($0).stat.isDirectory } ?? false
        }
    }
#endif

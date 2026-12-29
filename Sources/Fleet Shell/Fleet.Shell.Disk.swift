#if Command && !os(Windows)
    public import Byte
    public import File_System
    public import Fleet

    extension Fleet.Shell {
        public enum Disk {}
    }

    extension Fleet.Shell.Disk {
        private static let bound = 400_000

        public static func bytes(_ path: File.Path?) -> [Byte]? {
            guard let path else { return nil }
            do throws(File.System.Read.Full.Error) {
                return try File(path).read.existing()
            } catch {
                return nil
            }
        }

        public static func text(_ path: File.Path?) -> Swift.String? {
            bytes(path).map { Swift.String(decoding: $0.map(\.bitPattern), as: Swift.UTF8.self) }
        }

        static func script(_ path: File.Path?) -> Swift.String? {
            guard let path, File(path).stat.isFile, let text = text(path), text.utf8.count < bound else {
                return nil
            }
            return text
        }

        public static func holds(_ path: File.Path?) -> Swift.Bool {
            path.map { File($0).stat.exists } ?? false
        }

        public static func isFolder(_ path: File.Path?) -> Swift.Bool {
            path.map { File($0).stat.isDirectory } ?? false
        }
    }
#endif

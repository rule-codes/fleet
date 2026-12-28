#if Command
    import File_System
    import Product_Macro
    package import Fleet

    import struct Swift.String

    extension Fleet.CI.Validation {
        @Memberwise
        package struct Subject: Sendable, Equatable {
            package let repository: Fleet::Fleet.Repository.Slug
            package let root: Swift.String
        }
    }

    extension Fleet.CI.Validation.Subject {

        package func path(_ relative: Swift.String) -> Swift.String {
            "\(root)/\(relative)"
        }

        package func text(at relative: Swift.String) throws(Fleet.CI.Validation.Defect) -> Swift.String? {
            let path = path(relative)
            let file: File.Path
            do { file = try File.Path(path) } catch { throw Fleet.CI.Validation.Defect.unreadableFile(path: path) }
            guard File.System.Stat.exists(at: file) else { return nil }
            guard let text = Fleet::Fleet.CI.Validation.text(at: file) else {
                throw Fleet.CI.Validation.Defect.unreadableFile(path: path)
            }
            return text
        }
    }
#endif

#if Command
    package import File_System
    internal import JSON
    package import Fleet

    extension Fleet.Composition.Workspace {
        package struct Settings: Swift.Sendable, Swift.Equatable {
            let document: Document
        }
    }

    extension Fleet.Composition.Workspace.Settings {
        package init(at file: File.Path) throws(Fleet.Error) {
            let text = try Fleet.Composition.text(at: file)
            do throws(JSON.Error) {
                document = try Document(jsonString: text)
            } catch {
                throw .configuration("\(file) does not hold a workspace's settings: \(error)")
            }
        }
    }
#endif

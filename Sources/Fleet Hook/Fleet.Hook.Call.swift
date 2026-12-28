#if Command
    package import Byte
    package import File_System
    package import JSON
    internal import Fleet
    import Product_Macro

    extension Fleet.Hook {
        @Memberwise
        package struct Call {
            package let session: Swift.String?
            package let agent: Swift.String?
            package let event: Swift.String?
            package let tool: Swift.String
            package let input: JSON
            package let folder: File.Directory?
        }
    }

    extension Fleet.Hook.Call {
        package init?(_ bytes: [Byte]) {
            let payload: JSON
            do throws(JSON.Error) {
                payload = try JSON.parse(Swift.String(decoding: bytes.map(\.bitPattern), as: Swift.UTF8.self))
            } catch {
                return nil
            }
            guard payload.isObject else { return nil }
            self.init(
                session: Swift.String(payload["session_id"] as JSON?),
                agent: Swift.String(payload["agent_id"] as JSON?),
                event: Swift.String(payload["hook_event_name"] as JSON?),
                tool: Swift.String(payload["tool_name"] as JSON?) ?? "",
                input: payload["tool_input"],
                folder: Swift.String(payload["cwd"] as JSON?).map { File.Directory(File.Path(checking: $0) ?? ".") }
            )
        }

        package var base: File.Directory {
            guard let folder, folder.path != "." else { return File.Directory("/") }
            return folder
        }

        package func text(_ name: Swift.String) -> Swift.String? {
            input.isObject ? Swift.String(input[name] as JSON?) : nil
        }
    }
#endif

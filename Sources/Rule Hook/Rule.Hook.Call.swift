#if Command
    package import Byte
    package import JSON
    internal import Rule

    extension Rule.Hook {
        package struct Call {
            package let session: Swift.String?
            package let agent: Swift.String?
            package let event: Swift.String?
            package let tool: Swift.String
            package let input: JSON
            package let folder: Swift.String?

            package init(
                session: Swift.String?,
                agent: Swift.String?,
                event: Swift.String?,
                tool: Swift.String,
                input: JSON,
                folder: Swift.String?
            ) {
                self.session = session
                self.agent = agent
                self.event = event
                self.tool = tool
                self.input = input
                self.folder = folder
            }
        }
    }

    extension Rule.Hook.Call {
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
                folder: Swift.String(payload["cwd"] as JSON?)
            )
        }

        package func text(_ name: Swift.String) -> Swift.String? {
            input.isObject ? Swift.String(input[name] as JSON?) : nil
        }
    }
#endif

#if Command && !os(Windows)
    import File_System
    import JSON
    import Fleet
    import Fleet_Hook

    extension Fleet.Guard {
        func refusal(_ call: Fleet.Hook.Call) -> Swift.String? {
            if call.tool == "Bash", let command = call.text("command"), let denied = denied(command: command, in: call.folder ?? File.Directory("/")) {
                return "refused, as Claude Code's permissions.deny refuses it: " + denied
            }
            return reason(call)
        }
    }

    extension Fleet.Hook.Call {
        var vibe: Self {
            let names = ["write_file": "Write", "edit": "Edit", "bash": "Bash", "notebook_edit": "NotebookEdit"]
            let name = tool.hasPrefix("file_system.") ? Swift.String(tool.dropFirst("file_system.".count)) : tool
            return Self(session: session, agent: agent, event: event, tool: names[name] ?? tool, input: input, folder: folder)
        }
    }
#endif

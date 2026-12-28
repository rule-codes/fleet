#if Command && !os(Windows)
    package import File_System
    import JSON
    package import Rule
    package import Rule_Hook
    import Rule_Shell

    extension Rule.Guard {
        package func reason(command: Swift.String, in folder: File.Directory) -> Swift.String? {
            shell.runs(command, in: folder).lazy.compactMap { Resolution.reason($0, shell: shell) }.first
        }

        package func reason(_ call: Rule.Hook.Call) -> Swift.String? {
            for path in creations(call) {
                if let reason = Placement.reason(path) { return reason }
            }
            return resolution(call)
        }

        // swift-linter:disable:next raw concept
        // REASON: the path a tool call names may be no valid path, and it is judged by name all the same
        private func absolute(_ path: Swift.String, _ call: Rule.Hook.Call) -> Swift.String { shell.absolute(path, in: call.folder ?? File.Directory("/")) }

        private func creations(_ call: Rule.Hook.Call) -> [Swift.String] {
            let paths: [Swift.String] =
                switch call.tool {
                case "Write": [call.text("file_path")].compactMap(\.self)
                case "NotebookEdit": [call.text("notebook_path")].compactMap(\.self)

                case "apply_patch":
                    Self.patch(call).split(separator: "\n").compactMap { line in
                        ["*** Add File: ", "*** Move to: "].first(where: line.hasPrefix).map { Swift.String(line.dropFirst($0.count)) }
                    }

                default: []
                }
            return paths.map { absolute($0, call) }.filter { !Rule.Shell.Disk.holds(File.Path(checking: $0)) }
        }

        private static func patch(_ call: Rule.Hook.Call) -> Swift.String {
            call.text("patch") ?? call.text("input") ?? call.text("command") ?? ""
        }

        private func resolution(_ call: Rule.Hook.Call) -> Swift.String? {
            switch call.tool {
            case "Bash": return call.text("command").flatMap { reason(command: $0, in: call.folder ?? File.Directory("/")) }
            case "Edit": return edited(call, [call.input])
            case "MultiEdit": return edited(call, call.input["edits"].array ?? [])

            case "Write":
                guard let path = call.text("file_path").map({ absolute($0, call) }) else { return nil }
                return Resolution.reason(path: path, old: Rule.Shell.Disk.text(File.Path(checking: path)) ?? "", new: call.text("content") ?? "")

            case "apply_patch":
                let isTouched = Self.patch(call).split(separator: "\n").contains { $0.hasPrefix("*** ") && $0.hasSuffix("Package.resolved") }
                return isTouched ? Resolution.written : nil

            default: return nil
            }
        }

        private func edited(_ call: Rule.Hook.Call, _ edits: [JSON]) -> Swift.String? {
            guard let path = call.text("file_path").map({ absolute($0, call) }) else { return nil }
            let before = Rule.Shell.Disk.text(File.Path(checking: path)) ?? ""
            var after = before
            var old = ""
            var new = ""
            for edit in edits where edit.isObject {
                let replaced = Swift.String(edit["old_string"] as JSON?) ?? ""
                let replacement = Swift.String(edit["new_string"] as JSON?) ?? ""
                old += replaced + "\n"
                new += replacement + "\n"
                guard !replaced.isEmpty else { continue }
                after = after.replacing(replaced, with: replacement, maxReplacements: Swift.Bool(edit["replace_all"]) == true ? .max : 1)
            }
            return after == before
                ? Resolution.reason(path: path, old: old, new: new)
                : Resolution.reason(path: path, old: before, new: after)
        }
    }
#endif

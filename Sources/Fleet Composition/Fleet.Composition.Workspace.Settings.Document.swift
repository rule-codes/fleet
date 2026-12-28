#if Command
    internal import JSON
    internal import JSON_Macros
    internal import Fleet

    extension Fleet.Composition.Workspace.Settings {
        @Coded
        struct Document: Swift.Sendable, Swift.Equatable {
            let groups: [Fleet::Fleet.Composition.Workspace.Settings.Group]
            let omitted: [Fleet::Fleet.Composition.Workspace.Settings.Omission]
            let hosts: [Fleet::Fleet.Composition.Workspace.Settings.Host]
            let executables: [Fleet::Fleet.Composition.Workspace.Settings.Executable]
            let uncompiled: [Fleet::Fleet.Composition.Workspace.Settings.Uncompiled]
            let run: Swift.String
        }
    }
#endif

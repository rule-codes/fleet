#if Command && !os(Windows)
    import File_System
    import Guidance
    import Fleet
    import Fleet_Shell

    extension Fleet.Delivery.Store {
        private func folder(session: Swift.String, agent: Swift.String?) -> Swift.String {
            path("sessions", Fleet.Delivery.digest(session), agent.map(Fleet.Delivery.digest) ?? "main")
        }

        func first(_ id: Swift.String, session: Swift.String, agent: Swift.String?) -> Swift.Bool {
            let folder = folder(session: session, agent: agent)
            guard made(File.Path(checking: folder).map(File.Directory.init)) else { return false }
            do {
                try File(try File.Path(folder + "/" + Fleet.Delivery.digest(id)))
                    .write.atomic("", options: .init(strategy: .noClobber, durability: .none, permissions: .init(rawValue: 0o600)))
                return true
            } catch {
                return false
            }
        }

        func had(_ id: Swift.String, session: Swift.String, agent: Swift.String?) -> Swift.Bool {
            Fleet.Shell.Disk.holds(File.Path(checking: folder(session: session, agent: agent) + "/" + Fleet.Delivery.digest(id)))
        }

        func forget(session: Swift.String, agent: Swift.String?) { remove(File.Path(checking: folder(session: session, agent: agent))) }

        func record(_ part: Guidance.Fitting, isDelivered: Swift.Bool) {
            guard made(File.Path(checking: root).map(File.Directory.init)) else { return }
            do {
                try File(try File.Path(path("record")))
                    .write.append(
                        "\(part.id) \(part.version) \(isDelivered ? "delivered" : "not delivered")\n",
                        options: .init(permissions: .init(rawValue: 0o600))
                    )
            } catch {
                return
            }
        }
    }
#endif

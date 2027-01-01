#if Command
    import File_System
    import JSON
    import Product_Macro
    import Time
    import Fleet
    import Fleet_Reason

    extension Fleet.Application.Reasons {
        @Memberwise
        struct Question {
            let command: Swift.String
            let root: Swift.String
            let build: Swift.String
            var file: Swift.String = ""
            var repository: Swift.String = ""
            var claims: Swift.Set<Fleet::Fleet.Reason.Claim>
        }
    }

    extension Fleet.Application.Reasons.Question {
        typealias Reason = Fleet::Fleet.Reason
        typealias Listing = Fleet::Fleet.Reason.Listing
        typealias Slug = Fleet::Fleet.Repository.Slug
        typealias Asking = (_ repositories: [Slug], _ waits: [Swift.UInt8]) async throws(Fleet::Fleet.Error) -> Swift.String

        static let unread = "the reasons were not read"

        private var kept: Swift.String { "\(build.hasPrefix("/") ? build : "\(root)/\(build)")/reasons.json" }

        func own(asking: Asking = Fleet.Application.Reasons.asked) async throws(Fleet::Fleet.Error) -> [Reason] {
            try await all(below: [:], asking: asking).own
        }

        func all(
            below packages: [Swift.String: Swift.String],
            asking: Asking = Fleet.Application.Reasons.asked
        ) async throws(Fleet::Fleet.Error) -> (own: [Reason], below: [Swift.String: [Reason]]) {
            let given = try given()
            var tried: [Reason]?
            var named: Slug?
            if case .tried(let reasons) = given { tried = reasons } else { named = try await slug() }
            var slugs: [Swift.String: Slug] = [:]
            for (name, folder) in packages { slugs[name] = try await Self.fleet(at: folder) }
            let asked = ([named].compactMap(\.self) + slugs.sorted { $0.key < $1.key }.map(\.value)).reduce(into: [Slug]()) { asked, slug in
                if !asked.contains(slug) { asked.append(slug) }
            }
            let listing = try await listing(of: asked, given: given, asking: asking)
            func stated(_ slug: Slug?) -> [Reason] { slug.flatMap { listing[$0] }?.reasons ?? [] }
            let own = Reason.joined([try Fleet.Application.Reasons.read(in: root), tried ?? [], stated(named)])
            var below: [Swift.String: [Reason]] = [:]
            for (name, folder) in packages { below[name] = held(Reason.joined([recorded(in: folder), stated(slugs[name])])) }
            return (held(own), below)
        }

        func slug() async throws(Fleet::Fleet.Error) -> Slug {
            guard repository.isEmpty else {
                guard let slug = Slug(repository) else { throw .configuration("--repository \(repository) is no owner/name") }
                return slug
            }
            guard let slug = try await Fleet.Application.origin(of: root).flatMap(Slug.init(remote:)) else {
                throw .unmeasured("\(Self.unread): no origin names the repository of \(root); name it with --repository owner/name, or give a file with --reasons")
            }
            return slug
        }

        func named(stating isStated: Swift.Bool) async throws(Fleet::Fleet.Error) -> Slug? {
            if !isStated, case .tried = try given() { return nil }
            return try await slug()
        }

        private func held(_ reasons: [Reason]) -> [Reason] { reasons.filter { claims.contains($0.claim) } }

        private static func fleet(at folder: Swift.String) async throws(Fleet::Fleet.Error) -> Slug? {
            guard let slug = try await Fleet.Application.origin(of: folder).flatMap(Slug.init(remote:)) else { return nil }
            return Fleet.organizations.contains(slug.owner.lowercased()) ? slug : nil
        }

        private func recorded(in folder: Swift.String) -> [Reason] {
            do throws(Fleet::Fleet.Error) {
                return try Fleet.Application.Reasons.read(in: folder)
            } catch {
                Fleet.Application.Reasons.say("rule codes \(command): the reasons of \(folder) are not read: \(error)")
                return []
            }
        }

        func given() throws(Fleet::Fleet.Error) -> Given {
            guard !file.isEmpty else { return .nothing }
            let path = try Fleet.Application.Compose.path(file.hasPrefix("/") ? file : "\(root)/\(file)")
            let json = try Reason.json(parsing: try Fleet.Application.Rename.text(at: path))
            if let entries = json.array { return .tried(try Reason.list(entries)) }
            if json["repositories"].array != nil { return .answer(try Listing(json: json)) }
            guard let entries = json["reasons"].array else { throw .configuration("\(file) holds no list of reasons and no answer of rule.codes") }
            guard (Swift.Int(json["left"]) ?? 0) == 0 else { throw .configuration("\(file) holds a part of the reasons: \(Swift.Int(json["left"]) ?? 0) more were left out of the answer") }
            return .tried(try Reason.list(entries))
        }

        private func listing(of asked: [Slug], given: Given, asking: Asking) async throws(Fleet::Fleet.Error) -> Listing {
            var listing = Listing()
            if case .answer(let answer) = given { listing = answer }
            let missing = listing.lacking(asked)
            if !missing.isEmpty { for each in try await fetched(missing, asking: asking).repositories { listing.insert(each) } }
            let unknown = asked.filter { listing[$0]?.isKnown != true }
            guard unknown.isEmpty else {
                let names = unknown.map(\.description).joined(separator: ", ")
                throw .unmeasured(
                    "\(Self.unread): rule.codes does not know \(names), or it is private and was asked for without a sign-in; for a copy under another name give --repository owner/name, and for a private repository save the answer of the signed-in tool census_reasons and give it with --reasons"
                )
            }
            return listing
        }

        private func fetched(_ asked: [Slug], asking: Asking) async throws(Fleet::Fleet.Error) -> Listing {
            let earlier = held()
            let isKept = earlier.lacking(asked).isEmpty
            let answer: Listing
            do throws(Fleet::Fleet.Error) {
                answer = try Listing(json: try Reason.json(parsing: try await asking(asked, isKept ? [] : Fleet.Inventory.waits)))
                let lost = answer.lacking(asked)
                guard lost.isEmpty else { throw .configuration("the answer leaves out \(lost.map(\.description).joined(separator: ", "))") }
            } catch {
                guard isKept else { throw .unmeasured("\(Self.unread), and none are kept in \(kept): \(error)") }
                let read = asked.compactMap { earlier[$0]?.read }.min() ?? "an unknown moment"
                Fleet.Application.Reasons.say("rule codes \(command): the reasons are those kept from \(read), for rule.codes gave none now: \(error)")
                return earlier
            }
            try keep(answer, with: earlier)
            return answer
        }

        private func held() -> Listing {
            do throws(Fleet::Fleet.Error) {
                let path = try Fleet.Application.Compose.path(kept)
                guard File.System.Stat.exists(at: path) else { return Listing() }
                return try Listing(json: try Reason.json(parsing: try Fleet.Application.Rename.text(at: path)))
            } catch {
                Fleet.Application.Reasons.say("rule codes \(command): the kept reasons are not read: \(error)")
                return Listing()
            }
        }

        private func keep(_ answer: Listing, with earlier: Listing) throws(Fleet::Fleet.Error) {
            let read = Fleet.Application.Sweep.Claim.text(Swift.Int(Time.Instant.realtime().seconds))
            var kept = earlier
            for var repository in answer.repositories {
                repository.read = read
                kept.insert(repository)
            }
            try Fleet.Application.Compose.make(Fleet.Application.Sweep.Heads.directory(of: self.kept))
            try Fleet.Application.Compose.write(kept.json.serialize() + "\n", at: self.kept)
        }
    }
#endif

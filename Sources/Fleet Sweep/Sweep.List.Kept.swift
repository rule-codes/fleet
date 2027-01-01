#if Command
    package import JSON
    package import Fleet
    package import Sweep

    extension Sweep::Sweep.List {
        package struct Kept: Swift.Sendable {
            package private(set) var lines: [Line]

            package init(_ lines: [Line] = []) {
                self.lines = lines
            }
        }
    }

    extension Sweep::Sweep.List.Kept {
        static let most = 6

        package init(lines: [JSON]) throws(Fleet.Error) {
            var read: [Line] = []
            do throws(JSON.Error) {
                for line in lines { read.append(try Line(json: line)) }
            } catch {
                throw .configuration("a kept result of a list cannot be read: \(error)")
            }
            self.init(read)
        }

        package var text: Swift.String {
            get throws(JSON.Error) { try lines.map { line throws(JSON.Error) in try line.json.serialize() + "\n" }.joined() }
        }

        package func line(_ key: Swift.String, of repository: Fleet.Repository.Slug) -> Line? {
            lines.last { $0.key == key && $0.repository == repository }
        }

        package mutating func keep(_ new: [Line]) {
            for line in new {
                lines.removeAll { $0.key == line.key && $0.repository == line.repository }
                lines.append(line)
            }
            var held: [Fleet.Repository.Slug: [Line]] = [:]
            var recent: [Line] = []
            for line in lines.reversed() where held[line.repository, default: []].count < Self.most {
                held[line.repository, default: []].append(line)
                recent.append(line)
            }
            lines = recent.reversed()
        }
    }
#endif

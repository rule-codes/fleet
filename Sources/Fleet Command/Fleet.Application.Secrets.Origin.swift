#if Command
    import Fleet

    extension Fleet.Application.Secrets {
        struct Origin: Swift.Hashable {
            let folder: Swift.String
            let compiler: Swift.String?
        }
    }

    extension Fleet.Application.Secrets.Origin {
        var name: Swift.String { compiler ?? "a compiler its object files do not name" }
    }

    extension Fleet.Application.Secrets {
        static func folder(of object: Swift.String) -> Swift.String? {
            object.split(separator: "/").drop { $0 != "Intermediates.noindex" }.first { $0 == "Release" || $0.hasPrefix("Release-") }.map(Swift.String.init)
        }

        static func compiler(in object: [Swift.UInt8]) -> Swift.String? {
            guard let found = object.firstRange(of: Swift.Array("Swift version ".utf8)) else { return nil }
            return Swift.String(decoding: object[found.lowerBound...].prefix { (0x20..<0x7F).contains($0) }, as: Swift.UTF8.self)
        }
    }
#endif

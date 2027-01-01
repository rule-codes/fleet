#if Command && !os(Windows)
    import ISO_9945_Utility_Write
    public import Fleet

    extension Fleet {
        public struct Shell {
            public let home: Swift.String
            public let following: Following
            let table: ISO.`9945`.Utility.Write.Table

            public init(home: Swift.String, following: Following) {
                self.home = home
                self.following = following
                self.table = .extended
            }
        }
    }

    extension Fleet.Shell: Swift.Sendable {}
    extension Fleet.Shell: Swift.Equatable {}
    extension Fleet.Shell: Swift.Hashable {}
#endif

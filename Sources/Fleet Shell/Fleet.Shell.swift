#if Command && !os(Windows)
    import ISO_9945_Utility_Write
    package import Fleet

    extension Fleet {
        package struct Shell {
            package let home: Swift.String
            package let following: Following
            let table: ISO.`9945`.Utility.Write.Table

            package init(home: Swift.String, following: Following) {
                self.home = home
                self.following = following
                self.table = .extended
            }
        }
    }
#endif

#if Command
    import Fleet
    import Standard_Library_Extensions

    extension Fleet.Rename {
        struct Halves {
            let before: Swift.Substring
            let after: Swift.Substring

            init?(_ text: Swift.Substring, around separator: Swift.String) {
                guard let found = text.range(of: separator), text.startIndex <= found.lowerBound, found.upperBound <= text.endIndex
                else { return nil }
                self.before = text[..<found.lowerBound]
                self.after = text[found.upperBound...]
            }
        }
    }
#endif

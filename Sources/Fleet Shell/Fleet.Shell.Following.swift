#if Command && !os(Windows)
    public import Fleet

    extension Fleet.Shell {
        public enum Following {
            case stated
            case files
        }
    }

    extension Fleet.Shell.Following: Swift.Sendable {}
#endif

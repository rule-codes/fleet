#if Command && !os(Windows)
    internal import Rule

    extension Rule.Shell {
        package enum Following {
            case stated
            case files
        }
    }
#endif

#if Command && !os(Windows)
    internal import Fleet

    extension Fleet.Shell {
        package enum Following {
            case stated
            case files
        }
    }
#endif

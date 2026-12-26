#if Command && !os(Windows)
    package import Rule

    extension Rule.Shell {
        package enum Following {
            case stated
            case files
        }
    }
#endif

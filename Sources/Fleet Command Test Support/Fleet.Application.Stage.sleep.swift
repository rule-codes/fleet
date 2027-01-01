#if Command && !os(Windows)
    import Fleet

    extension Fleet.Application.Stage {
        package static let sleep = "#!/bin/sh\ncase \"$1\" in ?) exec /bin/sleep 0.$1 ;; *) exec /bin/sleep $(($1 / 10)) ;; esac\n"
    }
#endif

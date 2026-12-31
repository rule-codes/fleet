#if Command && !os(Windows)
    import Fleet

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        static let engine = """
            here=$(dirname "$0")/..
            case "$*" in
                *" show "*) cat "$here/resolved" 2> /dev/null && exit 0; [ -d "$here/resolved" ] && exit 1
                    echo '{"pins":[{"identity":"leaf","location":"https://github.com/acme/leaf.git","state":{"revision":"dddddddddddddddddddddddddddddddddddddddd"}}],"version":3}' ;;
                *.engine*" fetch "*) if [ -e "$here/unfetched" ]; then echo gone >&2; exit 1; fi ;;
                *" ls-tree "*) echo "$*" ;;
            esac
            """
    }
#endif

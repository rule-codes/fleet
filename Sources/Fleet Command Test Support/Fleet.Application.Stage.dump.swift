#if Command && !os(Windows)
    import Fleet

    extension Fleet.Application.Stage {
        package static let dump = #"""
            dump() {
                PATH=${PATH#*:}; export PATH
                kept="$TMPDIR/dump-$(cat Package*.swift | cksum | tr ' ' -)"
                if [ ! -e "$kept" ]; then
                    swift "$@" > "$kept.$$" || exit 1
                    sed "s|$PWD|@here@|g" "$kept.$$" > "$kept.$$.made"; mv "$kept.$$.made" "$kept"
                fi
                sed "s|@here@|$PWD|g" "$kept"; exit 0
            }
            """#
    }
#endif

#if Command && !os(Windows)
    import Fleet

    extension Fleet.Application.Stage {
        package static let events = #"""
            put() { printf "$@" >> "$events"; }
            begin() {
                put '{"kind":"test","payload":{"id":"%s/T.swift:1:1","kind":"function","name":"%s"},"version":0}\n' "$1" "${1##*/}"
                put '{"kind":"event","payload":{"instant":{"absolute":1},"kind":"testStarted","testID":"%s/T.swift:1:1"},"version":0}\n' "$1"
                echo "◇ Test ${1##*/} started."
            }
            finish() {
                put '{"kind":"event","payload":{"instant":{"absolute":%s},"kind":"testEnded","testID":"%s/T.swift:1:1"},"version":0}\n' "${2:-1}" "$1"
            }
            close() { put '{"kind":"event","payload":{"instant":{"absolute":9},"kind":"runEnded","messages":[]},"version":0}\n'; }
            pass() {
                for test; do begin "$test"; finish "$test"; echo "✔ Test ${test##*/} passed after 0.1 seconds."; done
            }
            fail() {
                begin "$1"
                put '{"kind":"event","payload":{"instant":{"absolute":1},"issue":{"isKnown":false},"kind":"issueRecorded","messages":[{"symbol":"fail","text":"no"}],"testID":"%s/T.swift:1:1"},"version":0}\n' "$1"
                finish "$1"; echo "✘ Test ${1##*/} failed after 0.1 seconds with 1 issue."
            }
            ran() { echo "✔ Test run with $1 tests in 1 suite passed after 0.1 seconds."; }
            """#
    }
#endif

#if Command && !os(Windows)
    import ISO_9945_Utility_Write

    extension ISO.`9945`.Utility.Write.Table {
        static var extended: Self {
            var table = Self.posix
            let stream = ISO.`9945`.Utility.Write.Rule(
                .operands(.every(.changed, script: ["-e", "-f"])),
                values: ["-e", "-f"],
                attached: ["-i"],
                required: ["-i", "--in-place"]
            )
            let shell = ISO.`9945`.Utility.Write.Rule(.text(option: "-c", options: .bash), values: ["-o", "-O"])
            table.rules["sed"] = stream
            table.rules["gsed"] = stream
            table.rules["perl"] = .init(
                .operands(.every(.changed, script: ["-e", "-E"])),
                values: ["-e", "-E"],
                attached: ["-i", "-I", "-M"],
                required: ["-i"]
            )
            table.rules["install"] = .init(.operands(.destination()), values: ["-m", "-o", "-g"])
            table.rules["swift-format"] = .init(
                .operands(.every(.changed, script: [])),
                values: ["--configuration", "--assume-filename"],
                required: ["-i", "--in-place"]
            )
            for name in ["bash", "zsh", "dash"] { table.rules[name] = shell }
            table.rules["xcrun"] = .init(.command(), values: ["--toolchain", "--sdk"])
            table.rules["sudo"] = .init(.command(assignments: true), values: ["-u", "-g"])
            table.rules["lane.sh"] = .init(.command())
            return table
        }
    }
#endif

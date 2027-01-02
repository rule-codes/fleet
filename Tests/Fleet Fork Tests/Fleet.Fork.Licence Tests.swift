#if Command
    import Fleet
    import Testing

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.Licence Tests` {
        typealias Licence = Fleet.Fork.Licence

        @Test(arguments: [
            ("MIT License\n\nPermission is hereby granted, free of charge, to any person\nobtaining a copy. The above copyright notice and this permission notice", "MIT"),
            ("                                 Apache License\n                           Version 2.0, January 2004", "Apache 2.0"),
            ("Redistributions of source code must retain it.\n2. Redistributions in binary form must reproduce it.", "BSD"),
            ("Permission to use, copy, modify, and/or distribute this software for any\npurpose with or without fee is hereby granted, provided that", "ISC"),
            ("The origin of this software must not be misrepresented. Altered source versions must be plainly marked as such", "zlib"),
            ("This is free and unencumbered software released into the public domain.", "Unlicense"),
            ("Creative Commons Legal Code\n\nCC0 1.0 Universal", "CC0"),
        ])
        func `a licence that qualifies is known by its own words, whatever its line breaks`(text: Swift.String, name: Swift.String) {
            #expect(Licence(text: text) == .qualifying(name))
            #expect(Licence(text: text).refusal == nil)
        }

        @Test(arguments: [
            ("GNU GENERAL PUBLIC LICENSE\nVersion 3", "GPL"),
            ("GNU LESSER GENERAL PUBLIC LICENSE\nVersion 3, which adds to the GNU General Public License", "LGPL"),
            ("GNU AFFERO GENERAL PUBLIC LICENSE", "AGPL"),
        ])
        func `a copyleft licence is refused by its name`(text: Swift.String, name: Swift.String) {
            #expect(Licence(text: text) == .refused(name))
            #expect(Licence(text: text).refusal?.contains("never forked") == true)
        }

        @Test func `MPL 2.0 and a custom text are a question for the owner, and no licence is refused`() {
            let mozilla = Licence(text: "Mozilla Public License Version 2.0\n\"Secondary License\" means the GNU General Public License, Version 2.0")
            #expect(mozilla == .custom("MPL 2.0"))
            #expect(mozilla.refusal?.contains("ask the owner") == true)
            #expect(Licence(text: "You may use this code on weekends.") == .custom("a custom text"))
            #expect(Licence(text: " \n") == .absent)
            #expect(Licence(text: nil) == .absent)
        }

        @Test func `a licence that adds to another is a question, and one beside a copyleft licence too`() {
            let mit = "Permission is hereby granted, free of charge, to any person obtaining a copy. The above copyright notice and this permission notice"
            #expect(Licence(text: "Mozilla Public License 1.1") == .custom("MPL"))
            #expect(Licence(text: "Commons Clause License Condition. \(mit)") == .custom("a licence with the Commons Clause"))
            #expect(Licence(text: "\(mit) GNU General Public License") == .custom("MIT beside GPL"))
            #expect(Licence(text: "\(mit) CC0 1.0 Universal") == .qualifying("MIT, CC0"))
            #expect(Licence.absent.refusal == "it has no licence, and a package without one is never forked (F1)")
        }
    }
#endif

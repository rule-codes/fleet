#if Command
    internal import Fleet

    extension Fleet.Trap {
        enum Standard {}
    }

    extension Fleet.Trap.Standard {
        static var total: Swift.Set<Swift.String> {
            [
                "==", "!=", "<", ">", "<=", ">=", "&&", "||", "!", "??", "~=", "===", "!==", "&", "|", "^", "~", "<<", ">>", "&+", "&-", "&*",
                "&<<", "&>>", "&=", "|=", "^=", "&+=", "&-=", "&*=", "&<<=", "&>>=",
                "count", "isEmpty", "first", "last", "indices", "startIndex", "endIndex", "utf8", "utf16", "unicodeScalars", "description",
                "debugDescription", "hashValue", "isZero", "magnitude", "isASCII", "isNumber", "isLetter", "isWhitespace", "isNewline",
                "isUppercase", "isLowercase", "isHexDigit", "isWholeNumber", "asciiValue", "wholeNumberValue", "hexDigitValue", "value", "keys",
                "values", "underestimatedCount", "capacity", "rawValue", "isFinite", "isNaN", "isInfinite", "bitWidth", "nonzeroBitCount",
                "leadingZeroBitCount", "trailingZeroBitCount", "byteSwapped", "bigEndian", "littleEndian", "bitPattern", "significand",
                "exponent", "lazy", "isContiguousUTF8", "properties", "isAlphabetic", "isWhitespace", "max", "min", "zero", "pi", "infinity",
                "nan", "ulp", "isNormal", "sign", "allCases", "self",
                "append", "contains", "hasPrefix", "hasSuffix", "firstIndex", "lastIndex", "firstRange", "ranges", "map", "compactMap", "flatMap", "filter", "reduce",
                "forEach", "sorted", "sort", "reversed", "reverse", "enumerated", "zip", "joined", "split", "allSatisfy", "starts",
                "elementsEqual", "lexicographicallyPrecedes", "insert", "remove", "popLast", "popFirst", "removeAll", "union",
                "intersection", "subtracting", "symmetricDifference", "formUnion", "reserveCapacity", "formSymmetricDifference", "formIntersection", "subtract", "isSubset", "isSuperset",
                "isStrictSubset", "isDisjoint", "updateValue", "removeValue", "merge", "merging", "combine", "hash", "shuffled",
                "randomElement", "lowercased", "uppercased", "print", "debugPrint", "swap", "isMultiple", "signum", "mapValues",
                "compactMapValues", "withUnsafeBufferPointer", "withUnsafeMutableBufferPointer", "withUnsafeBytes",
                "withUnsafeMutableBytes", "withContiguousStorageIfAvailable", "withUTF8", "withUTF8Buffer", "withCString", "withLock", "drop", "addingReportingOverflow",
                "subtractingReportingOverflow", "multipliedReportingOverflow", "dividedReportingOverflow", "multipliedFullWidth",
                "partitioningIndex", "partition", "difference", "distance", "readLine", "rounded", "squareRoot", "truncatingRemainder",
                "isEqual", "makeIterator", "next", "appendInterpolation", "appendLiteral", "success", "failure", "some", "none",
                "assumingMemoryBound", "withCheckedContinuation", "withCheckedThrowingContinuation", "withUnsafeContinuation",
                "withTaskCancellationHandler", "withThrowingTaskGroup", "withTaskGroup", "withDiscardingTaskGroup", "addTask", "cancelAll",
                "waitForAll", "yield", "finish", "now", "<<=", ">>=", "encode", "decode", "encodeIfPresent", "decodeIfPresent", "container", "dataCorruptedError", "asUnownedSerialExecutor",
                "isCancelled", "take", "minimum", "maximum", "deallocate", "duration",
                "cancel",
                "checkCancellation", "_overrideLifetime", "encodeAtomicRepresentation", "decodeAtomicRepresentation",
            ]
        }

        static var markers: Swift.Set<Swift.String> { ["s:s8CopyableP", "s:s9EscapableP", "s:s8SendableP", "s:s15BitwiseCopyableP"] }

        static var bounds: Swift.Set<Swift.String> { ["startIndex", "endIndex", "index", "formIndex", "indices", "count", "distance", "underestimatedCount"] }

        static let answered: Swift.Set<Swift.String> = requirements.union([
            "startIndex", "endIndex", "index", "subscript", "count", "isEmpty", "indices", "underestimatedCount", "rawValue", "allCases", "id",
            "hashValue", "description", "debugDescription", "customMirror", "zero", "magnitude", "words", "min", "max", "bitWidth", "isSigned",
            "trailingZeroBitCount", "leadingZeroBitCount", "nonzeroBitCount", "byteSwapped", "littleEndian", "bigEndian", "wrappedValue",
            "projectedValue", "now", "minimumResolution",
        ])

        static var values: [Swift.String: Fleet.Trap.Interval] {
            ["asciiValue": .init(0, 127), "hexDigitValue": .init(0, 15)]
        }

        static var suspends: Swift.Set<Swift.String> {
            ["withCheckedContinuation", "withCheckedThrowingContinuation", "withUnsafeContinuation", "withUnsafeThrowingContinuation"]
        }

        static func synchronized(_ usr: Swift.String, _ name: Swift.String) -> Swift.Bool {
            let names: Swift.Set<Swift.String> = [
                "init", "load", "store", "exchange", "compareExchange", "weakCompareExchange", "wrappingAdd", "wrappingSubtract",
                "bitwiseAnd", "bitwiseOr", "bitwiseXor", "logicalAnd", "logicalOr", "logicalXor", "min", "max", "withLock",
                "withLockIfAvailable",
            ]
            return usr.hasPrefix("s:15Synchronization") && names.contains(name)
        }

        static var countTaking: Swift.Set<Swift.String> {
            ["prefix", "suffix", "dropFirst", "dropLast"]
        }

        static var removing: Swift.Set<Swift.String> {
            ["removeLast", "removeFirst"]
        }

        static var arithmetic: Swift.Set<Swift.String> {
            ["+", "-", "*", "/", "%", "+=", "-=", "*=", "/=", "%="]
        }

        static var comparisons: Swift.Set<Swift.String> {
            ["==", "!=", "<", ">", "<=", ">="]
        }

        static var traps: [Swift.String: Fleet.Trap.Kind] {
            [
                "fatalError": .fatal, "preconditionFailure": .precondition, "precondition": .precondition, "assert": .assertion,
                "assertionFailure": .assertion,
            ]
        }

        static func demands(_ usr: Swift.String, _ name: Swift.String, _ labels: [Swift.String]) -> Swift.Bool {
            if usr.hasPrefix("s:SF") || usr.hasPrefix("s:SB") { return false }
            switch name {
            case "init": return labels == [""] && usr.hasPrefix("s:Sz")
            case "insert": return labels.last == "at"

            case "index", "formIndex", "subscript", "remove", "removeFirst", "removeLast", "removeSubrange", "replaceSubrange", "swapAt",
                "advanced", "distance", "duration", "negate", "quotientAndRemainder", "dividingFullWidth":
                return !usr.hasPrefix("s:Sh") && !usr.hasPrefix("s:s10SetAlgebra")

            default: return arithmetic.contains(name)
            }
        }

        static var requirements: Swift.Set<Swift.String> {
            let names: Swift.Set<Swift.String> = [
                "hash", "encode", "next", "makeIterator", "makeAsyncIterator", "formIndex", "distance", "advanced", "append", "insert", "remove",
                "removeFirst", "removeLast", "removeSubrange", "removeAll", "replaceSubrange", "reserveCapacity", "swapAt", "partition", "reverse",
                "negate", "quotientAndRemainder", "isMultiple", "signum", "addingReportingOverflow", "subtractingReportingOverflow",
                "multipliedReportingOverflow", "dividedReportingOverflow", "remainderReportingOverflow", "multipliedFullWidth", "dividingFullWidth",
                "round", "formRemainder", "formTruncatingRemainder", "formSquareRoot", "addProduct", "isEqual", "isLess", "isLessThanOrEqualTo",
                "isTotallyOrdered", "contains", "union", "intersection", "symmetricDifference", "update", "formUnion", "formIntersection",
                "formSymmetricDifference", "subtracting", "subtract", "isSubset", "isDisjoint", "isSuperset", "write", "appendLiteral",
                "appendInterpolation", "duration", "sleep", "enqueue", "asUnownedSerialExecutor", "asUnownedTaskExecutor", "isSameExclusiveExecutionContext",
                "checkIsolated", "isIsolatingCurrentContext", "withContiguousStorageIfAvailable", "withContiguousMutableStorageIfAvailable",
                "encodeAtomicRepresentation", "decodeAtomicRepresentation", "relative", "run", "stop", "callAsFunction", "dynamicallyCall",
                "unkeyedContainer", "singleValueContainer", "container", "superEncoder", "superDecoder", "nestedContainer", "nestedUnkeyedContainer",
                "encodeNil", "decodeNil", "decode", "encodeIfPresent", "decodeIfPresent",
            ]
            return names.union(arithmetic).union(comparisons).union(["~=", "...", "..<", "&+", "&-", "&*", "<<", ">>", "&<<", "&>>", "<<=", ">>=", "&", "|", "^", "~"])
                .union(["&=", "|=", "^=", "&<<=", "&>>=", "&+=", "&-=", "&*=", "!"])
        }

        static func syntax(_ usr: Swift.String, _ name: Swift.String) -> Swift.Bool {
            let modules = ["s:11SwiftSyntax", "s:11SwiftParser", "s:18SwiftParserBuilder", "s:18SwiftSyntaxBuilder", "s:14SwiftOperators"]
            return name != "cast" && modules.contains { usr.hasPrefix($0) }
        }

        static func data(_ usr: Swift.String, _ name: Swift.String, _ labels: [Swift.String]) -> Swift.Bool {
            ["s:10Foundation4DataV", "s:20FoundationEssentials4DataV"].contains(where: usr.hasPrefix)
                && (name == "append" || name == "init" && !labels.contains("count") && !labels.contains("capacity"))
        }

        static func counted(_ name: Swift.String, _ labels: [Swift.String]) -> Swift.Int? {
            switch name {
            case "extracting", "_mutatingExtracting", "_consumingExtracting":
                labels.count == 1 && ["first", "last", "droppingFirst", "droppingLast"].contains(labels[0]) ? 0 : nil

            case "repeatElement": labels == ["", "count"] ? 1 : nil
            case "withUnsafeTemporaryAllocation", "withTemporaryAllocation": labels.prefix(2) == ["of", "capacity"] ? 1 : nil
            default: nil
            }
        }

        static func outside(_ usr: Swift.String) -> Swift.Bool {
            let library = [
                "s:s6HasherV8finalize", "s:s9UnmanagedV12passRetained", "s:s9UnmanagedV14passUnretained", "s:s9UnmanagedV8toOpaque",
                "s:s9UnmanagedV10fromOpaque", "s:s20withExtendedLifetime", "s:s6ResultOsRi_zRi0_zrlE3get", "s:s9_typeName_9qualified",
                "s:s17withUnsafePointer2to", "s:s24withUnsafeMutablePointer2to", "s:s13ManagedBufferCsRi__rlE34withUnsafeMutablePointerToElements",
                "s:s25isKnownUniquelyReferenced", "s:s8exchange_4with", "s:s8sequence5first4next", "s:Sb6toggle", "s:Sa20isTriviallyIdentical2to",
                "s:Sn7clamped2to", "s:SN7clamped2to", "s:s13DecodingErrorO", "s:s13EncodingErrorO", "s:12_Concurrency21withUnsafeCurrentTask4body",
                "s:ScS10makeStream2of15bufferingPolicy", "s:ScS_15bufferingPolicy", "s:ScS12ContinuationV15BufferingPolicyO", "s:16SwiftDiagnostics9MessageIDV6domain2id",
                "s:SS11SwiftParserE07isValidA10Identifier3for",
                "s:16SwiftDiagnostics10DiagnosticV4node8position7message", "s:17SwiftSyntaxMacros21MacroExpansionContextP8diagnose",
                "s:12_Concurrency9TaskLocalC9withValue", "s:17SwiftSyntaxMacros26MacroExpansionErrorMessageVyACSScfc",
            ]
            if library.contains(where: usr.hasPrefix) || numeric.contains(usr) { return true }
            guard let module = ["s:20FoundationEssentials", "s:10Foundation"].first(where: usr.hasPrefix) else {
                return usr.hasPrefix("s:SS20FoundationEssentialsE4data5using") || usr.hasPrefix("s:SS10FoundationE4data5using")
            }
            let members = [
                "8CalendarV10identifier", "8CalendarV15isDateInWeekend", "8CalendarV10startOfDay3for", "8CalendarV6isDate_11inSameDayAs",
                "8CalendarV9component_4from", "8CalendarV12dateInterval2of3for", "14DateComponentsV8calendar8timeZone",
                "14DateComponentsV8setValue_3for", "14DateComponentsV5value3for", "4DateV1loi", "10CocoaErrorV_8userInfo", "11JSONEncoderCACycfc",
                "11JSONDecoderCACycfc", "8NSNumberC5valueAC", "6NSNullCACycfc", "14NSMutableArrayCACycfc", "19NSMutableDictionaryCACycfc",
                "12UserDefaultsC6object6forKey",
            ]
            return members.contains { usr.dropFirst(module.count).hasPrefix($0) }
        }

        private static let numeric: Swift.Set<Swift.String> = {
            let functions = [
                "getpid", "getppid", "getuid", "geteuid", "getgid", "getegid", "getpgid", "getpgrp", "setpgid", "getsid", "setsid", "gettid",
                "close", "dup", "dup2", "lseek", "fsync", "fdatasync", "syncfs", "ftruncate", "fchmod", "fchown", "fchdir", "umask", "flock",
                "sysconf", "fpathconf", "isatty", "listen", "shutdown", "socket", "tcgetpgrp", "tcsetpgrp", "tcdrain", "tcflush", "tcflow",
                "tcsendbreak", "posix_fallocate", "posix_fadvise", "epoll_create1", "eventfd", "inotify_init1", "inotify_rm_watch",
                "timerfd_create", "sched_yield", "sched_get_priority_max", "sched_get_priority_min", "mlockall", "munlockall", "getpagesize",
                "gai_strerror", "pthread_self",
            ]
            let control = ["5Glibc", "4Musl"].flatMap { library in ["ADtF", "A2DtF"].map { "s:\(library)5fcntlys5Int32VAD_\($0)" } }
            return .init(functions.map { "c:@F@\($0)" } + control)
        }()

        static func declares(_ usr: Swift.String) -> Swift.Bool {
            usr.hasPrefix("s:s") || usr.hasPrefix("s:S") || usr.hasPrefix("s:12_Concurrency")
        }
    }
#endif

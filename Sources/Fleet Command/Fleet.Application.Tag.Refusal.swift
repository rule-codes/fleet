#if Command
    import Fleet

    extension Fleet.Application.Tag {
        struct Refusal: Swift.Error {
            var text: Swift.String
        }
    }
#endif

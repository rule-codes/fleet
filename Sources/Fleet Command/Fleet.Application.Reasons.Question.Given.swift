#if Command
    import Fleet
    import Fleet_Reason

    extension Fleet.Application.Reasons.Question {
        enum Given {
            case nothing
            case tried([Reason])
            case answer(Listing)
        }
    }
#endif

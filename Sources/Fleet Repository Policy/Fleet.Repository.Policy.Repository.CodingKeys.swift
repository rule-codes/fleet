#if Command
    internal import Fleet

    extension Fleet.Repository.Policy.Repository {
        enum CodingKeys: String, CodingKey {
            case id
            case name
            case fullName = "full_name"
            case visibility
            case archived
            case disabled
            case fork
            case size
        }
    }
#endif

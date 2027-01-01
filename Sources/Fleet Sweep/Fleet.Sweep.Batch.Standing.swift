#if Command
    import Fleet
    import Sweep

    extension Fleet.Sweep.Batch {
        enum Standing: Swift.Equatable {
            case passes
            case fails
            case unproven
            case apart
        }
    }

    extension Fleet.Sweep.Batch.Standing {
        init(_ result: Sweep::Sweep.Result?) {
            self =
                switch result?.state {
                case .green?: result?.proves == true ? .passes : .unproven
                case .red?: result?.unstable?.isEmpty == false ? .unproven : .fails
                case .notbuilt?: .fails
                case .offplatform?, .empty?: .apart
                case .excepted?, .notrun?, nil: .unproven
                }
        }
    }
#endif

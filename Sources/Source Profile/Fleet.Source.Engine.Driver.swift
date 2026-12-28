#if Command
    extension Fleet.Source.Engine {
        package struct Driver: Sendable {
            package let id: ID
            package let measure: @Sendable (Fleet::Fleet.Source.Subject, Fleet::Fleet.Source.Profile.Engine) async -> Fleet::Fleet.Source.Measurement
            package let repair: @Sendable (Fleet::Fleet.Source.Subject, Fleet::Fleet.Source.Profile.Engine) async -> Fleet::Fleet.Source.Repair.Proposal

            package init(
                id: ID,
                measure:
                    @escaping @Sendable (
                        Fleet::Fleet.Source.Subject,
                        Fleet::Fleet.Source.Profile.Engine
                    ) async -> Fleet::Fleet.Source.Measurement,
                repair:
                    @escaping @Sendable (
                        Fleet::Fleet.Source.Subject,
                        Fleet::Fleet.Source.Profile.Engine
                    ) async -> Fleet::Fleet.Source.Repair.Proposal
            ) {
                self.id = id
                self.measure = measure
                self.repair = repair
            }
        }
    }
#endif

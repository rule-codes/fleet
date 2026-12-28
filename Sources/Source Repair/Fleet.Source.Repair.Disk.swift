#if Command
    import Product_Macro

    extension Fleet.Source.Repair {
        @Memberwise
        package struct Disk: Sendable {
            package let exists: @Sendable (Swift.String) -> Swift.Bool
            package let read: @Sendable (Swift.String) -> Result<[UInt8], Fleet::Fleet.Source.Reason>
            package let write: @Sendable (Swift.String, [UInt8]) -> Result<Void, Fleet::Fleet.Source.Reason>
            package let move: @Sendable (Swift.String, Swift.String) -> Result<Void, Fleet::Fleet.Source.Reason>
            package let delete: @Sendable (Swift.String) -> Result<Void, Fleet::Fleet.Source.Reason>
        }
    }
#endif

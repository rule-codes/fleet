#if Command
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Baseline {}
    }

    extension Fleet.Repository.Policy.Baseline {
        public static func finding(in row: Fleet.Inventory.Row) -> Swift.String? {
            guard row.kind == "fork", row.baseline?.isEmpty != false else { return nil }
            let version = row.matches.map { " of \($0), the version it matches" } ?? ""
            return "census states no baseline\(version): state the untouched upstream commit with its version (census_state, baseline) before the fork is gutted"
        }
    }
#endif

# rule

Use this package when you need the rule command: compose a package over checkouts, lint it with the fleet's rules, and run the fleet's checks.

Class: control.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/fleet", branch: "main")`
- `.product(name: "Fleet", package: "fleet")`
- `.product(name: "Fleet Checkout", package: "fleet")`
- `.product(name: "Fleet Repository Policy", package: "fleet")`

## Products

- `Fleet` (library)
- `Fleet Checkout` (library)
- `Fleet Repository Policy` (library)

## Traits

- `Command`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Fleet

- `Fleet` (enum)
- `Fleet.Application` (enum)
- `Fleet.CI` (enum)
- `Fleet.Error` (enum)
- `Fleet.Inventory` (struct)
- `Fleet.Inventory.Row` (struct)
- `Fleet.Kind` (enum)
- `Fleet.Repository` (enum)
- `Fleet.Repository.Coordinate` (struct)
- `Fleet.Repository.Layer` (enum)
- `Fleet.Repository.Name` (enum)
- `Fleet.Repository.Slug` (struct)
- `Fleet.Repository.Standing` (struct)
- `Fleet.Repository.Standing.Upstream` (struct)
- `Fleet.Roles` (struct)
- `Fleet.Source` (enum)
- `Fleet.Source.Kind` (enum)

### Fleet_Checkout

- `Fleet.Checkout` (struct)
- `Fleet.Checkout.Key` (enum)

### Fleet_Compare

- `Fleet.Compare` (enum)

### Fleet_Repository_Policy

- `Fleet.Repository.Policy` (enum)
- `Fleet.Repository.Policy.Branch` (enum)
- `Fleet.Repository.Policy.Branch.Finding` (struct)
- `Fleet.Repository.Policy.Decision` (enum)
- `Fleet.Repository.Policy.Exclusion` (enum)
- `Fleet.Repository.Policy.Index` (enum)
- `Fleet.Repository.Policy.Index.Finding` (struct)
- `Fleet.Repository.Policy.Manifest` (struct)
- `Fleet.Repository.Policy.Manifest.Document` (struct)
- `Fleet.Repository.Policy.Manifest.Error` (enum)
- `Fleet.Repository.Policy.Name` (enum)
- `Fleet.Repository.Policy.Prose` (enum)
- `Fleet.Repository.Policy.Prose.Admitted` (enum)
- `Fleet.Repository.Policy.Reporting` (enum)
- `Fleet.Repository.Policy.Repository` (struct)
- `Fleet.Repository.Policy.Support` (enum)
- `Fleet.Repository.Policy.Support.Finding` (struct)
- `Fleet.Repository.Policy.Symlink` (enum)
- `Fleet.Repository.Policy.Symlink.Error` (enum)
- `Fleet.Repository.Policy.Symlink.Finding` (struct)
- `Fleet.Repository.Policy.Tooling` (enum)
- `Fleet.Repository.Policy.Tracked` (enum)
- `Fleet.Repository.Policy.Tracked.Admitted` (enum)

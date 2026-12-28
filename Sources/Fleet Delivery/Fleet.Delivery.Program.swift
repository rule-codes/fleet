#if Command && !os(Windows)
    package import Byte
    package import Fleet
    package import Fleet_Hook

    extension Fleet.Delivery {
        package struct Program {
            let hook: Hook

            package init(hook: Hook) { self.hook = hook }
        }
    }

    extension Fleet.Delivery.Program {
        package func run(_ arguments: [Swift.String], input: () -> [Byte]) -> Fleet.Hook.Outcome {
            if let text = arguments.last, arguments == ["back", text] {
                guard let version = hook.store.back(text) else {
                    return .init(output: "This machine holds no earlier version of \(text).\n", status: 1)
                }
                return .init(output: "\(text) is shown in version \(version) until rule.codes serves another.\n")
            }
            switch arguments.first {
            case "hook": return .init(output: Fleet.Hook.Call(input()).flatMap(hook.answer)?.text ?? "")

            case "off":
                hook.store.off()
                return .init(output: "Off for every session on this machine, from its next call. `guidance-delivery on` switches it on.\n")

            case "on":
                hook.store.on()
                return .init(output: "On.\n")

            case "status": return .init(output: hook.store.isOff ? "off\n" : "on\n")

            default:
                return .init(output: "usage: guidance-delivery off | on | status | back <text> | hook\n", status: arguments.isEmpty ? 0 : 2)
            }
        }
    }
#endif

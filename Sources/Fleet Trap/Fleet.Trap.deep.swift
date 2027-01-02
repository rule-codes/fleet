#if Command
    internal import Kernel_Thread
    internal import Fleet

    extension Fleet.Trap {
        static func deep<Value>(_ body: () -> Value) -> Value {
            var value: Value?
            withoutActuallyEscaping(body) { body in
                // SAFETY: the thread alone writes `value`, and it is read only after the join.
                nonisolated(unsafe) let read = { value = body() }
                do throws(Kernel.Thread.Error) {
                    let thread = try Kernel.Thread.spawn(.init(stack: .init(size: 67_108_864))) { unsafe read() }
                    do throws(Kernel.Thread.Error) { try thread.join() } catch {}
                } catch {}
            }
            return value ?? body()
        }
    }
#endif

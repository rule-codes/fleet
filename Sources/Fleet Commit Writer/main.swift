import Process
import Process_Current

guard let writer = Writer([Swift.String](Swift.CommandLine.arguments.dropFirst())) else {
    print(Writer.usage)
    Process.Exit.normal(2)
}
Process.Exit.normal(writer.run { print($0) })

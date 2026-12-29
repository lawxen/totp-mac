import AppKit
import Darwin
import Foundation
import TotpCore

let cliArguments = Array(CommandLine.arguments.dropFirst())
let invokedFromTerminal = isatty(STDIN_FILENO) != 0 || isatty(STDOUT_FILENO) != 0
let launchedFromBundle = CommandLine.arguments.first?
    .contains(".app/Contents/MacOS/") == true
if TotpCLI.shouldHandle(cliArguments)
    || (cliArguments.isEmpty && (!launchedFromBundle || invokedFromTerminal)) {
    let output = TotpCLI.run(arguments: cliArguments)
    if !output.standardOutput.isEmpty {
        FileHandle.standardOutput.write(Data(output.standardOutput.utf8))
    }
    if !output.standardError.isEmpty {
        FileHandle.standardError.write(Data(output.standardError.utf8))
    }
    exit(output.exitCode)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()

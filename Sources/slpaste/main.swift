import Foundation
import SLPasteCore

let isTTY = isatty(STDOUT_FILENO) == 1
let parsed = parseCLIArgs(CommandLine.arguments, isTTY: isTTY)

if parsed.showHelp {
    fputs(usageText() + "\n", stderr)
    exit(0)
}

if parsed.showVersion {
    print(slpasteVersion)
    exit(0)
}

let sleeper = RunLoopSleeper()
let app = SLPasteApp(
    workspace: SystemWorkspace(),
    accessibility: SystemAccessibility(),
    pasteboard: SystemPasteboard(),
    input: SystemInput(sleeper: sleeper, keyDelay: parsed.config.keyDelay),
    sleeper: sleeper
)

let result = app.run(config: parsed.config)
if let text = result.text, let data = text.data(using: .utf8) {
    FileHandle.standardOutput.write(data)
}
exit(result.exitCode)

import AudioRouteCore
import Foundation

private let usage = """
Usage: AudioRoute <command> [option]

Commands:
  list                  List output devices
  status                Show the default output and HDMI state
  set <name|uid>        Switch the default output now
  watch [name|uid]      Keep HDMI selected while it is connected

Environment:
  SETTLE_SECONDS        Debounce for hot-plug events (default 5)
  SAFETY_SECONDS        Re-check interval while idle (default 10, 0 disables)
"""

private func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data(("AudioRoute: \(message)\n").utf8))
    exit(code)
}

private func printDevices() {
    let devices = AudioDevices.outputs()
    let current = CoreAudio.defaultOutput()
    for device in devices {
        let mark = device.id == current ? "  [default]" : ""
        let channels = CoreAudio.outputChannels(device.id)
        print("\(device.name) [\(device.uid)] \(device.transportName), \(channels)ch\(mark)")
    }
}

private func printStatus() {
    let current = AudioDevices.defaultOutput()
    let hdmi = AudioDevices.hdmiOutput()
    print("Default: \(current?.name ?? "unknown")")
    print("HDMI: \(hdmi?.name ?? "not connected")")
}

private func switchOutput(_ query: String) {
    guard let target = AudioDevices.find(query) else {
        fail("No output matching '\(query)'. Run `AudioRoute list` first.")
    }
    do {
        try CoreAudio.setDefaultOutput(target.id)
        print("Default: \(target.name)")
    } catch {
        fail("Switch failed: \(error)")
    }
}

private func watch(_ query: String?) {
    let fallback: OutputDevice
    if let query {
        guard let found = AudioDevices.find(query) else {
            fail("No output matching '\(query)'. Run `AudioRoute list` first.")
        }
        fallback = found
    } else {
        guard let builtIn = AudioDevices.builtInFallback() else {
            fail("No non-HDMI output device found.")
        }
        fallback = builtIn
    }

    let environment = ProcessInfo.processInfo.environment
    let settle = environment["SETTLE_SECONDS"].flatMap(Double.init) ?? 5
    let safety = environment["SAFETY_SECONDS"].flatMap(Double.init) ?? 10
    let options = WatchOptions(
        fallbackQuery: query,
        settleSeconds: max(1, settle),
        safetyInterval: max(0, safety)
    )

    do {
        let watcher = try RouteWatcher(fallback: fallback, options: options)
        watcher.start()
    } catch {
        fail("\(error)")
    }
}

private let arguments = CommandLine.arguments
private let command = arguments.count > 1 ? arguments[1] : "list"

switch command {
case "list":
    printDevices()
case "status":
    printStatus()
case "set":
    guard arguments.count > 2 else { fail("Usage: AudioRoute set <name|uid>", code: 64) }
    switchOutput(arguments[2])
case "watch":
    watch(arguments.count > 2 ? arguments[2] : nil)
case "-h", "--help", "help":
    print(usage)
default:
    fail(usage, code: 64)
}

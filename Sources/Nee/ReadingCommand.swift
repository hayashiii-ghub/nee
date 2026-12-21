import Foundation

enum ReadingCommand: Equatable {
    case speak(String)
    case speakIfIdle(String)
    case pause
    case resume
    case stop
    case status

    static let usage = """
    nee --help     Show help for all commands
    nee speak "Text to read aloud"
    nee speak -    Read UTF-8 text from standard input
    nee speak --if-idle -    Read from stdin only when idle (reading or skipped)
    nee pause      Pause reading
    nee resume     Continue from the paused position
    nee stop       Stop reading
    nee status     Show the current activity
    \(AgentTools.usage)
    """
    private static let helpFlags = ["--help", "-h"]
    private static let name = "work.hayashigoto.nee.reading.\(getuid())"
    private static let limit = 1_048_576

    init?(arguments: [String], input: () -> Data) {
        switch arguments {
        case ["pause"]: self = .pause
        case ["resume"]: self = .resume
        case ["stop"]: self = .stop
        case ["status"]: self = .status
        default:
            let ifIdle = arguments.count == 3 && arguments[1] == "--if-idle"
            guard arguments.first == "speak", let value = arguments.last, !Self.helpFlags.contains(value),
                  ifIdle || (arguments.count == 2 && value != "--if-idle") else { return nil }
            let data = value == "-" ? input() : Data(value.utf8)
            guard data.count <= Self.limit, let text = String(data: data, encoding: .utf8),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self = ifIdle ? .speakIfIdle(text) : .speak(text)
        }
    }

    static func runIfRequested(_ arguments: [String], portName: String = name) -> Int32? {
        guard let verb = arguments.first else { return nil }
        // Launch Services may pass its own options when opening the menu bar app.
        guard !verb.hasPrefix("-") || helpFlags.contains(verb) else { return nil }
        if arguments.contains(where: helpFlags.contains) { print(usage); return 0 }
        if verb == "ai-tools" { return AgentTools.run(arguments) }
        guard let command = Self(arguments: arguments, input: {
            FileHandle.standardInput.readData(ofLength: limit + 1)
        }) else {
            let message = verb == "speak" ? "Expected nonempty UTF-8 text up to 1 MiB." : "Unknown command or arguments."
            return error("\(message)\n\(usage)")
        }
        guard let remote = CFMessagePortCreateRemote(nil, portName as CFString) else {
            return error("Open nee. before using this command.")
        }
        let code: Int32
        let data: Data
        switch command {
        case .speak(let text): code = 1; data = Data(text.utf8)
        case .stop: code = 2; data = Data()
        case .status: code = 3; data = Data()
        case .pause: code = 4; data = Data()
        case .resume: code = 5; data = Data()
        case .speakIfIdle(let text): code = 6; data = Data(text.utf8)
        }
        var reply: Unmanaged<CFData>?
        let result = CFMessagePortSendRequest(remote, code, data as CFData, 2, 3, CFRunLoopMode.defaultMode.rawValue, &reply)
        guard result == kCFMessagePortSuccess, let bytes = reply?.takeRetainedValue(),
              let answer = String(data: bytes as Data, encoding: .utf8) else {
            return error("No response from nee.")
        }
        if answer == "busy" { return error("Dictation in progress.") }
        if answer == "invalid" { return error("Invalid request.") }
        print(answer)
        return 0
    }

    private static func error(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        return 1
    }

    private final class Receiver {
        let handle: (ReadingCommand) -> String
        init(_ handler: @escaping (ReadingCommand) -> String) { handle = handler }
    }

    @MainActor
    static func listen(portName: String = name, _ handler: @escaping (ReadingCommand) -> String) -> CFMessagePort? {
        let receiver = Receiver(handler)
        var context = CFMessagePortContext(version: 0, info: Unmanaged.passUnretained(receiver).toOpaque(),
            retain: { ptr in
                guard let ptr else { return nil }
                return UnsafeRawPointer(Unmanaged<Receiver>.fromOpaque(ptr).retain().toOpaque())
            }, release: { ptr in
                if let ptr { Unmanaged<Receiver>.fromOpaque(ptr).release() }
            }, copyDescription: nil)
        let port = withExtendedLifetime(receiver) {
            CFMessagePortCreateLocal(nil, portName as CFString, { _, code, data, info in
                guard let info else { return nil }
                let receiver = Unmanaged<Receiver>.fromOpaque(info).takeUnretainedValue()
                let answer: String
                switch code {
                case 1, 6:
                    guard let data, CFDataGetLength(data) <= ReadingCommand.limit,
                          let text = String(data: data as Data, encoding: .utf8),
                          !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        return Unmanaged.passRetained(Data("invalid".utf8) as CFData)
                    }
                    answer = receiver.handle(code == 6 ? .speakIfIdle(text) : .speak(text))
                case 2: answer = receiver.handle(.stop)
                case 3: answer = receiver.handle(.status)
                case 4: answer = receiver.handle(.pause)
                case 5: answer = receiver.handle(.resume)
                default: answer = "invalid"
                }
                return Unmanaged.passRetained(Data(answer.utf8) as CFData)
            }, &context, nil)
        }
        if let port { CFMessagePortSetDispatchQueue(port, .main) }
        return port
    }
}

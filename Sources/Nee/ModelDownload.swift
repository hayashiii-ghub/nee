import SwiftUI

@MainActor
final class ModelDownload: ObservableObject {
    @Published var model: ModelAsset {
        didSet {
            error = nil
            savedPercent = installer.savedPercent(model)
        }
    }
    @Published private(set) var percent: Int?
    @Published private(set) var savedPercent: Int?
    @Published private(set) var waiting = false
    @Published private(set) var error: String?
    @Published private(set) var active: URL?
    @Published private(set) var localModels: [URL]
    @Published private(set) var waitingForIdle = false
    @Published private(set) var switching = false
    @Published private(set) var customTarget: URL?
    private let installer: ModelInstaller
    private let canSwitch: () -> Bool
    private let onInstall: @MainActor (URL) async throws -> Void
    private var task: Task<Void, Never>?
    private var discardOnStop = false

    init(_ model: ModelAsset = .nano, installer: ModelInstaller = ModelInstaller(), active: URL? = nil,
         canSwitch: @escaping () -> Bool = { true }, onInstall: @escaping @MainActor (URL) async throws -> Void) {
        let selected = ModelAsset.choices.first { installer.savedPercent($0) != nil } ?? model
        self.active = active
        localModels = (try? Engine.models(in: installer.directory)) ?? []
        self.model = selected
        self.installer = installer
        self.canSwitch = canSwitch
        self.onInstall = onInstall
        savedPercent = installer.savedPercent(selected)
    }

    func refresh(active: URL?) {
        guard task == nil else { return }
        if self.active != active { self.active = active }
        let files = (try? Engine.models(in: installer.directory)) ?? []
        if localModels != files { localModels = files }
    }

    func hasFile(_ asset: ModelAsset) -> Bool {
        localModels.contains { $0.lastPathComponent == asset.filename }
    }

    func select(_ asset: ModelAsset) {
        guard task == nil, savedPercent == nil else { return }
        model = asset
        start()
    }

    func start() {
        start(custom: nil)
    }

    func start(custom: URL?) {
        guard task == nil else { return }
        if let custom {
            guard savedPercent == nil, localModels.contains(custom),
                  !ModelAsset.choices.contains(where: { $0.filename == custom.lastPathComponent }) else { return }
        }
        customTarget = custom
        error = nil
        discardOnStop = false
        percent = custom == nil ? savedPercent ?? 0 : 100
        savedPercent = nil
        task = Task { [self, model] in
            defer {
                if discardOnStop && custom == nil { discard() }
                savedPercent = installer.savedPercent(model)
                waiting = false
                waitingForIdle = false
                switching = false
                percent = nil
                task = nil
                refresh(active: active)
            }
            var delay = 1
            while !Task.isCancelled {
                do {
                    if custom == nil {
                        try await installer.install(model) { [self] value in
                            if waiting { waiting = false }
                            if percent != value { percent = value }
                        }
                    }
                    try Task.checkCancellation()
                    while !canSwitch() {
                        waitingForIdle = true
                        try await Task.sleep(for: .milliseconds(150))
                    }
                    waitingForIdle = false
                    switching = true
                    let target = custom ?? installer.destination(model)
                    try await onInstall(target)
                    active = target
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    if !switching, let urlError = error as? URLError, Self.interrupted.contains(urlError.code) {
                        if let saved = installer.savedPercent(model) { percent = saved }
                        waiting = true
                        try? await Task.sleep(for: .seconds(delay))
                        delay = min(15, delay * 2)
                        continue
                    }
                    if let failure = error as? ModelAsset.Failure {
                        self.error = failure.rawValue
                    } else if (error as? CocoaError)?.code == .fileWriteOutOfSpace {
                        self.error = ModelAsset.Failure.noSpace.rawValue
                    } else if error is URLError {
                        self.error = ModelAsset.Failure.network.rawValue
                    } else {
                        self.error = "Couldn’t install the model. Check the setup guide."
                    }
                    return
                }
            }
        }
    }

    private static let interrupted: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut,
        .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed
    ]

    func stopForQuit() { task?.cancel() }

    func cancel() {
        guard !switching else { return }
        error = nil
        if let task {
            discardOnStop = true
            task.cancel()
        } else {
            discard()
            savedPercent = installer.savedPercent(model)
        }
    }

    private func discard() {
        do {
            try installer.discard(model)
            error = nil
        } catch {
            self.error = "Couldn’t remove the partial download."
        }
    }
}

@MainActor
struct ModelDownloadRow: View {
    @ObservedObject var download: ModelDownload
    let status: DictationStatus
    var showsStartAction = true

    private var dictating: Bool { status.phase == .recording || status.phase == .transcribing }

    private func name(_ file: URL) -> String {
        ModelAsset.choices.first { $0.filename == file.lastPathComponent }?.name
            ?? file.deletingPathExtension().lastPathComponent
    }

    private var title: String {
        if let custom = download.customTarget { return name(custom) }
        return download.model == .standard ? "Cohere Transcribe 2" : "Cohere Transcribe 2 Nano"
    }

    private func progressText(_ percent: Int) -> String {
        if download.switching { return "Loading model…" }
        if download.waitingForIdle { return "Waiting for dictation to finish…" }
        if download.waiting { return "Waiting for connection · \(percent)%" }
        return percent == 100 ? "Verifying…" : "Downloading · \(percent)%"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let percent = download.percent ?? download.savedPercent {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).lineLimit(1).truncationMode(.middle)
                        Text(download.percent == nil ? "Paused · \(percent)%" : progressText(percent))
                            .monospacedDigit().font(SettingsStyle.note).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if !download.switching {
                        Button("Cancel", action: download.cancel).buttonStyle(.link)
                    }
                }
                if !download.switching && !download.waitingForIdle {
                    HStack(spacing: 12) {
                        ProgressView(value: Double(percent), total: 100).accessibilityLabel(title)
                        if showsStartAction && download.savedPercent != nil {
                            Button("Resume", action: download.start)
                                .buttonStyle(SettingsActionButton(primary: true))
                        }
                    }
                }
            } else if let active = download.active {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Speech model")
                        if status.engine != .ready {
                            Text(status.engine?.rawValue ?? "Checking…")
                                .font(SettingsStyle.note).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 6)
                    modelMenu(active).disabled(dictating)
                }
            } else {
                HStack {
                    Text(title)
                    Spacer(minLength: 4)
                    if showsStartAction {
                        Button(download.error != nil ? "Retry" : download.hasFile(download.model) ? "Use" : "Download",
                               action: download.start).buttonStyle(SettingsActionButton(primary: true))
                    }
                }
                Picker("Speech model", selection: $download.model) {
                    ForEach(ModelAsset.choices, id: \.self) { choice in
                        Text("\(choice.name) · \(choice.size)").tag(choice)
                    }
                }
                .labelsHidden().pickerStyle(.segmented)
            }
            if let error = download.error {
                Text(error).font(SettingsStyle.note).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Link("Setup Guide", destination: NeeApplication.helpURL).font(SettingsStyle.note)
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 9)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func modelMenu(_ active: URL) -> some View {
        Menu {
            ForEach(ModelAsset.choices, id: \.self) { asset in
                let selected = active.lastPathComponent == asset.filename
                Button {
                    download.select(asset)
                } label: {
                    if selected {
                        Label(asset.name, systemImage: "checkmark")
                    } else if download.hasFile(asset) {
                        Text(asset.name)
                    } else {
                        Text("Download & Use \(asset.name) · \(asset.size)")
                    }
                }
                .disabled(selected && status.engine?.canStart == true)
            }
            ForEach(download.localModels.filter { file in
                !ModelAsset.choices.contains { $0.filename == file.lastPathComponent }
            }, id: \.self) { file in
                Button {
                    download.start(custom: file)
                } label: {
                    if file == active { Label(name(file), systemImage: "checkmark") }
                    else { Text(name(file)) }
                }
                .disabled(file == active && status.engine?.canStart == true)
            }
        } label: {
            Text(name(active)).lineLimit(1).truncationMode(.middle)
        }
        .frame(maxWidth: 160, alignment: .trailing)
        .accessibilityLabel("Speech model")
        .accessibilityValue(name(active))
    }
}

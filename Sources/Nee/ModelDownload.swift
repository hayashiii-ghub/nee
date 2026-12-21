import SwiftUI

@MainActor
struct ModelDownloads {
    let dictation: ModelDownload
    let reading: ModelDownload

    init(engine: Engine, reader: ReadAloud, installer: ModelInstaller = ModelInstaller()) {
        dictation = ModelDownload(.standard, installer: installer) { _ = engine.start() }
        reading = ModelDownload(.irodori, installer: installer) { reader.refreshVoices() }
    }

    func stopForQuit() {
        dictation.stopForQuit()
        reading.stopForQuit()
    }
}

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
    @Published private(set) var installed = false
    private let installer: ModelInstaller
    private let onInstall: () -> Void
    private var task: Task<Void, Never>?
    private var discardOnStop = false

    init(_ model: ModelAsset, installer: ModelInstaller, onInstall: @escaping () -> Void) {
        let restoreNano = model == .standard && installer.savedPercent(.nano) != nil
        let selected: ModelAsset = restoreNano ? .nano : model
        self.model = selected
        self.installer = installer
        self.onInstall = onInstall
        savedPercent = installer.savedPercent(selected)
    }

    func start() {
        guard task == nil, !installed else { return }
        error = nil
        discardOnStop = false
        percent = savedPercent ?? 0
        savedPercent = nil
        task = Task { [self, model] in
            defer {
                if discardOnStop { discard() }
                savedPercent = installer.savedPercent(model)
                waiting = false
                percent = nil
                task = nil
            }
            var delay = 1
            while !Task.isCancelled {
                do {
                    try await installer.install(model) { [self] value in
                        if waiting { waiting = false }
                        if percent != value { percent = value }
                    }
                    installed = true
                    onInstall()
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    if let urlError = error as? URLError, Self.interrupted.contains(urlError.code) {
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

    private var reading: Bool { download.model == .irodori }
    private var title: String {
        if reading { return "Irodori" }
        return download.model == .standard ? "Cohere Transcribe 2" : "Cohere Transcribe 2 Nano"
    }

    private func progressText(_ percent: Int) -> String {
        if download.waiting { return "Waiting for connection · \(percent)%" }
        return percent == 100 ? "Verifying…" : "Downloading · \(percent)%"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    if let percent = download.percent {
                        Text(progressText(percent))
                            .monospacedDigit().font(SettingsStyle.note).foregroundStyle(.secondary)
                    } else if let saved = download.savedPercent {
                        Text("Paused · \(saved)%")
                            .monospacedDigit().font(SettingsStyle.note).foregroundStyle(.secondary)
                    } else if reading {
                        Text("3 Japanese voices · 1.77 GB")
                            .font(SettingsStyle.note).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if download.percent != nil || download.savedPercent != nil {
                    Button("Cancel", action: download.cancel).buttonStyle(.link)
                } else if download.installed {
                    Text("Installed").foregroundStyle(.secondary)
                } else {
                    Button(download.error == nil ? "Download" : "Retry", action: download.start)
                        .buttonStyle(SettingsActionButton(primary: true))
                }
            }
            if let percent = download.percent ?? download.savedPercent {
                HStack(spacing: 12) {
                    ProgressView(value: Double(percent), total: 100).accessibilityLabel(title)
                    if download.savedPercent != nil {
                        Button("Resume", action: download.start)
                            .buttonStyle(SettingsActionButton(primary: true))
                    }
                }
            } else if !reading && !download.installed {
                Picker("Speech model", selection: $download.model) {
                    Text("Standard · 2.3 GB").tag(ModelAsset.standard)
                    Text("Lightweight · 0.5 GB").tag(ModelAsset.nano)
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
}

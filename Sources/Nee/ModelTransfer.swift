import Foundation

// URLSession serializes delegate callbacks. Only those callbacks mutate the writer after resume().
final class ModelTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let asset: ModelAsset
    private let output: FileHandle
    private var written: Int64
    private var failure: Error?
    private let events = AsyncThrowingStream<Int64, Error>.makeStream(bufferingPolicy: .bufferingNewest(1))

    private init(asset: ModelAsset, output: FileHandle, offset: Int64) {
        self.asset = asset
        self.output = output
        written = offset
    }

    static func download(_ asset: ModelAsset, to file: URL, configuration: URLSessionConfiguration = .ephemeral,
                         report: @escaping @Sendable (Int64) async -> Void) async throws {
        try Task.checkCancellation()
        let output = try FileHandle(forWritingTo: file)
        defer { try? output.close() }
        let offset = Int64(try output.seekToEnd())
        if offset == asset.bytes { return }
        guard offset < asset.bytes else { throw ModelAsset.Failure.corrupt }

        var request = URLRequest(url: asset.url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
        let delegate = ModelTransfer(asset: asset, output: output, offset: offset)
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: request)
        task.resume()

        // Wait for the writer to finish before cancellation can discard the file or another attempt opens it.
        let receiver = Task {
            for try await bytes in delegate.events.stream { await report(bytes) }
            try Task.checkCancellation()
        }
        try await withTaskCancellationHandler {
            try await receiver.value
        } onCancel: {
            task.cancel()
        }
        try Task.checkCancellation()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        do {
            guard let response = response as? HTTPURLResponse, response.url?.scheme == "https" else {
                throw ModelAsset.Failure.network
            }
            switch response.statusCode {
            case 206:
                let expected = "bytes \(written)-\(asset.bytes - 1)/\(asset.bytes)"
                guard response.value(forHTTPHeaderField: "Content-Range")?.lowercased() == expected
                else { throw ModelAsset.Failure.range }
            case 200:
                // Some mirrors ignore Range. A whole response must never be appended to a prefix.
                guard (written == 0 && response.expectedContentLength == -1) || response.expectedContentLength == asset.bytes
                else { throw ModelAsset.Failure.network }
                if written > 0 {
                    try output.truncate(atOffset: 0)
                    written = 0
                }
            default:
                throw ModelAsset.Failure.network
            }
            events.continuation.yield(written)
            completionHandler(.allow)
        } catch {
            failure = error
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard failure == nil else { return }
        do {
            let end = written + Int64(data.count)
            guard end <= asset.bytes else { throw ModelAsset.Failure.corrupt }
            try output.write(contentsOf: data)
            if end * 100 / asset.bytes != written * 100 / asset.bytes { events.continuation.yield(end) }
            written = end
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = failure ?? error {
            events.continuation.finish(throwing: error)
        } else if written != asset.bytes {
            events.continuation.finish(throwing: URLError(.networkConnectionLost))
        } else {
            events.continuation.finish()
        }
    }
}

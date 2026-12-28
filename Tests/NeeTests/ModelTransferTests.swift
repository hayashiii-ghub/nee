import Foundation
import Testing
@testable import Nee

private final class RangeReply: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, request.value(forHTTPHeaderField: "Range") == "bytes=1-",
              request.value(forHTTPHeaderField: "Accept-Encoding") == "identity" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let full = url.lastPathComponent == "full"
        let bytes = Data((full ? "abc" : "bc").utf8)
        var headers = ["Content-Length": String(bytes.count)]
        if !full {
            headers["Content-Range"] = url.lastPathComponent == "valid" ? "bytes 1-2/3" : "bytes 0-1/3"
        }
        let response = HTTPURLResponse(url: url, statusCode: full ? 200 : 206,
                                       httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: bytes)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

struct ModelTransferTests {
    @Test(arguments: ["valid", "full", "mismatch"])
    func onlyAppendTheRequestedRange(_ response: String) async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { asset, url, report in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [RangeReply.self]
            try await ModelTransfer.download(asset, to: url, configuration: configuration, report: report)
        }
        let asset = ModelAsset(url: URL(string: "https://example.invalid/\(response)")!,
                               bytes: 3, sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let prefix = installer.partial(asset)
        try FileManager.default.createDirectory(at: prefix.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a".utf8).write(to: prefix)
        let output = root.appendingPathComponent("models/\(response)")
        if response == "mismatch" {
            await #expect(throws: ModelAsset.Failure.range) { try await installer.install(asset) { _ in } }
            #expect(try Data(contentsOf: prefix) == Data("a".utf8))
            #expect(!FileManager.default.fileExists(atPath: output.path))
        } else {
            try await installer.install(asset) { _ in }
            #expect(try Data(contentsOf: output) == Data("abc".utf8))
            #expect(installer.savedPercent(asset) == nil)
        }
    }
}

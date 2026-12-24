import Foundation
import CryptoKit
import Darwin

// Media is streamed in small blocks. New exports include integrity checks for
// metadata and each attachment; legacy version-1 JSON can still be read.
enum StreamingSave {
    static let maximumBytes = 8_000_000_000
    static let maximumMediaBytes = 6_000_000_000
    static let maximumMetadataBytes = 32_000_000
    static let maximumFileBytes = 40_000_000
    struct ReadResult {
        let metadata: Data
        let sizes: [String: Int]
        let verified: Bool
    }
    private struct Integrity: Codable, Equatable {
        let metadata: Data
        let media: [String: Data]
    }
    enum Failure: LocalizedError {
        case invalid(String)
        var errorDescription: String? { if case .invalid(let text) = self { return text }; return nil }
    }
    static func safeFilename(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9-]+\.(jpg|jpeg|png|heic|heif|gif|webp|mp4|mov|m4v)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
    static func write(metadata: Data, names: Set<String>, directory: URL, destination: URL) throws {
        guard metadata.count <= maximumMetadataBytes, names.count <= 2_000,
              var object = try JSONSerialization.jsonObject(with: metadata) as? [String: Any] else { throw Failure.invalid("Invalid save metadata.") }
        object.removeValue(forKey: "files")
        object.removeValue(forKey: "integrity")
        let header = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        guard Set(names.map { $0.lowercased() }).count == names.count else {
            throw Failure.invalid("The save has conflicting media filenames.")
        }
        let manager = FileManager.default
        var sizes: [String: Int] = [:]; var total = 0
        for name in names {
            guard safeFilename(name) else { throw Failure.invalid("Invalid media filename.") }
            let values = try directory.appendingPathComponent(name).resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize,
                  size <= maximumFileBytes else { throw Failure.invalid("A media file is missing or too large.") }
            total += size; sizes[name] = size
        }
        guard total <= maximumMediaBytes else { throw Failure.invalid("Save media exceeds 6 GB.") }
        let required = Int64(total) * 4 / 3 + Int64(header.count) + 1_000_000
        guard required <= Int64(maximumBytes) else { throw Failure.invalid("The complete save would exceed 8 GB.") }
        if let free = try manager.attributesOfFileSystem(forPath: destination.deletingLastPathComponent().path)[.systemFreeSize] as? NSNumber,
           free.int64Value < required { throw Failure.invalid("Not enough free storage to create a complete save.") }
        let partial = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".partial")
        try createProtectedFile(at: partial)
        defer { try? manager.removeItem(at: partial) }
        let output = try FileHandle(forWritingTo: partial); defer { try? output.close() }
        try output.write(contentsOf: header.dropLast())
        try output.write(contentsOf: Data((object.isEmpty ? "\"files\":{" : ",\"files\":{").utf8))
        var mediaHashes: [String: Data] = [:]
        for (index, name) in names.sorted().enumerated() {
            if index > 0 { try output.write(contentsOf: Data(",".utf8)) }
            try output.write(contentsOf: JSONEncoder().encode(name))
            try output.write(contentsOf: Data(":\"".utf8))
            let input = try FileHandle(forReadingFrom: directory.appendingPathComponent(name))
            defer { try? input.close() }
            var copied = 0
            var hash = SHA256()
            var carry = Data()
            while let block = try input.read(upToCount: 49_152), !block.isEmpty {
                hash.update(data: block)
                copied += block.count
                guard copied <= sizes[name]! else { throw Failure.invalid("Media changed while saving. Please retry.") }
                carry.append(block)
                let complete = carry.count - carry.count % 3
                if complete > 0 {
                    try output.write(contentsOf: carry.prefix(complete).base64EncodedData())
                    carry.removeFirst(complete)
                }
            }
            if !carry.isEmpty { try output.write(contentsOf: carry.base64EncodedData()) }
            guard copied == sizes[name]! else { throw Failure.invalid("Media changed while saving. Please retry.") }
            mediaHashes[name] = Data(hash.finalize())
            try output.write(contentsOf: Data("\"".utf8))
        }
        let integrity = Integrity(metadata: Data(SHA256.hash(data: header)), media: mediaHashes)
        try output.write(contentsOf: Data("},\"integrity\":".utf8))
        try output.write(contentsOf: JSONEncoder().encode(integrity))
        try output.write(contentsOf: Data("}".utf8))
        try output.synchronize()
        try output.close()
        if Darwin.rename(partial.path, destination.path) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
    private static func createProtectedFile(at url: URL) throws {
        var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: attributes) else {
            throw Failure.invalid("Unable to create a protected save file.")
        }
    }
    // Ask Files to materialize cloud documents and keep the provider's
    // readable URL valid for the entire streaming read.
    static func readDocument(source: URL, staging: URL) throws -> ReadResult {
        var error: NSError?
        var result: Result<ReadResult, Error>?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &error) { url in
            result = Result { try read(source: url, staging: staging) }
        }
        if let error { throw error }
        guard let result else { throw Failure.invalid("Files could not open this backup. Try downloading it to your iPhone first.") }
        return try result.get()
    }

    static func read(source: URL, staging: URL) throws -> ReadResult {
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= maximumBytes else { throw Failure.invalid("Choose a save smaller than 8 GB.") }
        let reader = try Reader(source); defer { reader.close() }
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        var metadata = Data("{".utf8), sizes: [String: Int] = [:], keys = Set<String>(), total = 0
        var filenames = Set<String>()
        var mediaHashes: [String: Data] = [:]
        var integrity: Integrity?
        try reader.expect(123)
        if try reader.peekNonspace() != 125 {
            while true {
                let keyData = try reader.value(limit: 1_024)
                let key = try JSONDecoder().decode(String.self, from: keyData)
                guard keys.insert(key).inserted else { throw Failure.invalid("Duplicate save fields.") }
                try reader.expect(58)
                if key == "integrity" {
                    integrity = try JSONDecoder().decode(Integrity.self, from: reader.value(limit: 1_000_000))
                } else if key == "files" {
                    try reader.expect(123)
                    if try reader.peekNonspace() != 125 {
                        while true {
                            let name = try JSONDecoder().decode(String.self, from: reader.value(limit: 1_024))
                            guard safeFilename(name), filenames.insert(name.lowercased()).inserted, sizes.count < 2_000 else { throw Failure.invalid("Invalid or repeated media filename.") }
                            try reader.expect(58)
                            let file = staging.appendingPathComponent(name)
                            let (bytes, hash) = try reader.base64File(to: file, remaining: maximumMediaBytes - total)
                            sizes[name] = bytes; total += bytes
                            mediaHashes[name] = hash
                            let next = try reader.peekNonspace()
                            if next == 125 { break }; try reader.expect(44)
                        }
                    }
                    try reader.expect(125)
                } else {
                    let value = try reader.value(limit: maximumMetadataBytes - metadata.count)
                    if metadata.count > 1 { metadata.append(44) }
                    metadata.append(keyData); metadata.append(58); metadata.append(value)
                    guard metadata.count <= maximumMetadataBytes else { throw Failure.invalid("Save metadata is too large.") }
                }
                if try reader.peekNonspace() == 125 { break }; try reader.expect(44)
            }
        }
        try reader.expect(125)
        guard try reader.peekNonspace() == nil, keys.contains("files") else { throw Failure.invalid("The save is incomplete or contains extra data.") }
        if let integrity {
            var header = metadata
            header.append(125)
            let actual = Integrity(metadata: Data(SHA256.hash(data: header)), media: mediaHashes)
            guard integrity == actual else { throw Failure.invalid("The save is damaged or has changed since it was exported.") }
        }
        if metadata.count > 1 { metadata.append(44) }
        metadata.append(contentsOf: "\"files\":{}}".utf8)
        return ReadResult(metadata: metadata, sizes: sizes, verified: integrity != nil)
    }
    private final class Reader {
        let input: FileHandle
        var buffer = Data(); var offset = 0; var consumed = 0
        init(_ url: URL) throws { input = try FileHandle(forReadingFrom: url) }
        func close() { try? input.close() }
        func peek() throws -> UInt8? {
            if offset == buffer.count { buffer = try input.read(upToCount: 65_536) ?? Data(); offset = 0 }
            return buffer.isEmpty ? nil : buffer[offset]
        }
        func pop() throws -> UInt8 {
            guard let result = try peek() else { throw Failure.invalid("The save file is truncated.") }
            offset += 1; consumed += 1
            guard consumed <= maximumBytes else { throw Failure.invalid("Save exceeds 8 GB.") }
            return result
        }
        func peekNonspace() throws -> UInt8? {
            while let byte = try peek(), [9, 10, 13, 32].contains(byte) { _ = try pop() }
            return try peek()
        }
        func expect(_ byte: UInt8) throws {
            guard try peekNonspace() == byte else { throw Failure.invalid("Invalid save JSON.") }; _ = try pop()
        }
        func value(limit: Int) throws -> Data {
            _ = try peekNonspace()
            var bytes = Data(), depth = 0, inString = false, escaped = false
            while let byte = try peek() {
                if !inString && depth == 0 && [44, 125, 58].contains(byte) { break }
                _ = try pop(); bytes.append(byte)
                guard bytes.count <= limit else { throw Failure.invalid("Save metadata exceeds its limit.") }
                if inString {
                    if escaped { escaped = false }
                    else if byte == 92 { escaped = true }
                    else if byte == 34 { inString = false; if depth == 0 { break } }
                } else if byte == 34 { inString = true }
                else if byte == 123 || byte == 91 { depth += 1 }
                else if byte == 125 || byte == 93 { depth -= 1; if depth == 0 { break } }
            }
            guard !bytes.isEmpty, !inString, depth == 0 else { throw Failure.invalid("Incomplete save metadata.") }
            return bytes
        }
        func base64File(to url: URL, remaining: Int) throws -> (Int, Data) {
            try expect(34)
            try createProtectedFile(at: url)
            let output = try FileHandle(forWritingTo: url); defer { try? output.close() }
            var encoded = Data(), total = 0, finished = false
            var hash = SHA256()
            func flush() throws {
                guard !encoded.isEmpty else { return }
                guard let data = Data(base64Encoded: encoded) else { throw Failure.invalid("Invalid encoded media.") }
                total += data.count
                guard total <= maximumFileBytes, total <= remaining else { throw Failure.invalid("Media exceeds the save size limit.") }
                hash.update(data: data)
                try output.write(contentsOf: data); encoded.removeAll(keepingCapacity: true)
            }
            while true {
                var byte = try pop()
                if byte == 34 { break }
                if byte == 92 {
                    let escape = try pop()
                    if escape == 47 { byte = 47 }
                    else if escape == 117 {
                        let hex = try (0..<4).map { _ in try pop() }
                        guard let value = UInt8(String(bytes: hex, encoding: .utf8) ?? "", radix: 16) else { throw Failure.invalid("Invalid media escape.") }; byte = value
                    } else if escape == 110 || escape == 114 { continue }
                    else { throw Failure.invalid("Invalid media escape.") }
                }
                if [9, 10, 13, 32].contains(byte) { continue }
                guard !finished, (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte) || [43, 47, 61].contains(byte) else { throw Failure.invalid("Invalid base64 media.") }
                encoded.append(byte)
                if encoded.count == 65_536 {
                    finished = encoded.contains(61); try flush()
                }
            }
            try flush(); try output.synchronize(); return (total, Data(hash.finalize()))
        }
    }
}

// Only user-supplied transfer files live in Documents. Active saves and
// recovery archives remain in the private Application Support directory.
enum BackupTransfer {
    static let folderName = "Replica Imports"

    static func files(in documents: URL) throws -> [URL] {
        let folder = documents.appendingPathComponent(folderName, isDirectory: true)
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        guard folder.resolvingSymlinksInPath().deletingLastPathComponent().path == documents.resolvingSymlinksInPath().path,
              try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
            throw StreamingSave.Failure.invalid("The transfer folder must be a local folder.")
        }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        return try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
            .filter { url in
                guard url.pathExtension.lowercased() == "json",
                      let info = try? url.resourceValues(forKeys: keys) else { return false }
                return info.isRegularFile == true && info.isSymbolicLink != true
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}

final class BackupFile {
    let url: URL
    let size: Int64
    private var temporary: Bool

    init(url: URL, temporary: Bool) throws {
        self.url = url
        self.temporary = temporary
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard url.isFileURL, info.isRegularFile == true, info.isSymbolicLink != true,
              let bytes = info.fileSize, bytes > 0, bytes <= StreamingSave.maximumBytes else {
            throw StreamingSave.Failure.invalid("Choose a nonempty JSON backup of up to 8 GB.")
        }
        size = Int64(bytes)
    }

    // SwiftUI can retain a previous row even after replacing it on screen.
    // Release the picker copy explicitly, and never delete a later pick that
    // happens to reuse the same name.
    func discardPickerCopy() {
        guard temporary else { return }
        temporary = false
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().path + "/"
        if url.resolvingSymlinksInPath().path.hasPrefix(root) {
            try? manager.removeItem(at: url)
        }
    }

    deinit { discardPickerCopy() }
}

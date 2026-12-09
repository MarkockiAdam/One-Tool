import Foundation

/// Lets AI apps (Claude, Cursor, …) use One Tool's tools through MCP, the Model Context Protocol.
/// The app runs this when it starts with `--mcp`: one JSON-RPC message per line on stdin, one reply per line on stdout.
/// Same rules as the app: everything runs on this Mac, and originals are never changed.
public enum MCPServer {
    public static func run() async {
        // ponytail: one request at a time, blocking read. Fine for one AI app talking to one helper.
        while let line = readLine() {
            if let reply = await handle(line) {
                FileHandle.standardOutput.write(Data((reply + "\n").utf8))
            }
        }
    }

    /// Handles one JSON-RPC message. Returns the reply line, or nil for notifications.
    public static func handle(_ line: String) async -> String? {
        guard let data = line.data(using: .utf8),
              let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return reply(id: NSNull(), error: (-32700, "Parse error"))
        }
        guard let id = message["id"] else { return nil } // a notification: no reply
        let params = message["params"] as? [String: Any] ?? [:]

        switch message["method"] as? String {
        case "initialize":
            return reply(id: id, result: [
                "protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                "capabilities": ["tools": [:] as [String: Any]],
                "serverInfo": ["name": "one-tool", "version": "1"],
                "instructions": "Private file tools that run on this Mac. Give full file paths. Results are saved as new files next to the originals; originals are never changed.",
            ])
        case "ping":
            return reply(id: id, result: [:])
        case "tools/list":
            return reply(id: id, result: ["tools": tools.map(\.schema)])
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            guard let tool = tools.first(where: { $0.name == name }) else {
                return reply(id: id, error: (-32602, "Unknown tool: \(name)"))
            }
            do {
                let text = try await tool.run(Arguments(arguments))
                return reply(id: id, result: ["content": [["type": "text", "text": text]]])
            } catch {
                // Tool errors go back as a result, so the AI can read the message and try again.
                return reply(id: id, result: ["content": [["type": "text", "text": error.localizedDescription]], "isError": true])
            }
        default:
            return reply(id: id, error: (-32601, "Method not found"))
        }
    }

    private static func reply(id: Any, result: [String: Any]) -> String {
        encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private static func reply(id: Any, error: (code: Int, message: String)) -> String {
        encode(["jsonrpc": "2.0", "id": id, "error": ["code": error.code, "message": error.message]])
    }

    private static func encode(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - Tools

private struct Tool {
    let name: String
    let description: String
    let properties: [String: Any]
    let required: [String]
    let run: (Arguments) async throws -> String

    var schema: [String: Any] {
        ["name": name, "description": description,
         "inputSchema": ["type": "object", "properties": properties, "required": required]]
    }
}

private let paths: [String: Any] = ["type": "array", "items": ["type": "string"], "description": "Full paths to the files."]
private let path: [String: Any] = ["type": "string", "description": "Full path to the file."]

private let tools: [Tool] = [
    Tool(name: "compress_image",
         description: "Make images smaller. Saves name-compressed.ext next to each original. Skips images that are already small.",
         properties: ["paths": paths,
                      "quality": ["type": "number", "description": "0.1 to 1. Default 0.7."],
                      "max_pixels": ["type": "integer", "description": "Optional. Longest side in pixels. Never upscales."]],
         required: ["paths"]) { args in
        let options = ImageOptions(quality: min(max(args.number("quality") ?? 0.7, 0.1), 1),
                                   maxPixelSize: args.number("max_pixels").map(Int.init),
                                   onlyKeepIfSmaller: true, outputSuffix: "compressed")
        return try args.files("paths").map { url in
            let result = try ImageProcessor.process(url, options: options)
            guard let output = result.output else { return "\(url.path): already small, kept the original." }
            return "\(output.path): \(FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))"
        }.joined(separator: "\n")
    },

    Tool(name: "convert_image",
         description: "Convert images to another format. Saves a new file next to each original.",
         properties: ["paths": paths,
                      "format": ["type": "string", "enum": ImageFormat.writable.map(\.rawValue)]],
         required: ["paths", "format"]) { args in
        guard let format = ImageFormat(rawValue: args.string("format")?.lowercased() ?? "") else {
            throw ToolError.invalidInput("Pick a format: \(ImageFormat.writable.map(\.rawValue).joined(separator: ", ")).")
        }
        return try args.files("paths").map {
            try ImageProcessor.process($0, options: ImageOptions(format: format, quality: 0.9)).output?.path ?? ""
        }.joined(separator: "\n")
    },

    Tool(name: "remove_background",
         description: "Cut the person, pet or object out of photos. Saves name-no-background.png (see-through) next to each original.",
         properties: ["paths": paths], required: ["paths"]) { args in
        try args.files("paths").map { try BackgroundRemover.removeBackground($0).path }.joined(separator: "\n")
    },

    Tool(name: "remove_photo_info",
         description: "Remove the location, camera, date and other hidden info from photos before sharing. No quality loss. Saves name-clean.ext next to each original.",
         properties: ["paths": paths,
                      "only_location": ["type": "boolean", "description": "Remove only the location. Default false (remove everything)."]],
         required: ["paths"]) { args in
        let mode: PhotoInfoRemover.Mode = (args.values["only_location"] as? Bool) == true ? .locationOnly : .everything
        return try args.files("paths").map { url in
            let found = PhotoInfoRemover.info(in: url)
            let output = try PhotoInfoRemover.clean(url, mode: mode)
            return "\(output.path): removed \(found.isEmpty ? "nothing (it had no hidden info)" : found.joined(separator: ", "))"
        }.joined(separator: "\n")
    },

    Tool(name: "combine_pdfs",
         description: "Combine PDFs and images, in the order given, into one PDF next to the first file.",
         properties: ["paths": paths,
                      "name": ["type": "string", "description": "Optional file name, without .pdf. Default Merged."]],
         required: ["paths"]) { args in
        let inputs = try args.files("paths")
        let name = (args.string("name") ?? "Merged").replacingOccurrences(of: "/", with: "-")
        let output = OutputNaming.uniqueURL(in: inputs[0].deletingLastPathComponent(), baseName: name, pathExtension: "pdf")
        try PDFTools.combine(inputs, to: output)
        return "\(output.path): \(PDFTools.pageCount(of: output) ?? 0) pages"
    },

    Tool(name: "pdf_to_text",
         description: "Get all the text from a PDF. Scanned pages are read with on-device text recognition. Also saves a .txt next to the PDF.",
         properties: ["path": path], required: ["path"]) { args in
        let result = try PDFTools.extractText(try args.file("path"))
        let text = try String(contentsOf: result.output, encoding: .utf8)
        return "Saved \(result.output.path)\n\n\(text)"
    },

    Tool(name: "fit_to_size",
         description: "Make an image, PDF or video fit under a size, for example to email or upload it. Saves a new file next to the original.",
         properties: ["path": path, "max_mb": ["type": "number", "description": "Largest size in megabytes, e.g. 10."]],
         required: ["path", "max_mb"]) { args in
        guard let megabytes = args.number("max_mb"), megabytes > 0 else {
            throw ToolError.invalidInput("Give max_mb, a size in megabytes bigger than zero.")
        }
        let result = try await SizeFitter.fit(try args.file("path"), maxBytes: Int64(megabytes * 1_000_000))
        let note = result.metTarget ? "" : ". Couldn't get under \(megabytes) MB; this is the smallest it can go."
        return "\(result.output.path): \(FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))\(note)"
    },

    Tool(name: "read_qr",
         description: "Read QR codes and barcodes in an image.",
         properties: ["path": path], required: ["path"]) { args in
        let codes = try QRCode.read(try args.file("path"))
        return codes.isEmpty ? "No codes found." : codes.map { "\($0.kind): \($0.payload)" }.joined(separator: "\n")
    },

    Tool(name: "make_qr",
         description: "Make a QR code PNG from text or a link.",
         properties: ["text": ["type": "string"],
                      "folder": ["type": "string", "description": "Full path of the folder to save in. Default Downloads."]],
         required: ["text"]) { args in
        guard let text = args.string("text"), !text.isEmpty else { throw ToolError.invalidInput("Give the text for the QR code.") }
        let folder = args.string("folder").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        guard FileInfo.isDirectory(folder) else { throw ToolError.invalidInput("No folder at \(folder.path).") }
        let output = OutputNaming.uniqueURL(in: folder, baseName: "QR code", pathExtension: "png")
        try QRCode.write(text, to: output)
        return output.path
    },
]

/// Reads tool arguments and checks paths at the trust boundary.
private struct Arguments {
    let values: [String: Any]
    init(_ values: [String: Any]) { self.values = values }

    func string(_ key: String) -> String? { values[key] as? String }
    func number(_ key: String) -> Double? { (values[key] as? NSNumber)?.doubleValue }

    func file(_ key: String) throws -> URL {
        guard let raw = string(key) else { throw ToolError.invalidInput("Give \(key), a full file path.") }
        return try Self.existingFile(raw)
    }

    func files(_ key: String) throws -> [URL] {
        let raw = values[key] as? [String] ?? string(key).map { [$0] } ?? []
        guard !raw.isEmpty else { throw ToolError.invalidInput("Give \(key), a list of full file paths.") }
        return try raw.map(Self.existingFile)
    }

    private static func existingFile(_ raw: String) throws -> URL {
        let url = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: url.path), !FileInfo.isDirectory(url) else {
            throw ToolError.invalidInput("No file at \(url.path).")
        }
        return url
    }
}

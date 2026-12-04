import AppKit
import EvaCore
import PDFKit
import UniformTypeIdentifiers

/// Turns a file the user shares into text the model can read: plain text and code, PDF,
/// Word, RTF and web pages.
enum FileReader {
    struct Unsupported: LocalizedError {
        let name: String
        var errorDescription: String? {
            "Eva can't read \(name). She reads text, PDF, Word, RTF, CSV and web pages."
        }
    }

    static func read(_ url: URL, limit: Int) throws -> Attachment {
        let name = url.lastPathComponent
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType ?? UTType(filenameExtension: url.pathExtension) ?? .data
        let text: String
        if type.conforms(to: .pdf) {
            guard let document = PDFDocument(url: url) else { throw Unsupported(name: name) }
            text = document.string ?? ""
        } else if type.conforms(to: .rtf) || type.conforms(to: .rtfd) || type.conforms(to: .html)
            || ["doc", "docx", "odt", "webarchive"].contains(url.pathExtension.lowercased())
        {
            text = try NSAttributedString(url: url, options: [:], documentAttributes: nil).string
        } else if type.conforms(to: .text) || type.conforms(to: .sourceCode) || type.conforms(to: .json) || type.conforms(to: .commaSeparatedText)
            || ["md", "markdown", "yaml", "yml", "toml", "log", "tsv", "xml"].contains(url.pathExtension.lowercased())
        {
            text = try String(contentsOf: url, encoding: .utf8)
        } else {
            throw Unsupported(name: name)
        }
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            throw Unsupported(name: name)
        }
        return Attachment(name: name, text: String(cleaned.prefix(limit)), truncated: cleaned.count > limit)
    }
}

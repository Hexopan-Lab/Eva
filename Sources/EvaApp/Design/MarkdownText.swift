import SwiftUI

/// Renders the Markdown models write: headings, paragraphs, lists, quotes, tables
/// and fenced code blocks, with inline styling (bold, italics, code, links).
/// Unfinished blocks render sensibly while a reply is still streaming.
struct MarkdownText: View {
    let text: String
    var size: CGFloat = 14.5

    var body: some View {
        let blocks = MarkdownCache.blocks(text)
        VStack(alignment: .leading, spacing: 8) {
            // While a reply streams only its last block grows. The blocks before it are one
            // view that compares equal between chunks, so they keep their layout and drawing.
            if blocks.count > 1 {
                MarkdownBlocks(blocks: blocks.dropLast(), size: size)
                    .equatable()
            }
            if let last = blocks.last {
                MarkdownBlockView(block: last, size: size)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MarkdownBlocks: View, Equatable {
    let blocks: ArraySlice<MarkdownBlock>
    let size: CGFloat

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.size == rhs.size && lhs.blocks == rhs.blocks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks.indices, id: \.self) { index in
                MarkdownBlockView(block: blocks[index], size: size)
            }
        }
    }
}

private struct MarkdownBlockView: View {
    @Environment(\.palette) private var palette
    let block: MarkdownBlock
    let size: CGFloat

    var body: some View {
        switch block {
        case .heading(let level, let content):
            inline(content)
                .font(EvaFont.ui(level == 1 ? size * 1.35 : level == 2 ? size * 1.2 : size * 1.05, level == 1 ? .bold : .semibold))
                .padding(.top, 4)
        case .paragraph(let content):
            inline(content)
                .font(EvaFont.ui(size))
                .lineSpacing(size * 0.28)
        case .list(let items, let ordered):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(ordered ? "\(index + 1)." : "•")
                            .font(EvaFont.ui(size, ordered ? .medium : .bold))
                            .foregroundStyle(palette.textSecondary)
                            .frame(minWidth: 14, alignment: .trailing)
                        inline(item.text)
                            .font(EvaFont.ui(size))
                            .lineSpacing(size * 0.25)
                    }
                    .padding(.leading, CGFloat(item.indent) * 16)
                }
            }
        case .quote(let content):
            inline(content)
                .font(EvaFont.ui(size))
                .foregroundStyle(palette.textSecondary)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(palette.borderStrong).frame(width: 2) }
        case .code(let language, let code):
            VStack(alignment: .leading, spacing: 0) {
                if !language.isEmpty {
                    Text(language)
                        .font(EvaFont.mono(10.5))
                        .foregroundStyle(palette.terminalDim)
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(EvaFont.mono(12.5, .regular))
                        .foregroundStyle(palette.terminalText)
                        .textSelection(.enabled)
                        .padding(14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.terminal, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.06)))
        case .table(let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                inline(cell)
                                    .font(EvaFont.ui(size * 0.92, index == 0 ? .semibold : .regular))
                            }
                        }
                        if index == 0 { Divider().gridCellColumns(max(1, row.count)) }
                    }
                }
                .padding(12)
            }
            .card(radius: 10, fill: palette.recessed)
        case .rule:
            Rectangle().fill(palette.border).frame(height: 1).padding(.vertical, 4)
        }
    }

    private func inline(_ source: String) -> Text {
        guard var attributed = MarkdownCache.inline(source) else {
            return Text(source).foregroundColor(palette.text)
        }
        for run in attributed.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                attributed[run.range].font = EvaFont.mono(size * 0.88, .regular)
                attributed[run.range].backgroundColor = palette.recessed
            }
            if run.link != nil {
                attributed[run.range].foregroundColor = palette.cyan
            }
        }
        return Text(attributed).foregroundColor(palette.text)
    }
}

enum MarkdownBlock: Equatable {
    struct ListItem: Equatable {
        var text: String
        var indent: Int
    }

    case heading(Int, String)
    case paragraph(String)
    case list([ListItem], ordered: Bool)
    case quote(String)
    case code(language: String, String)
    case table([[String]])
    case rule

    static func parse(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var listItems: [ListItem] = []
        var listOrdered = false
        var quote: [String] = []
        var table: [[String]] = []
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))); paragraph = [] }
            if !listItems.isEmpty { blocks.append(.list(listItems, ordered: listOrdered)); listItems = [] }
            if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))); quote = [] }
            if !table.isEmpty { blocks.append(.table(table)); table = [] }
        }

        var index = 0
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                flush()
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                index += 1
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[index])
                    index += 1
                }
                blocks.append(.code(language: language, code.joined(separator: "\n")))
                index += 1
                continue
            }
            if trimmed.isEmpty {
                flush()
                index += 1
                continue
            }
            if let level = headingLevel(trimmed) {
                flush()
                blocks.append(.heading(level, String(trimmed.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)))
            } else if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flush()
                blocks.append(.rule)
            } else if trimmed.hasPrefix(">") {
                if !paragraph.isEmpty || !listItems.isEmpty || !table.isEmpty { flush() }
                quote.append(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("|"), trimmed.hasSuffix("|") {
                if !paragraph.isEmpty || !listItems.isEmpty || !quote.isEmpty { flush() }
                let cells = trimmed.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                if !cells.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) { table.append(cells) }
            } else if let item = listItem(line) {
                if !paragraph.isEmpty || !quote.isEmpty || !table.isEmpty { flush() }
                if listItems.isEmpty { listOrdered = item.ordered }
                listItems.append(ListItem(text: item.text, indent: item.indent))
            } else {
                if !listItems.isEmpty || !quote.isEmpty || !table.isEmpty { flush() }
                paragraph.append(line)
            }
            index += 1
        }
        flush()
        return blocks
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return min(hashes, 3)
    }

    private static func listItem(_ line: String) -> (text: String, indent: Int, ordered: Bool)? {
        let indent = line.prefix(while: { $0 == " " }).count / 2
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        for marker in ["- ", "* ", "+ "] where trimmed.hasPrefix(marker) {
            return (String(trimmed.dropFirst(2)), indent, false)
        }
        let digits = trimmed.prefix(while: \.isNumber)
        if !digits.isEmpty, trimmed.dropFirst(digits.count).hasPrefix(". ") {
            return (String(trimmed.dropFirst(digits.count + 2)), indent, true)
        }
        return nil
    }
}

/// Parsing Markdown is the slow part of drawing a message, so each message's
/// blocks and inline runs are parsed once and reused while scrolling.
enum MarkdownCache {
    private final class Blocks: NSObject {
        let value: [MarkdownBlock]
        init(_ value: [MarkdownBlock]) { self.value = value }
    }

    private final class Inline: NSObject {
        let value: AttributedString?
        init(_ value: AttributedString?) { self.value = value }
    }

    nonisolated(unsafe) private static let blockCache: NSCache<NSString, Blocks> = {
        let cache = NSCache<NSString, Blocks>()
        cache.countLimit = 600
        return cache
    }()

    nonisolated(unsafe) private static let inlineCache: NSCache<NSString, Inline> = {
        let cache = NSCache<NSString, Inline>()
        cache.countLimit = 6000
        return cache
    }()

    static func blocks(_ text: String) -> [MarkdownBlock] {
        let key = text as NSString
        if let cached = blockCache.object(forKey: key) { return cached.value }
        let parsed = MarkdownBlock.parse(text)
        blockCache.setObject(Blocks(parsed), forKey: key)
        return parsed
    }

    static func inline(_ source: String) -> AttributedString? {
        let key = source as NSString
        if let cached = inlineCache.object(forKey: key) { return cached.value }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        let parsed = try? AttributedString(markdown: source, options: options)
        inlineCache.setObject(Inline(parsed), forKey: key)
        return parsed
    }
}

import Foundation

/// One editable URL row. Rows are addressed by id, never by index, so removing
/// one cannot make another row read the wrong text.
struct WebURLDraft: Identifiable, Equatable {
    let id: UUID
    var text: String

    init(id: UUID = UUID(), text: String = "") {
        self.id = id
        self.text = text
    }
}

enum WebURLInput {
    /// Parses the rows into fetchable URLs and keeps a short warning for each
    /// row that was skipped. Empty rows are ignored.
    static func parse(_ drafts: [WebURLDraft]) -> (urls: [URL], warnings: [String]) {
        var urls: [URL] = []
        var warnings: [String] = []
        var seen = Set<String>()

        for draft in drafts {
            let raw = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { continue }

            guard let url = WebURL.parseUserInput(raw) else {
                warnings.append("Skipped “\(raw)”: use a full https:// link.")
                continue
            }
            guard !WebURL.isBlockedHost(url.host ?? "") else {
                warnings.append("Skipped “\(raw)”: that address is on this Mac or a local network.")
                continue
            }
            if seen.insert(url.absoluteString).inserted {
                urls.append(url)
            }
        }
        return (urls, warnings)
    }
}

import SwiftUI

/// The editable list of web links used by the New Note sheet and the Assistant
/// panel. Adding a row focuses nothing on purpose; the person clicks the row.
struct WebURLListEditor: View {
    @Binding var urls: [WebURLDraft]
    var isDisabled: Bool = false
    var title: String = "Web Pages"
    var emptyHint: String? = "Optional. Adds the page as a source."

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                Button {
                    urls.append(WebURLDraft())
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Add a web page")
                .accessibilityLabel("Add a web page")
                .disabled(isDisabled)
            }

            if urls.isEmpty {
                if let emptyHint {
                    Text(emptyHint)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(urls) { draft in
                    HStack(spacing: 8) {
                        TextField("https://example.com", text: binding(for: draft.id))
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .environment(\.layoutDirection, .leftToRight)
                            .disabled(isDisabled)

                        Button {
                            urls.removeAll { $0.id == draft.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove this web page")
                        .accessibilityLabel("Remove this web page")
                        .disabled(isDisabled)
                    }
                }
            }
        }
    }

    private func binding(for id: UUID) -> Binding<String> {
        Binding(
            get: { urls.first { $0.id == id }?.text ?? "" },
            set: { newValue in
                guard let index = urls.firstIndex(where: { $0.id == id }) else { return }
                urls[index].text = newValue
            }
        )
    }
}

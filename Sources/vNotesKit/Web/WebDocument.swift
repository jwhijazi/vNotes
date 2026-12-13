import Foundation

/// One web page kept as HTML, for the note importer.
///
/// The Assistant only needs `WebPage.text`; importing a page into a note needs
/// the markup itself so links, pictures, and structure survive.
struct WebDocument: Equatable, Sendable {
    let requestedURL: URL
    let finalURL: URL
    let title: String
    let html: String
    let isHTML: Bool
}

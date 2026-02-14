import SwiftUI

struct TerminalPlaceholderView: View {
    let folderURL: URL

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "terminal")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)

            Text("Terminal coming soon")
                .font(.title3)
                .foregroundStyle(.secondary)

            Text(folderURL.path)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

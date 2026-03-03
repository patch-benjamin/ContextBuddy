import SwiftUI

struct TicketFilesView: View {
    let files: [TicketFile]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Files")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

            ForEach(files) { file in
                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: file.fullPath))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 10))
                        Text(file.relativePath)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }
        }
    }
}

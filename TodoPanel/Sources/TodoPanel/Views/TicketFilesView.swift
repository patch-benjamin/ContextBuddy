import SwiftUI

struct TicketFilesView: View {
    let files: [TicketFile]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeaderView("Files")

            ForEach(files) { file in
                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: file.fullPath))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 13))
                        Text(file.relativePath)
                            .font(.system(size: 15))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }

            Divider()
            Spacer().frame(height: 8)
        }
    }
}

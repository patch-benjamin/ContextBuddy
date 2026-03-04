import SwiftUI

struct SectionHeaderView<LeadingContent: View>: View {
    var isExpandable: Bool
    @Binding var isExpanded: Bool
    @ViewBuilder let leading: () -> LeadingContent

    init(
        _ title: String,
        isExpandable: Bool = false,
        isExpanded: Binding<Bool> = .constant(false)
    ) where LeadingContent == Text {
        self.isExpandable = isExpandable
        self._isExpanded = isExpanded
        self.leading = {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
        }
    }

    init(
        isExpandable: Bool = false,
        isExpanded: Binding<Bool> = .constant(false),
        @ViewBuilder leading: @escaping () -> LeadingContent
    ) {
        self.isExpandable = isExpandable
        self._isExpanded = isExpanded
        self.leading = leading
    }

    var body: some View {
        HStack {
            leading()

            Spacer()

            if isExpandable {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .animation(.easeInOut(duration: 0.15), value: isExpanded)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        .contentShape(Rectangle())
        .onTapGesture {
            if isExpandable {
                withAnimation(.easeInOut(duration: 0.15)) {
                    isExpanded.toggle()
                }
            }
        }
    }
}

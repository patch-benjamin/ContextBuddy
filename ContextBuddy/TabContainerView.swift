import SwiftUI

struct TabContainerView: View {
    @Bindable var windowState: WindowState

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()
            tabContent
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(windowState.tabs) { tab in
                tabButton(for: tab)
            }

            Button {
                windowState.addTab()
            } label: {
                Image(systemName: "plus")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private func tabButton(for tab: TabInfo) -> some View {
        HStack(spacing: 4) {
            Text(tab.label)
                .lineLimit(1)

            if windowState.tabs.count > 1 {
                Button {
                    windowState.closeTab(id: tab.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            windowState.selectedTabID == tab.id
                ? Color.accentColor.opacity(0.15)
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture {
            windowState.selectedTabID = tab.id
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        if let folderURL = windowState.folderURL {
            if let selectedID = windowState.selectedTabID,
               windowState.tabs.contains(where: { $0.id == selectedID }) {
                TerminalPlaceholderView(folderURL: folderURL)
                    .id(selectedID)
            } else {
                Text("No tab selected")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

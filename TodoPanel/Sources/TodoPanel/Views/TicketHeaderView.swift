import SwiftUI

struct TicketHeaderView: View {
    let ticketID: String
    let contextContent: String
    let availableTickets: [TodoFileStore.TicketInfo]
    let onSwitchTicket: (String) -> Void

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Tappable ticket header
            HStack {
                Text(ticketID)
                    .font(.system(size: 13, weight: .semibold))

                if availableTickets.count > 1 {
                    Menu {
                        ForEach(availableTickets) { ticket in
                            Button(ticket.ticketID) {
                                onSwitchTicket(ticket.ticketID)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .animation(.easeInOut(duration: 0.15), value: isExpanded)
            }
            .sectionHeader()
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.15)) {
                    isExpanded.toggle()
                }
            }

            // Expandable context content
            if isExpanded {
                Divider()
                    .padding(.horizontal, 8)

                if contextContent.isEmpty {
                    Text("No context.md found")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                } else {
                    ScrollView {
                        Text(contextContent)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 200)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                }
            }
        }
    }
}

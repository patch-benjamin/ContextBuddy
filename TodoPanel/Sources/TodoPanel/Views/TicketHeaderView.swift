import SwiftUI

struct TicketHeaderView: View {
    let ticketID: String
    let contextContent: String
    let availableTickets: [TodoFileStore.TicketInfo]
    let onSwitchTicket: (String) -> Void

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $isExpanded) {
                if contextContent.isEmpty {
                    Text("No context.md found")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ScrollView {
                        Text(contextContent)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 200)
                    .padding(.vertical, 4)
                }
            } label: {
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
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}

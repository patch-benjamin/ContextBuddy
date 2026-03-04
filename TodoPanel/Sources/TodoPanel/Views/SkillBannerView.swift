import SwiftUI

struct SkillBannerView: View {
    let checker: SkillInstallChecker

    @State private var showingAlert = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: checker.hasAnyNotInstalled ? "arrow.down.circle" : "arrow.triangle.2.circlepath")
                .font(.system(size: 14))
                .foregroundStyle(.white)

            Text(checker.buttonLabel)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)

            Spacer()

            Button {
                checker.dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            showingAlert = true
        }
        .alert(checker.alertTitle, isPresented: $showingAlert) {
            // Put the preferred location first (default action).
            // If skills already exist in home, suggest home; otherwise suggest repo.
            if checker.existingSkillsInRepo == false {
                Button("Home (~/.claude)") {
                    _ = checker.install(toRepo: false)
                }
                Button("This Repo") {
                    _ = checker.install(toRepo: true)
                }
            } else {
                Button("This Repo") {
                    _ = checker.install(toRepo: true)
                }
                Button("Home (~/.claude)") {
                    _ = checker.install(toRepo: false)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Skills to update: \(checker.skillSummary).\n\nRepo-level makes them available for this project only. Home-level makes them available globally.")
        }
    }
}

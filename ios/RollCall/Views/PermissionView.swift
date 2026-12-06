import SwiftUI

/// First launch, or after the user said no to photo access.
struct PermissionView: View {
    let denied: Bool

    @Environment(LibraryModel.self) private var library
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 128, height: 128)
                .clipShape(RoundedRectangle(cornerRadius: 29, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                .accessibilityHidden(true)
            Text("Alpha Clean")
                .font(.system(size: 40, weight: .bold, design: .rounded))
            Text(denied ? "Turn on photo access in Settings." : "Clean out your camera roll.")
                .font(.title3)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                if denied {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } else {
                    Task { await library.requestAccess() }
                }
            } label: {
                Text(denied ? "Open Settings" : "Get Started")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 24)
        .background(Theme.background.ignoresSafeArea())
        .tint(Theme.accent)
    }
}

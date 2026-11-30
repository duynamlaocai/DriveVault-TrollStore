import SwiftUI

struct DriveVaultLogoView: View {
    var size: CGFloat = 68

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "0F172A"), Color(hex: "172554")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .shadow(color: Color.blue.opacity(0.28), radius: 10, y: 4)

            VStack(spacing: size * 0.04) {
                Image(systemName: "externaldrive.fill.badge.checkmark")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "34A853"), Color(hex: "FBBC05"), Color(hex: "4285F4")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        }
    }
}

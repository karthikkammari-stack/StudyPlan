import SwiftUI

/// Match the app's warm surfaces. Dynamic Island's outer black is set by iOS.
enum StudyActivityStyle {
    static let canvas = Color(red: 0.063, green: 0.055, blue: 0.043)
    static let sheet = Color(red: 0.102, green: 0.09, blue: 0.078)
    static let raised = Color(red: 0.15, green: 0.135, blue: 0.12)
    static let peach = Color(red: 1, green: 0.65, blue: 0.43)
    static let ink = Color(red: 1, green: 0.95, blue: 0.91)
    static let muted = Color(red: 0.74, green: 0.70, blue: 0.66)
    static let background = LinearGradient(colors: [raised, sheet], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct StudyActivityBrand: View {
    let size: CGFloat
    var body: some View {
        // The asset itself is 28pt at 1x/2x/3x; resizable alone does not make
        // oversized source images safe for ActivityKit's rendering process.
        Image("StudyPlanBrand", bundle: .main)
            .renderingMode(.original).resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.24))
            .accessibilityHidden(true)
    }
}

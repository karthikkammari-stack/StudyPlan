import SwiftUI

/// Match the app's warm surfaces. Dynamic Island's outer black is set by iOS.
enum StudyActivityStyle {
    static let canvas = Color(red: 0.071, green: 0.078, blue: 0.090)
    static let sheet = Color(red: 0.102, green: 0.114, blue: 0.141)
    static let raised = Color(red: 0.137, green: 0.157, blue: 0.196)
    static let peach = Color(red: 0.220, green: 0.882, blue: 0.627)
    static let ink = Color(red: 0.94, green: 0.97, blue: 0.98)
    static let muted = Color(red: 0.65, green: 0.70, blue: 0.72)
    static let background = LinearGradient(colors: [raised, sheet], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct StudyActivityBrand: View {
    let size: CGFloat
    var body: some View {
        // The asset itself is 28pt at 1x/2x/3x; resizable alone does not make
        // oversized source images safe for ActivityKit's rendering process.
        Image("IgniteMintBrand", bundle: .main)
            .renderingMode(.original).resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.24))
            .accessibilityHidden(true)
    }
}

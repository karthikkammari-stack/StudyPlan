import SwiftUI

/// Match the app's warm surfaces. Dynamic Island's outer black is set by iOS.
enum StudyActivityStyle {
    static let canvas = Color(red: 0.090, green: 0.086, blue: 0.082)
    static let sheet = Color(red: 0.122, green: 0.118, blue: 0.110)
    static let raised = Color(red: 0.173, green: 0.165, blue: 0.153)
    static let peach = Color(red: 0.220, green: 0.882, blue: 0.627)
    static let ink = Color(red: 0.94, green: 0.93, blue: 0.90)
    static let muted = Color(red: 0.66, green: 0.64, blue: 0.60)
    static let background = LinearGradient(colors: [sheet, sheet], startPoint: .topLeading, endPoint: .bottomTrailing)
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

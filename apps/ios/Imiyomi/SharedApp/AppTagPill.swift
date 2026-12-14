import SwiftUI

struct AppTagPill: View {
    let title: String
    let tint: Color
    let foreground: Color?

    init(title: String, tint: Color, foreground: Color? = nil) {
        self.title = title
        self.tint = tint
        self.foreground = foreground
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(foreground ?? tint)
            .background(tint.opacity(0.14))
            .clipShape(Capsule())
    }
}

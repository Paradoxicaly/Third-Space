import SwiftUI

/// Shown wherever a member submits text. Automated screening only helps moderators prioritise;
/// it never publishes or removes anything on its own.
struct AutomatedScreeningNotice: View {
    static let text = "What you submit may be checked by an automated system (Anthropic’s Claude AI) to help our moderators. A person makes every decision."

    var body: some View {
        Label(Self.text, systemImage: "sparkles")
            .font(.footnote)
            .foregroundStyle(FieldGuide.Palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("automated-screening-notice")
    }
}

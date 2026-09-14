import SwiftUI

struct ThinkingDisclosure: View {
    let text: String
    let isThinking: Bool
    @State private var isExpanded = false
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.value) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: DesignSystem.Duration.fast.value)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: DesignSystem.Spacing.small.value) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: DesignSystem.Size.iconTiny, weight: .semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Text(isThinking ? "Thinking…" : "Thinking")
                        .font(DesignSystem.Typography.caption.value)
                        .fontWeight(.medium)
                    if isThinking {
                        ProgressView()
                            .controlSize(.mini)
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(isHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                .padding(.vertical, DesignSystem.Spacing.xs.value)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isHovered)
            .accessibilityLabel(isThinking ? "Thinking, in progress" : "Thinking")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint(isExpanded ? "Hide thinking summary" : "Show thinking summary")
            .accessibilityIdentifier("thinkingDisclosure")

            if isExpanded {
                Group {
                    if MarkdownRenderingGuard.fallbackReason(in: text) != nil {
                        Text(text).textSelection(.enabled)
                    } else {
                        MarkdownView(content: text, role: .assistant)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DesignSystem.Spacing.base.value)
                .background(DesignSystem.Colors.background, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
                .accessibilityIdentifier("thinkingSummaryText")
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
    }
}

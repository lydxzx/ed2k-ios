import SwiftUI
import UIKit

struct FilledButtonStyle: ButtonStyle {
    var color: Color
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 13 : 15, weight: .medium))
            .foregroundStyle(Color.white)
            .padding(.horizontal, compact ? 12 : 18)
            .frame(minHeight: compact ? 36 : 44)
            .background(color.opacity(configuration.isPressed ? 0.78 : 1))
            .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous))
    }
}

struct OutlineButtonStyle: ButtonStyle {
    var color: Color = Theme.text
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 13 : 15, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, compact ? 12 : 16)
            .frame(minHeight: compact ? 36 : 44)
            .background(Theme.card.opacity(configuration.isPressed ? 0.7 : 1))
            .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = 12) -> some View {
        self
            .padding(padding)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
    }
}

struct ClampedName: View {
    let text: String
    var fontSize: CGFloat = 14
    @State private var expanded = false

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: .medium))
            .foregroundStyle(Theme.text)
            .lineLimit(expanded ? nil : 2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.15)) {
                    expanded.toggle()
                }
            }
    }
}

struct TypeBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 4)
            .frame(minWidth: 43, minHeight: 20)
            .background(color.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct SourceBadge: View {
    let count: Int

    private var color: Color {
        if count == 0 { return Theme.danger }
        if count < 5 { return Theme.warn }
        return Theme.ok
    }

    var body: some View {
        Text("\(count) 源")
            .font(.system(size: 12))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }
}

struct StatusBadge: View {
    let status: String

    private var presentation: (text: String, color: Color) {
        switch status {
        case "downloading":
            return ("下载中", Theme.accent)
        case "waiting":
            return ("等待源", Theme.warn)
        case "paused":
            return ("已暂停", Theme.muted)
        case "error":
            return ("错误", Theme.danger)
        case "complete":
            return ("完成", Theme.ok)
        case "hashing":
            return ("校验中", Theme.accent)
        default:
            return (status.isEmpty ? "未知" : status, Theme.muted)
        }
    }

    var body: some View {
        Text(presentation.text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(presentation.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(presentation.color.opacity(0.12))
            .clipShape(Capsule())
    }
}

struct PriorityBadge: View {
    let priority: String

    private var presentation: (text: String, color: Color) {
        switch priority {
        case "high":
            return ("高优先", Theme.danger)
        case "low":
            return ("低优先", Theme.muted)
        default:
            return ("普通", Theme.muted)
        }
    }

    var body: some View {
        Text(presentation.text)
            .font(.system(size: 11))
            .foregroundStyle(presentation.color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(presentation.color.opacity(0.10))
            .clipShape(Capsule())
    }
}

struct ProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.play],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
        .frame(height: 8)
    }
}

struct ErrorBanner: View {
    let text: String
    var retry: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Theme.warn)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("重试", action: retry)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(10)
        .background(Theme.warn.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(Theme.muted)
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 16)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.82))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
            .allowsHitTesting(false)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct FileVisual {
    let label: String
    let color: Color
    let symbol: String

    static func of(_ name: String) -> FileVisual {
        let ext = MediaType.ext(name)
        if MediaType.videoExtensions.contains(ext) {
            return FileVisual(label: "VIDEO", color: Theme.play, symbol: "film")
        }
        if MediaType.audioExtensions.contains(ext) {
            return FileVisual(label: "AUDIO", color: Theme.accent, symbol: "music.note")
        }
        if MediaType.imageExtensions.contains(ext) {
            return FileVisual(label: "IMAGE", color: Theme.accent, symbol: "photo")
        }
        if MediaType.archiveExtensions.contains(ext) {
            return FileVisual(label: "ZIP", color: Theme.warn, symbol: "archivebox")
        }
        if MediaType.discExtensions.contains(ext) {
            return FileVisual(label: "DISC", color: Theme.muted, symbol: "opticaldisc")
        }
        if ["pdf", "epub", "txt", "doc", "docx"].contains(ext) {
            return FileVisual(label: ext.isEmpty ? "FILE" : String(ext.prefix(5)).uppercased(),
                              color: Theme.muted, symbol: "doc.text")
        }
        let label = ext.isEmpty ? "FILE" : String(ext.prefix(5)).uppercased()
        return FileVisual(label: label, color: Theme.muted, symbol: "folder")
    }
}

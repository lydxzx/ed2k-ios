import Combine
import MPVUI
import SwiftUI
import UIKit

private enum PlayerDragMode: Equatable {
    case seek
    case brightness
    case volume
}

private struct PlayerHUD: Equatable {
    let icon: String
    let text: String
}

@MainActor
private final class PlayerHolder: ObservableObject {
    let player: MPVPlayer

    init() {
        let configuration = MPVPlayerConfiguration(
            additionalOptions: [
                "keep-open": "yes",
                "sub-auto": "fuzzy",
                "audio-file-auto": "fuzzy",
                "network-timeout": "30",
                // 外网花生壳用自签证书，MPV 无法做 pinning；token 已在 TLS 内加密传输。
                "tls-verify": "no"
            ],
            automaticallyPlays: true,
            cache: MPVCacheConfiguration(
                mode: .automatic,
                maximumBytes: 96 * 1024 * 1024,
                maximumBackBytes: 32 * 1024 * 1024
            ),
            hardwareDecoding: .automatic,
            logLevel: .warning,
            networkCacheDuration: .seconds(15),
            videoOutput: .metal,
            volume: 100
        )
        player = MPVPlayer(configuration: configuration)
    }
}

@MainActor
struct PlayerScreen: View {
    let item: PlayerItem

    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @StateObject private var holder = PlayerHolder()
    @State private var seekValue: Double = 0
    @State private var isScrubbing = false
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?

    @State private var dragMode: PlayerDragMode?
    @State private var dragStartPosition: Double = 0
    @State private var dragStartBrightness: CGFloat = 0
    @State private var dragStartVolume: Double = 0
    @State private var dragHUD: PlayerHUD?
    @State private var hudTask: Task<Void, Never>?

    private let speeds: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2]

    init(item: PlayerItem) {
        self.item = item
    }

    private var player: MPVPlayer {
        holder.player
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            MPVVideoPlayer(player: player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .ignoresSafeArea()

            GeometryReader { proxy in
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        toggleControls()
                    }
                    .gesture(
                        DragGesture(minimumDistance: 15)
                            .onChanged { value in
                                handleDrag(value, size: proxy.size)
                            }
                            .onEnded { value in
                                endDrag(value)
                            }
                    )
            }
            .ignoresSafeArea()

            if player.state == .loading || player.state == .buffering {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .allowsHitTesting(false)
            }

            if player.state == .ended {
                replayView
            }

            if case let .failed(error) = player.state {
                errorView(error)
            }

            if let hud = dragHUD {
                hudView(hud)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .overlay(alignment: .top) {
            if controlsVisible {
                topBar
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if controlsVisible {
                bottomBar
                    .transition(.opacity)
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .task(id: item.id) {
            player.load(item.url)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            scheduleHide()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            hideTask?.cancel()
            hudTask?.cancel()
            player.stop()
        }
        .onChange(of: player.position) { _, newValue in
            guard !isScrubbing, dragMode != .seek else { return }
            seekValue = clamped(newValue.secondsDouble)
        }
        .onChange(of: player.state) { _, newState in
            if newState.isPlaying {
                scheduleHide()
            } else {
                hideTask?.cancel()
                controlsVisible = true
            }
        }
    }

    private var isLandscape: Bool {
        verticalSizeClass == .compact
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 10) {
            circleButton("xmark") {
                dismiss()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(item.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.65))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 18)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.62), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            sliderRow
            transportAndMenus
            errorLine
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, isLandscape ? 10 : 16)
        .padding(.bottom, 12)
        .background(
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }

    private var sliderRow: some View {
        HStack(spacing: 8) {
            Text(Fmt.clock(currentSeconds))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.white)
                .frame(width: 48, alignment: .trailing)

            Slider(
                value: $seekValue,
                in: 0...max(durationSeconds, 1),
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing {
                        player.seek(to: .milliseconds(Int64(seekValue * 1_000)))
                    }
                }
            )
            .tint(.white)
            .disabled(!player.isSeekable || durationSeconds <= 0)

            Text(Fmt.clock(durationSeconds))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.white)
                .frame(width: 48, alignment: .leading)
        }
    }

    private var transportRow: some View {
        HStack(spacing: 36) {
            Button {
                player.seek(by: .seconds(-10))
            } label: {
                Image(systemName: "gobackward.10")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)

            Button {
                player.togglePlayback()
            } label: {
                Image(systemName: player.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 46, height: 46)
            }
            .buttonStyle(.plain)

            Button {
                player.seek(by: .seconds(10))
            } label: {
                Image(systemName: "goforward.10")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)

            Button {
                player.toggleMute()
            } label: {
                Image(systemName: player.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var transportAndMenus: some View {
        if isLandscape {
            HStack(spacing: 18) {
                transportRow
                Spacer(minLength: 12)
                menuRow
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 10) {
                transportRow
                    .frame(maxWidth: .infinity)
                menuRow
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var menuRow: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(speeds, id: \.self) { rate in
                    Button {
                        player.setPlaybackRate(rate)
                    } label: {
                        if abs(player.playbackRate - rate) < 0.01 {
                            Label(rateLabel(rate), systemImage: "checkmark")
                        } else {
                            Text(rateLabel(rate))
                        }
                    }
                }
            } label: {
                Text(rateLabel(player.playbackRate))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(minWidth: 46, minHeight: 34)
                    .background(Color.black.opacity(0.30))
                    .clipShape(Capsule())
            }

            Menu {
                if player.audioTracks.isEmpty {
                    Text("无音轨")
                } else {
                    ForEach(player.audioTracks) { track in
                        Button {
                            player.selectTrack(track.id)
                        } label: {
                            if track.isSelected {
                                Label(trackTitle(track), systemImage: "checkmark")
                            } else {
                                Text(trackTitle(track))
                            }
                        }
                    }
                }
            } label: {
                controlIcon("waveform")
            }

            Menu {
                Button {
                    player.selectSubtitle(nil)
                } label: {
                    Text("关闭字幕")
                }
                if !player.subtitleTracks.isEmpty {
                    Divider()
                }
                ForEach(player.subtitleTracks) { track in
                    Button {
                        player.selectTrack(track.id)
                    } label: {
                        if track.isSelected {
                            Label(trackTitle(track), systemImage: "checkmark")
                        } else {
                            Text(trackTitle(track))
                        }
                    }
                }
            } label: {
                controlIcon("captions.bubble")
            }
        }
    }

    @ViewBuilder
    private var errorLine: some View {
        if let error = player.lastError {
            HStack {
                Text(error.message)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.orange)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
    }

    private func hudView(_ hud: PlayerHUD) -> some View {
        VStack(spacing: 6) {
            Image(systemName: hud.icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.white)
            Text(hud.text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
                .monospacedDigit()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.68))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .allowsHitTesting(false)
    }

    private var replayView: some View {
        Button {
            player.seek(to: .zero)
            player.play()
        } label: {
            Label("重新播放", systemImage: "arrow.counterclockwise")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(Color.black.opacity(0.55))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func errorView(_ error: MPVPlayerError) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30))
                .foregroundStyle(Color.orange)
            Text("播放失败")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
            Text(error.message)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            Button("关闭") {
                dismiss()
            }
            .buttonStyle(FilledButtonStyle(color: Theme.accent, compact: true))
        }
        .padding(20)
        .background(Color.black.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 24)
    }

    private func circleButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 38, height: 38)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func controlIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.white)
            .frame(width: 34, height: 34)
            .background(Color.black.opacity(0.30))
            .clipShape(Circle())
    }

    private func trackTitle(_ track: MPVMediaTrack) -> String {
        let parts = [track.title, track.language, track.codec].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        if !parts.isEmpty {
            return parts.joined(separator: " · ")
        }
        let prefix = track.type == .audio ? "音轨" : "字幕"
        return "\(prefix) \(track.mpvID)"
    }

    private func rateLabel(_ rate: Double) -> String {
        if abs(rate.rounded() - rate) < 0.001 {
            return "\(Int(rate.rounded()))x"
        }
        return String(format: "%.2gx", rate)
    }

    private var durationSeconds: Double {
        max(player.duration.secondsDouble, 0)
    }

    private var currentSeconds: Double {
        isScrubbing ? seekValue : player.position.secondsDouble
    }

    private func clamped(_ value: Double) -> Double {
        min(max(value, 0), max(durationSeconds, 0))
    }

    private func handleDrag(_ value: DragGesture.Value, size: CGSize) {
        if dragMode == nil {
            if abs(value.translation.width) > abs(value.translation.height) {
                dragMode = .seek
                dragStartPosition = player.position.secondsDouble
            } else if value.startLocation.x < size.width / 2 {
                dragMode = .brightness
                dragStartBrightness = UIScreen.main.brightness
            } else {
                dragMode = .volume
                dragStartVolume = player.volume
            }
        }

        guard let mode = dragMode else { return }
        switch mode {
        case .seek:
            let delta = Double(value.translation.width) / 6
            let target = clamped(dragStartPosition + delta)
            showHUD(
                icon: delta >= 0 ? "goforward" : "gobackward",
                text: "\(delta >= 0 ? "+" : "")\(Int(delta)) 秒  \(Fmt.clock(target))"
            )
        case .brightness:
            let delta = -Double(value.translation.height) / max(Double(size.height), 1)
            let newValue = min(max(Double(dragStartBrightness) + delta, 0), 1)
            UIScreen.main.brightness = CGFloat(newValue)
            showHUD(icon: "sun.max.fill", text: "亮度 \(Int(newValue * 100))%")
        case .volume:
            let delta = -Double(value.translation.height) / max(Double(size.height), 1) * 100
            let newValue = min(max(dragStartVolume + delta, 0), 100)
            player.setVolume(newValue)
            showHUD(
                icon: newValue <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                text: "音量 \(Int(newValue))%"
            )
        }
    }

    private func endDrag(_ value: DragGesture.Value) {
        if dragMode == .seek {
            let delta = Double(value.translation.width) / 6
            if durationSeconds > 0 {
                let target = clamped(dragStartPosition + delta)
                player.seek(to: .milliseconds(Int64(target * 1_000)))
            } else {
                player.seek(by: .milliseconds(Int64(delta * 1_000)))
            }
        }
        dragMode = nil
        if player.state.isPlaying {
            scheduleHide()
        }
    }

    private func showHUD(icon: String, text: String) {
        dragHUD = PlayerHUD(icon: icon, text: text)
        hudTask?.cancel()
        hudTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            dragHUD = nil
        }
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.18)) {
            controlsVisible.toggle()
        }
        if controlsVisible {
            scheduleHide()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard player.state.isPlaying else {
            controlsVisible = true
            return
        }
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            if player.state.isPlaying {
                withAnimation(.easeInOut(duration: 0.2)) {
                    controlsVisible = false
                }
            }
        }
    }
}

extension Duration {
    var secondsDouble: Double {
        let parts = components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1_000_000_000_000_000_000
    }
}

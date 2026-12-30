import SwiftUI
import Combine
import UIKit

@main
struct GrooveApp: App {
    @StateObject private var spotify = SpotifyModel()
    var body: some Scene {
        WindowGroup {
            PlayerScreen().environmentObject(spotify).preferredColorScheme(.dark)
        }
    }
}

enum DeckTheme: String, CaseIterable, Identifiable {
    case charcoal, walnut, midnight, sage, wine
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var background: Color {
        switch self {
        case .charcoal: return Color(red: 0.07, green: 0.075, blue: 0.083)
        case .walnut: return Color(red: 0.16, green: 0.105, blue: 0.075)
        case .midnight: return Color(red: 0.035, green: 0.075, blue: 0.13)
        case .sage: return Color(red: 0.085, green: 0.13, blue: 0.11)
        case .wine: return Color(red: 0.15, green: 0.055, blue: 0.085)
        }
    }
    var plate: Color {
        switch self {
        case .charcoal: return Color(red: 0.18, green: 0.19, blue: 0.21)
        case .walnut: return Color(red: 0.36, green: 0.23, blue: 0.14)
        case .midnight: return Color(red: 0.10, green: 0.18, blue: 0.28)
        case .sage: return Color(red: 0.23, green: 0.31, blue: 0.25)
        case .wine: return Color(red: 0.30, green: 0.12, blue: 0.17)
        }
    }
    var accent: Color {
        switch self {
        case .charcoal: return Color(red: 0.92, green: 0.80, blue: 0.59)
        case .walnut: return Color(red: 0.96, green: 0.75, blue: 0.48)
        case .midnight: return Color(red: 0.60, green: 0.76, blue: 1)
        case .sage: return Color(red: 0.77, green: 0.85, blue: 0.62)
        case .wine: return Color(red: 0.97, green: 0.66, blue: 0.64)
        }
    }
}

struct PlayerScreen: View {
    @EnvironmentObject private var spotify: SpotifyModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("deckTheme") private var selectedTheme = DeckTheme.charcoal.rawValue
    @AppStorage("keepScreenAwake") private var keepAwake = true
    @AppStorage("recordMotion") private var recordMotion = true
    @State private var settings = false
    @State private var immersive = false
    @State private var showControls = true
    private var theme: DeckTheme { DeckTheme(rawValue: selectedTheme) ?? .charcoal }

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height * 1.11
            ZStack {
                theme.background.ignoresSafeArea()
                RadialGradient(colors: [theme.plate.opacity(0.6), theme.background], center: .topLeading, startRadius: 30, endRadius: max(geo.size.width, geo.size.height) * 0.9)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, landscape ? 34 : 24)
                        .padding(.top, 12)
                        .opacity(immersive ? 0 : 1)
                        .allowsHitTesting(!immersive)
                    if landscape {
                        HStack(spacing: max(24, geo.size.width * 0.05)) {
                            Turntable(theme: theme, moving: recordMotion && (spotify.playback?.playing == true), hasTrack: spotify.playback?.song != nil)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            detailPanel(wide: true)
                                .frame(width: min(390, geo.size.width * 0.38))
                        }
                        .padding(.horizontal, 34)
                        .padding(.vertical, 15)
                    } else {
                        VStack(spacing: 20) {
                            Turntable(theme: theme, moving: recordMotion && (spotify.playback?.playing == true), hasTrack: spotify.playback?.song != nil)
                                .frame(maxHeight: .infinity)
                            detailPanel(wide: false)
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                    }
                    if !immersive {
                        bottomBar.padding(.horizontal, landscape ? 34 : 24).padding(.bottom, 10)
                    }
                }
                if immersive {
                    VStack {
                        HStack { Spacer(); Button { immersive = false } label: { Image(systemName: "arrow.down.right.and.arrow.up.left").font(.system(size: 18, weight: .semibold)).frame(width: 52, height: 52).background(.black.opacity(0.3), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Exit immersive view") }
                        Spacer()
                    }.padding(20)
                }
            }
        }
        .statusBar(hidden: true)
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $settings) {
            SettingsView()
                .environmentObject(spotify)
                .presentationDetents([.large])
        }
        .task(id: scenePhase) {
            if scenePhase == .active { await spotify.poll() }
        }
        .onAppear { updateAwake() }
        .onChange(of: scenePhase) { _ in updateAwake() }
        .onChange(of: keepAwake) { _ in updateAwake() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func updateAwake() {
        UIApplication.shared.isIdleTimerDisabled = keepAwake && scenePhase == .active
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 10) {
                Circle().fill(theme.accent).frame(width: 9, height: 9)
                Text("GROOVE").font(.system(size: 16, weight: .heavy, design: .monospaced)).tracking(4)
            }
            Spacer()
            Button { immersive.toggle() } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 18, weight: .medium)).frame(width: 48, height: 48)
            }.buttonStyle(.plain).accessibilityLabel("Immersive view")
            Button { settings = true } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 21, weight: .medium)).frame(width: 48, height: 48)
            }.buttonStyle(.plain).accessibilityLabel("Settings")
        }.foregroundStyle(.white.opacity(0.88))
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            Circle().fill(spotify.connected ? Color.green : theme.accent.opacity(0.6)).frame(width: 7, height: 7)
            Text(spotify.demo ? "PREVIEW · NO AUDIO" : spotify.connected ? "SPOTIFY CONNECT" : "OFFLINE")
                .font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.4)
            Spacer()
            if let playback = spotify.playback, spotify.connected {
                Image(systemName: "speaker.wave.2")
                Text(playback.device).lineLimit(1)
            }
            Button { Task { await spotify.refresh() } } label: {
                Image(systemName: "arrow.clockwise").frame(width: 36, height: 36)
            }.buttonStyle(.plain).accessibilityLabel("Refresh Spotify").disabled(!spotify.connected)
        }
        .font(.system(size: 12))
        .foregroundStyle(.white.opacity(0.55))
    }

    @ViewBuilder
    private func detailPanel(wide: Bool) -> some View {
        let playback = spotify.playback
        let song = playback?.song
        VStack(alignment: .leading, spacing: wide ? 27 : 17) {
            if let song {
                if wide {
                    Artwork(song: song, accent: theme.accent)
                        .frame(width: 140, height: 140)
                    songText(song, wide: wide)
                } else {
                    HStack(alignment: .center, spacing: 18) {
                        Artwork(song: song, accent: theme.accent).frame(width: 82, height: 82)
                        songText(song, wide: wide)
                        Spacer(minLength: 0)
                    }
                }
                ProgressControl(theme: theme, playback: playback, enabled: !spotify.isBusy && !(playback?.restricted ?? false))
                    .environmentObject(spotify)
                playbackControls
                if spotify.connected, spotify.status != "Connected" {
                    Text(spotify.status).font(.caption).foregroundStyle(theme.accent).fixedSize(horizontal: false, vertical: true)
                }
                if spotify.connected {
                    Button {
                        if let url = song.spotifyURL { UIApplication.shared.open(url) } else { openSpotify() }
                    } label: {
                        Label("Open in Spotify", systemImage: "arrow.up.right").font(.system(size: 12, weight: .medium))
                    }.buttonStyle(.plain).foregroundStyle(theme.accent)
                }
            } else {
                VStack(alignment: .leading, spacing: 15) {
                    Text(spotify.connected ? "Nothing playing" : "Your listening room.")
                        .font(.system(size: wide ? 39 : 32, weight: .semibold, design: .serif))
                        .foregroundStyle(.white.opacity(0.95))
                    Text(spotify.status)
                        .font(.system(size: 15)).foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    if spotify.connected {
                        Button(action: openSpotify) { Label("Open Spotify", systemImage: "arrow.up.right").frame(maxWidth: .infinity) }.buttonStyle(WarmButton(accent: theme.accent))
                    } else {
                        Button { settings = true } label: { Label("Connect Spotify", systemImage: "link").frame(maxWidth: .infinity) }.buttonStyle(WarmButton(accent: theme.accent))
                        Button { spotify.startDemo() } label: { Text("Preview the player").font(.system(size: 14, weight: .medium)) }
                            .buttonStyle(.plain).foregroundStyle(theme.accent).padding(.top, 4)
                    }
                }
                .padding(.bottom, 10)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func songText(_ song: Song, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: spotify.playback?.playing == true ? "waveform" : "pause.fill")
                Text(spotify.playback?.playing == true ? "NOW PLAYING" : "PAUSED").tracking(2.0)
            }.font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(theme.accent)
            Text(song.title)
                .font(.system(size: wide ? 38 : 29, weight: .semibold, design: .serif))
                .lineLimit(2).minimumScaleFactor(0.75)
            Text(song.artist).font(.system(size: wide ? 18 : 15)).foregroundStyle(.white.opacity(0.72)).lineLimit(2)
            if !song.album.isEmpty {
                Text(song.album).font(.system(size: 12)).foregroundStyle(.white.opacity(0.44)).lineLimit(1)
            }
        }.foregroundStyle(.white)
    }

    private var playbackControls: some View {
        HStack(spacing: 28) {
            Spacer(minLength: 0)
            Button { Task { await spotify.previous() } } label: {
                Image(systemName: "backward.fill").font(.system(size: 24, weight: .medium)).frame(width: 64, height: 64)
            }.buttonStyle(.plain).accessibilityLabel("Previous track")
            Button { Task { await spotify.toggle() } } label: {
                Image(systemName: spotify.playback?.playing == true ? "pause.fill" : "play.fill")
                    .font(.system(size: 27, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 76, height: 76)
                    .background(theme.accent, in: Circle())
                    .shadow(color: theme.accent.opacity(0.16), radius: 15, y: 4)
            }.buttonStyle(.plain).accessibilityLabel(spotify.playback?.playing == true ? "Pause" : "Play")
            Button { Task { await spotify.next() } } label: {
                Image(systemName: "forward.fill").font(.system(size: 24, weight: .medium)).frame(width: 64, height: 64)
            }.buttonStyle(.plain).accessibilityLabel("Next track")
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white.opacity(0.93))
        .disabled(spotify.isBusy || (spotify.playback?.restricted ?? false))
        .opacity((spotify.isBusy || (spotify.playback?.restricted ?? false)) ? 0.5 : 1)
    }

    private func openSpotify() {
        UIApplication.shared.open(URL(string: "spotify:")!) { opened in
            if !opened { UIApplication.shared.open(URL(string: "https://open.spotify.com")!) }
        }
    }
}

struct WarmButton: ButtonStyle {
    let accent: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 18).padding(.vertical, 16)
            .foregroundStyle(.black)
            .background(accent, in: RoundedRectangle(cornerRadius: 15))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct Artwork: View {
    let song: Song
    let accent: Color
    private var fallback: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.2))
            Image(systemName: "music.note").font(.system(size: 30, weight: .light)).foregroundStyle(accent)
        }
    }
    var body: some View {
        Group {
            if let url = song.artwork {
                AsyncImage(url: url) { image in image.resizable().aspectRatio(contentMode: .fit) } placeholder: { fallback }
            } else { fallback }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay { Rectangle().stroke(.white.opacity(0.08), lineWidth: 1) }
        .accessibilityLabel("Album artwork")
    }
}

struct ProgressControl: View {
    @EnvironmentObject private var spotify: SpotifyModel
    let theme: DeckTheme
    let playback: Playback?
    let enabled: Bool
    @State private var time = 0.0
    @State private var editing = false
    @State private var suppressUntil = Date.distantPast
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    private var duration: Double { max(1, playback?.song?.duration ?? 1) }

    var body: some View {
        VStack(spacing: 4) {
            Slider(value: $time, in: 0...duration, onEditingChanged: { active in
                editing = active
                if !active {
                    suppressUntil = Date().addingTimeInterval(1.5)
                    let target = time
                    Task { await spotify.seek(target) }
                }
            })
            .tint(theme.accent).disabled(!enabled || playback?.song == nil)
            .accessibilityLabel("Playback position")
            HStack {
                Text(format(time))
                Spacer()
                Text(format(playback?.song?.duration ?? 0))
            }.font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.58))
        }
        .onAppear { synchronize() }
        .onReceive(timer) { _ in synchronize() }
        .onChange(of: playback) { _ in synchronize() }
        .onChange(of: playback?.song?.id) { _ in suppressUntil = .distantPast; editing = false; synchronize() }
    }
    private func synchronize() {
        guard !editing, Date() >= suppressUntil else { return }
        time = min(duration, max(0, playback?.position ?? 0))
    }
    private func format(_ seconds: Double) -> String {
        let s = Int(max(0, seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

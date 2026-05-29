import SwiftUI
import AVFoundation

struct MonitorView: View {
    @StateObject private var camera   = CameraManager()
    @StateObject private var analyzer = SuspicionAnalyzer()

    @State private var isMonitoring  = false
    @State private var showReport    = false
    @State private var report: SessionReport?
    @State private var showPermAlert = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isMonitoring {
                // Full-screen camera
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()

                // Detection overlay
                OverlayView(persons: analyzer.trackedPersons)
                    .ignoresSafeArea()

                // HUD
                VStack {
                    topHUD
                    Spacer()
                    eventFeed
                    bottomBar
                }
                .ignoresSafeArea(edges: .bottom)

            } else {
                // Idle / startup screen
                startScreen
            }
        }
        .onAppear { camera.setup() }
        .alert(String(localized: "Camera Access Required"), isPresented: $showPermAlert) {
            Button(String(localized: "Open Settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "Please allow camera access in Settings to use GestureGuard."))
        }
        .sheet(isPresented: $showReport) {
            if let r = report { ReportView(report: r) }
        }
    }

    // MARK: - Sub-views

    private var startScreen: some View {
        VStack(spacing: 28) {
            Spacer()

            Image(systemName: "eye.trianglebadge.exclamationmark")
                .font(.system(size: 72))
                .foregroundColor(.ggAccent)
                .shadow(color: .ggAccent.opacity(0.5), radius: 20)

            Text("GestureGuard")
                .font(.system(size: 32, weight: .black, design: .rounded))
                .foregroundColor(.white)

            Text(String(localized: "Real-time motion analysis for theft prevention"))
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Spacer()

            Button { startMonitoring() } label: {
                Label(String(localized: "Start Monitoring"), systemImage: "record.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 16)
                    .background(Color.ggAccent)
                    .cornerRadius(16)
                    .shadow(color: .ggAccent.opacity(0.4), radius: 12)
            }
            .padding(.bottom, 60)
        }
        .background(Color.ggBG.ignoresSafeArea())
    }

    private var topHUD: some View {
        HStack {
            // REC indicator
            HStack(spacing: 6) {
                Circle().fill(Color.ggDanger).frame(width: 8, height: 8)
                    .opacity(Int(analyzer.elapsed * 2) % 2 == 0 ? 1 : 0.3)
                Text("REC")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.ggDanger)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.black.opacity(0.6)).cornerRadius(8)

            Spacer()

            // Timer
            Text(formatTime(analyzer.elapsed))
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundColor(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.black.opacity(0.6)).cornerRadius(8)

            Spacer()

            // Person count
            HStack(spacing: 4) {
                Image(systemName: "person.2")
                    .font(.system(size: 11))
                Text("\(analyzer.trackedPersons.count)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.black.opacity(0.6)).cornerRadius(8)
        }
        .padding(.horizontal, 16)
        .padding(.top, 60)
    }

    private var eventFeed: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(analyzer.recentEvents.prefix(4)) { ev in
                HStack(spacing: 8) {
                    Text(ev.timeString)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                    Text(String(localized: "Person") + " #\(ev.personIndex)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                    Text(ev.level.shortEmoji + " " + ev.level.label)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ev.level.color)
                    Spacer()
                    Text(ev.gesture.displayName)
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.5))
                }
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(Color.black.opacity(0.55))
                .cornerRadius(6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var bottomBar: some View {
        HStack(spacing: 20) {
            // Alert counters
            VStack(spacing: 2) {
                Text("\(analyzer.allEvents.filter { $0.level == .suspicious }.count)")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundColor(.ggWarn)
                Text(String(localized: "Suspicious"))
                    .font(.system(size: 10)).foregroundColor(.white.opacity(0.5))
            }
            VStack(spacing: 2) {
                Text("\(analyzer.allEvents.filter { $0.level == .verySuspicious }.count)")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundColor(.ggDanger)
                Text(String(localized: "Very Suspicious"))
                    .font(.system(size: 10)).foregroundColor(.white.opacity(0.5))
            }

            Spacer()

            // Stop button
            Button { stopMonitoring() } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().fill(Color.ggDanger)
                            .frame(width: 60, height: 60)
                            .shadow(color: .ggDanger.opacity(0.5), radius: 10)
                        RoundedRectangle(cornerRadius: 4).fill(Color.white)
                            .frame(width: 20, height: 20)
                    }
                    Text(String(localized: "Stop & Report"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.65))
    }

    // MARK: - Actions

    private func startMonitoring() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                guard granted else { showPermAlert = true; return }
                camera.onFrame = { [weak analyzer] buf in analyzer?.processFrame(buf) }
                camera.start()
                analyzer.start()
                isMonitoring = true
            }
        }
    }

    private func stopMonitoring() {
        camera.stop()
        let r = analyzer.stop()
        report       = r
        isMonitoring = false
        showReport   = true
    }

    private func formatTime(_ t: TimeInterval) -> String {
        let m = Int(t) / 60; let s = Int(t) % 60
        return String(format: "%02d:%02d", m, s)
    }
}

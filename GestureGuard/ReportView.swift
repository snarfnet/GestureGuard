import SwiftUI
import PDFKit

struct ReportView: View {
    let report: SessionReport
    @Environment(\.dismiss) private var dismiss
    @State private var showShareSheet = false
    @State private var pdfURL: URL?

    private var dateString: String {
        let f = DateFormatter()
        f.dateStyle = .long
        f.timeStyle = .short
        return f.string(from: report.startTime)
    }

    var body: some View {
        ZStack {
            Color.ggBG.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {

                    // Header
                    VStack(spacing: 6) {
                        HStack {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.title2)
                                .foregroundColor(.ggAccent)
                            Text("GestureGuard")
                                .font(.system(size: 20, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                        }
                        Text(String(localized: "Incident Report"))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.4))
                            .textCase(.uppercase)
                            .tracking(2)
                        Text(dateString)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .padding(.top, 32)

                    // Summary cards
                    HStack(spacing: 12) {
                        SummaryCard(icon: "clock",
                                    label: String(localized: "Duration"),
                                    value: report.formatDuration(),
                                    color: .ggAccent)
                        SummaryCard(icon: "person.2",
                                    label: String(localized: "Persons"),
                                    value: "\(report.totalPersonsDetected)",
                                    color: .ggAccent)
                    }
                    .padding(.horizontal, 20)

                    HStack(spacing: 12) {
                        SummaryCard(icon: "exclamationmark.triangle",
                                    label: String(localized: "Suspicious"),
                                    value: "\(report.suspiciousEvents.count)",
                                    color: .ggWarn)
                        SummaryCard(icon: "exclamationmark.octagon",
                                    label: String(localized: "Very Suspicious"),
                                    value: "\(report.verySuspiciousEvents.count)",
                                    color: .ggDanger)
                    }
                    .padding(.horizontal, 20)

                    // Event log
                    if report.events.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "checkmark.shield")
                                .font(.system(size: 40))
                                .foregroundColor(.ggAccent)
                            Text(String(localized: "No suspicious activity detected."))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .padding(30)
                        .background(Color.ggCard)
                        .cornerRadius(14)
                        .padding(.horizontal, 20)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            ReportSectionHeader(String(localized: "Event Log"))

                            ForEach(report.events) { ev in
                                EventRow(event: ev)
                            }
                        }
                        .padding(.vertical, 16)
                        .background(Color.ggCard)
                        .cornerRadius(14)
                        .padding(.horizontal, 20)
                    }

                    // Buttons
                    VStack(spacing: 12) {
                        Button { exportPDF() } label: {
                            Label(String(localized: "Export PDF"), systemImage: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color.ggAccent)
                                .cornerRadius(14)
                        }
                        Button { dismiss() } label: {
                            Text(String(localized: "New Session"))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white.opacity(0.6))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color.ggCard)
                                .cornerRadius(14)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let url = pdfURL {
                ShareSheet(items: [url])
            }
        }
    }

    // MARK: - PDF Export

    private func exportPDF() {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            drawPDF(in: ctx.cgContext)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GestureGuard_Report_\(Int(report.startTime.timeIntervalSince1970)).pdf")
        try? data.write(to: url)
        pdfURL = url
        showShareSheet = true
    }

    private func drawPDF(in context: CGContext) {
        let pageW: CGFloat = 595
        var y: CGFloat = 40

        // Title
        let title = "GestureGuard — Incident Report" as NSString
        title.draw(at: CGPoint(x: 40, y: y),
                   withAttributes: [.font: UIFont.systemFont(ofSize: 18, weight: .bold),
                                    .foregroundColor: UIColor.black])
        y += 28

        // Date
        let dateLine = dateString as NSString
        dateLine.draw(at: CGPoint(x: 40, y: y),
                      withAttributes: [.font: UIFont.systemFont(ofSize: 11),
                                       .foregroundColor: UIColor.gray])
        y += 24

        // Divider
        context.setStrokeColor(UIColor.lightGray.cgColor)
        context.move(to: CGPoint(x: 40, y: y)); context.addLine(to: CGPoint(x: pageW - 40, y: y))
        context.strokePath(); y += 16

        // Stats
        let stats = [
            (String(localized: "Duration"), report.formatDuration()),
            (String(localized: "Persons Detected"), "\(report.totalPersonsDetected)"),
            (String(localized: "Suspicious Events"), "\(report.suspiciousEvents.count)"),
            (String(localized: "Very Suspicious Events"), "\(report.verySuspiciousEvents.count)"),
        ]
        for (k, v) in stats {
            (k as NSString).draw(at: CGPoint(x: 40, y: y),
                                 withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
            (v as NSString).draw(at: CGPoint(x: 220, y: y),
                                 withAttributes: [.font: UIFont.boldSystemFont(ofSize: 11)])
            y += 18
        }
        y += 10

        // Event table header
        context.setFillColor(UIColor(white: 0.92, alpha: 1).cgColor)
        context.fill(CGRect(x: 40, y: y, width: pageW - 80, height: 20))
        let headers = ["Time", "Person", "Level", "Gesture"]
        let colX: [CGFloat] = [44, 110, 170, 300]
        for (i, h) in headers.enumerated() {
            (h as NSString).draw(at: CGPoint(x: colX[i], y: y + 4),
                                 withAttributes: [.font: UIFont.boldSystemFont(ofSize: 9),
                                                  .foregroundColor: UIColor.darkGray])
        }
        y += 22

        for ev in report.events {
            let rowColor: UIColor = ev.level == .verySuspicious
                ? UIColor(red: 1, green: 0.9, blue: 0.9, alpha: 1)
                : ev.level == .suspicious
                    ? UIColor(red: 1, green: 0.97, blue: 0.85, alpha: 1)
                    : UIColor.white
            context.setFillColor(rowColor.cgColor)
            context.fill(CGRect(x: 40, y: y, width: pageW - 80, height: 16))

            let cells = [ev.timeString,
                         "#\(ev.personIndex)",
                         ev.level.label,
                         ev.gesture.displayName]
            for (i, cell) in cells.enumerated() {
                (cell as NSString).draw(at: CGPoint(x: colX[i], y: y + 3),
                                        withAttributes: [.font: UIFont.systemFont(ofSize: 8)])
            }
            y += 17
            if y > 800 { break }  // simple page overflow guard
        }

        // Footer
        let footer = "Generated by GestureGuard" as NSString
        footer.draw(at: CGPoint(x: 40, y: 820),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 8),
                                     .foregroundColor: UIColor.lightGray])
    }
}

// MARK: - Sub-views

private struct SummaryCard: View {
    let icon: String; let label: String; let value: String; let color: Color
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundColor(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.system(size: 22, weight: .black, design: .rounded)).foregroundColor(.white)
                Text(label).font(.caption).foregroundColor(.white.opacity(0.5))
            }
            Spacer()
        }
        .padding(14).background(Color.ggCard).cornerRadius(12)
    }
}

private struct EventRow: View {
    let event: SuspicionEvent
    var body: some View {
        HStack(spacing: 10) {
            Text(event.timeString)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))
                .frame(width: 60, alignment: .leading)
            Text("#\(event.personIndex)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 28)
            Text(event.level.shortEmoji + " " + event.level.label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(event.level.color)
            Spacer()
            Text(event.gesture.displayName)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.4))
        }
        .padding(.horizontal, 16)
    }
}

private struct ReportSectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white.opacity(0.4))
            .textCase(.uppercase)
            .tracking(1.2)
            .padding(.horizontal, 16)
    }
}

// MARK: - Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

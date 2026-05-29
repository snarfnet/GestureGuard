import Foundation
import SwiftUI

// MARK: - Colors

extension Color {
    static let ggBG      = Color(red: 0.04, green: 0.05, blue: 0.06)
    static let ggAccent  = Color(red: 0.00, green: 0.85, blue: 0.45)
    static let ggWarn    = Color(red: 1.00, green: 0.76, blue: 0.00)
    static let ggDanger  = Color(red: 1.00, green: 0.22, blue: 0.22)
    static let ggCard    = Color.white.opacity(0.07)
}

// MARK: - Suspicion Level

enum SuspicionLevel: Int, Codable, Comparable {
    case normal         = 0
    case suspicious     = 1
    case verySuspicious = 2

    static func < (a: SuspicionLevel, b: SuspicionLevel) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .normal:         return String(localized: "Normal")
        case .suspicious:     return String(localized: "Suspicious")
        case .verySuspicious: return String(localized: "Very Suspicious")
        }
    }

    var shortEmoji: String {
        switch self {
        case .normal:         return ""
        case .suspicious:     return "⚠"
        case .verySuspicious: return "🔴"
        }
    }

    var color: Color {
        switch self {
        case .normal:         return .ggAccent
        case .suspicious:     return .ggWarn
        case .verySuspicious: return .ggDanger
        }
    }
}

// MARK: - Detected Gesture

enum DetectedGesture: String, Codable, CaseIterable {
    case pocketReach  = "pocket_reach"
    case headScan     = "head_scan"
    case concealment  = "concealment"

    var score: Double {
        switch self {
        case .pocketReach: return 22
        case .headScan:    return 13
        case .concealment: return 28
        }
    }

    var displayName: String {
        switch self {
        case .pocketReach: return String(localized: "gesture.pocket")
        case .headScan:    return String(localized: "gesture.headscan")
        case .concealment: return String(localized: "gesture.concealment")
        }
    }
}

// MARK: - Tracked Person (internal, mutable)

struct TrackedPerson: Identifiable {
    let id: UUID
    var displayIndex: Int           // 1-based label shown in UI
    var bbox: CGRect                // Vision-normalized bounding box
    var score: Double               // suspicion score 0–100
    var level: SuspicionLevel       // current computed level
    var reportedLevel: SuspicionLevel  // last level that fired an event (avoid duplicates)
    var lastSeen: Date
    var pocketDuration: Double      // seconds wrist near pocket
    var concealmentDuration: Double // seconds wrist hidden at torso
    var noseXHistory: [CGFloat]     // last N nose X positions for head-scan detection
    var cooldowns: [String: Date]   // gesture key → re-fire allowed after this Date
    var lastGesture: DetectedGesture = .pocketReach
}

// MARK: - Suspicion Event (persisted in report)

struct SuspicionEvent: Identifiable, Codable {
    let id: UUID
    let timestamp: Date
    let timeString: String          // HH:mm:ss
    let personIndex: Int
    let level: SuspicionLevel
    let gesture: DetectedGesture

    init(timestamp: Date = Date(), personIndex: Int,
         level: SuspicionLevel, gesture: DetectedGesture) {
        self.id = UUID()
        self.timestamp = timestamp
        self.personIndex = personIndex
        self.level = level
        self.gesture = gesture
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        self.timeString = f.string(from: timestamp)
    }
}

// MARK: - Session Report

struct SessionReport: Identifiable {
    let id = UUID()
    let startTime: Date
    let endTime: Date
    let events: [SuspicionEvent]
    let totalPersonsDetected: Int

    var duration: TimeInterval { endTime.timeIntervalSince(startTime) }

    var suspiciousEvents: [SuspicionEvent] {
        events.filter { $0.level == .suspicious }
    }
    var verySuspiciousEvents: [SuspicionEvent] {
        events.filter { $0.level == .verySuspicious }
    }
    var involvedPersons: Set<Int> {
        Set(events.map { $0.personIndex })
    }

    func formatDuration() -> String {
        let m = Int(duration) / 60
        let s = Int(duration) % 60
        return String(format: "%d:%02d", m, s)
    }
}

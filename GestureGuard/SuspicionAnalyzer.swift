import Foundation
import AVFoundation
import Vision
import Combine

class SuspicionAnalyzer: ObservableObject {

    // MARK: - Published (main thread)
    @Published var trackedPersons: [TrackedPerson] = []
    @Published var recentEvents: [SuspicionEvent] = []
    @Published var allEvents: [SuspicionEvent] = []
    @Published var elapsed: TimeInterval = 0
    @Published var isActive = false

    // MARK: - Internal state (camera queue only)
    private var persons: [TrackedPerson] = []
    private var personCounter = 0
    private var frameCounter = 0

    // MARK: - Timers (main thread)
    private var startTime: Date?
    private var elapsedTimer: Timer?

    // MARK: - Thresholds
    private let scoreThresholdSuspicious: Double     = 25
    private let scoreThresholdVerySuspicious: Double = 55
    private let scoreDecayPerSecond: Double          = 4
    private let analysisEveryNFrames = 3

    // MARK: - Start / Stop

    func start() {
        DispatchQueue.main.async {
            self.persons        = []
            self.personCounter  = 0
            self.frameCounter   = 0
            self.allEvents      = []
            self.recentEvents   = []
            self.elapsed        = 0
            self.isActive       = true
            self.startTime      = Date()
            self.elapsedTimer   = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self, let s = self.startTime else { return }
                self.elapsed = Date().timeIntervalSince(s)
            }
        }
    }

    func stop() -> SessionReport {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        isActive = false
        return SessionReport(
            startTime: startTime ?? Date(),
            endTime: Date(),
            events: allEvents,
            totalPersonsDetected: personCounter
        )
    }

    // MARK: - Frame processing (called from camera queue)

    func processFrame(_ buffer: CMSampleBuffer) {
        frameCounter += 1
        guard frameCounter % analysisEveryNFrames == 0 else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(buffer) else { return }

        let request = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                            orientation: .up, options: [:])
        try? handler.perform([request])

        let observations = request.results ?? []
        let now = Date()
        let dt = Double(analysisEveryNFrames) / 30.0  // approx time per analysis step

        analyse(observations: observations, now: now, dt: dt)
    }

    // MARK: - Core analysis (camera queue)

    private func analyse(observations: [VNHumanBodyPoseObservation],
                         now: Date, dt: Double) {
        // Match observations → existing persons
        var updated = persons
        var matched = Set<UUID>()

        for obs in observations {
            let bbox = boundingBoxFromPose(obs)

            // Find best IoU match
            var bestIdx: Int? = nil
            var bestScore: CGFloat = 0.22
            for (i, p) in updated.enumerated() where !matched.contains(p.id) {
                let s = iou(bbox, p.bbox)
                if s > bestScore { bestScore = s; bestIdx = i }
            }

            if let idx = bestIdx {
                matched.insert(updated[idx].id)
                updated[idx].bbox    = bbox
                updated[idx].lastSeen = now
                applyGestures(obs, to: &updated[idx], dt: dt, now: now)
                updated[idx].score = max(0, updated[idx].score - scoreDecayPerSecond * dt)
            } else {
                // New person
                personCounter += 1
                var p = TrackedPerson(
                    id: UUID(), displayIndex: personCounter,
                    bbox: bbox, score: 0,
                    level: .normal, reportedLevel: .normal,
                    lastSeen: now,
                    pocketDuration: 0, concealmentDuration: 0,
                    noseXHistory: [], cooldowns: [:]
                )
                applyGestures(obs, to: &p, dt: dt, now: now)
                updated.append(p)
            }
        }

        // Prune stale
        updated = updated.filter { now.timeIntervalSince($0.lastSeen) < 2.5 }

        // Compute levels and fire events
        var newEvents: [SuspicionEvent] = []
        for i in 0..<updated.count {
            let newLevel: SuspicionLevel =
                updated[i].score >= scoreThresholdVerySuspicious ? .verySuspicious :
                updated[i].score >= scoreThresholdSuspicious     ? .suspicious :
                                                                    .normal
            updated[i].level = newLevel

            if newLevel != .normal, newLevel > updated[i].reportedLevel {
                let event = SuspicionEvent(
                    timestamp: now,
                    personIndex: updated[i].displayIndex,
                    level: newLevel,
                    gesture: updated[i].lastGesture
                )
                newEvents.append(event)
                updated[i].reportedLevel = newLevel
            }

            // Allow downgrade so future escalation re-fires
            if newLevel < updated[i].reportedLevel {
                updated[i].reportedLevel = newLevel
            }
        }

        persons = updated

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.trackedPersons = updated
            if !newEvents.isEmpty {
                self.allEvents.append(contentsOf: newEvents)
                self.recentEvents = Array(self.allEvents.suffix(6).reversed())
            }
        }
    }

    // MARK: - Gesture detection

    private func applyGestures(_ obs: VNHumanBodyPoseObservation,
                                to person: inout TrackedPerson,
                                dt: Double, now: Date) {
        guard let joints = try? obs.recognizedPoints(.all) else { return }

        let lw = joints[.leftWrist]
        let rw = joints[.rightWrist]
        let lh = joints[.leftHip]
        let rh = joints[.rightHip]
        let ls = joints[.leftShoulder]
        let rs = joints[.rightShoulder]
        let nose = joints[.nose]

        // --- Pocket reach ---
        let pocketThresh: CGFloat = 0.10
        let minConf: Float = 0.35
        let leftPocket  = validDist(lw, lh, minConf) < pocketThresh
        let rightPocket = validDist(rw, rh, minConf) < pocketThresh

        if leftPocket || rightPocket {
            person.pocketDuration += dt
            if person.pocketDuration >= 0.6 {
                tryAddScore(.pocketReach, to: &person, now: now)
            }
        } else {
            person.pocketDuration = max(0, person.pocketDuration - dt)
        }

        // --- Head scan ---
        if let nose, nose.confidence > minConf {
            person.noseXHistory.append(nose.location.x)
            if person.noseXHistory.count > 18 { person.noseXHistory.removeFirst() }
            if person.noseXHistory.count >= 10 {
                let range = person.noseXHistory.max()! - person.noseXHistory.min()!
                if range > 0.18 { tryAddScore(.headScan, to: &person, now: now) }
            }
        }

        // --- Concealment (wrist inside torso box) ---
        if let ls, let rs, let lh, let rh,
           ls.confidence > minConf, rs.confidence > minConf,
           lh.confidence > minConf, rh.confidence > minConf {

            let xMin = min(ls.location.x, rs.location.x) - 0.04
            let xMax = max(ls.location.x, rs.location.x) + 0.04
            let yMin = min(lh.location.y, rh.location.y)
            let yMax = max(ls.location.y, rs.location.y)

            let wristInBox = { (w: VNRecognizedPoint?) -> Bool in
                guard let w, w.confidence > minConf else { return false }
                return w.location.x > xMin && w.location.x < xMax
                    && w.location.y > yMin && w.location.y < yMax
            }

            if wristInBox(lw) || wristInBox(rw) {
                person.concealmentDuration += dt
                if person.concealmentDuration >= 1.2 {
                    tryAddScore(.concealment, to: &person, now: now)
                }
            } else {
                person.concealmentDuration = max(0, person.concealmentDuration - dt * 0.5)
            }
        }
    }

    private func tryAddScore(_ gesture: DetectedGesture,
                              to person: inout TrackedPerson, now: Date) {
        let key = gesture.rawValue
        if let cd = person.cooldowns[key], now < cd { return }
        person.score = min(100, person.score + gesture.score)
        person.lastGesture = gesture
        person.cooldowns[key] = now + 5  // 5-second cooldown per gesture
    }

    // MARK: - Helpers

    private func validDist(_ a: VNRecognizedPoint?, _ b: VNRecognizedPoint?,
                            _ minConf: Float) -> CGFloat {
        guard let a, let b, a.confidence > minConf, b.confidence > minConf else {
            return .infinity
        }
        let dx = a.location.x - b.location.x
        let dy = a.location.y - b.location.y
        return sqrt(dx * dx + dy * dy)
    }

    private func boundingBoxFromPose(_ obs: VNHumanBodyPoseObservation) -> CGRect {
        guard let joints = try? obs.recognizedPoints(.all) else { return CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.6) }
        let pts = joints.values.filter { $0.confidence > 0.1 }.map { $0.location }
        guard !pts.isEmpty else { return CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.6) }
        let xs = pts.map { $0.x }; let ys = pts.map { $0.y }
        let pad: CGFloat = 0.05
        let x = max(0, xs.min()! - pad); let y = max(0, ys.min()! - pad)
        let w = min(1 - x, xs.max()! - xs.min()! + pad * 2)
        let h = min(1 - y, ys.max()! - ys.min()! + pad * 2)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func iou(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let inter = a.intersection(b)
        if inter.isNull { return 0 }
        let interArea = inter.width * inter.height
        let unionArea = a.width * a.height + b.width * b.height - interArea
        return unionArea > 0 ? interArea / unionArea : 0
    }
}

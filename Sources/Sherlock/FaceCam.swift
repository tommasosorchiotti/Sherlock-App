import AppKit
import AVFoundation
import SwiftUI
import Vision

/// Camera e Vision, tutto sul Mac: riconosce i tuoi gesti e misura le tue espressioni per lo Specchio.
/// Inquadra solo te. Nessuna immagine viene salvata o inviata, e non si deducono emozioni.
final class FaceCam: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "sherlock.facecam")
    private var configured = false
    private(set) var running = false

    /// chiamate sul thread principale
    var onGesture: ((HandGesture) -> Void)?
    var onMetrics: ((MirrorMetrics) -> Void)?
    var onError: ((String) -> Void)?

    // stato dell'elaborazione (solo sulla coda della camera)
    private var lastProcess = Date.distantPast
    private var lastPublish = Date.distantPast
    private var candidate: HandGesture?
    private var candidateSince = Date()
    private var lastFired = Date.distantPast
    private var armed = true
    private var smileBase = 0.0
    private var browBase = 0.0
    private var lastCenter: CGPoint?
    private var movement = 0.0
    private var gazeLog: [(Date, Bool)] = []
    private var metrics = MirrorMetrics()

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            queue.async { self.startOnQueue() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                if ok { self.queue.async { self.startOnQueue() } }
                else { self.report("Camera permission denied. Turn it on in Privacy & Security > Camera.") }
            }
        default:
            report("Camera permission denied. Turn it on in System Settings > Privacy & Security > Camera.")
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            self.running = false
        }
    }

    private func report(_ msg: String) {
        DispatchQueue.main.async { self.onError?(msg) }
    }

    private func startOnQueue() {
        if !configured {
            session.beginConfiguration()
            session.sessionPreset = .vga640x480
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                session.commitConfiguration()
                report("No camera available.")
                return
            }
            session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            configured = true
        }
        if !session.isRunning { session.startRunning() }
        running = true
        Log.write("camera on for gestures and Mirror")
    }

    // MARK: elaborazione di un fotogramma (circa 8 al secondo)

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = Date()
        guard now.timeIntervalSince(lastProcess) >= 0.12,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastProcess = now

        let faceReq = VNDetectFaceLandmarksRequest()
        let handReq = VNDetectHumanHandPoseRequest()
        handReq.maximumHandCount = 2
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up, options: [:])
        try? handler.perform([faceReq, handReq])

        guard let face = (faceReq.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else {
            metrics.face = false
            publish(now)
            candidate = nil
            return
        }
        let fb = face.boundingBox
        func pts(_ region: VNFaceLandmarkRegion2D?) -> [CGPoint] {
            (region?.normalizedPoints ?? []).map { CGPoint(x: fb.minX + $0.x * fb.width, y: fb.minY + $0.y * fb.height) }
        }
        let lips = pts(face.landmarks?.outerLips)
        let brows = pts(face.landmarks?.leftEyebrow) + pts(face.landmarks?.rightEyebrow)
        let eyes = pts(face.landmarks?.leftEye) + pts(face.landmarks?.rightEye)
        let nose = pts(face.landmarks?.nose)

        updateMetrics(fb: fb, lips: lips, brows: brows, eyes: eyes, nose: nose, now: now)

        // punte delle dita affidabili
        var tips: [CGPoint] = []
        var thumbsUp = false
        for hand in handReq.results ?? [] {
            guard let p = try? hand.recognizedPoints(.all) else { continue }
            func ok(_ j: VNHumanHandPoseObservation.JointName) -> CGPoint? {
                guard let r = p[j], r.confidence > 0.3 else { return nil }
                return r.location
            }
            for j in [VNHumanHandPoseObservation.JointName.thumbTip, .indexTip, .middleTip, .ringTip] {
                if let t = ok(j) { tips.append(t) }
            }
            if Self.isThumbsUp(ok, faceBox: fb) { thumbsUp = true }
        }

        var seen: HandGesture?
        if let mouth = Self.center(lips), tips.contains(where: { Self.dist($0, mouth) < fb.width * 0.22 }) {
            seen = .bocca
        } else if Self.nearEar(tips, fb: fb, eyes: eyes, nose: nose) {
            seen = .orecchio
        } else if Self.onForehead(tips, fb: fb, brows: brows) {
            seen = .fronte
        } else if thumbsUp {
            seen = .pollice
        }
        track(seen, now: now)
        publish(now)
    }

    /// Un gesto vale se resta fermo almeno 0,6 secondi. Poi serve una pausa prima del successivo.
    private func track(_ seen: HandGesture?, now: Date) {
        guard let seen else {
            candidate = nil
            armed = true
            return
        }
        if seen != candidate {
            candidate = seen
            candidateSince = now
            return
        }
        if armed, now.timeIntervalSince(candidateSince) >= 0.6, now.timeIntervalSince(lastFired) >= 3.5 {
            armed = false
            lastFired = now
            DispatchQueue.main.async { self.onGesture?(seen) }
        }
    }

    private func updateMetrics(fb: CGRect, lips: [CGPoint], brows: [CGPoint], eyes: [CGPoint], nose: [CGPoint], now: Date) {
        metrics.face = true
        // sorriso: larghezza della bocca rispetto alla tua media lenta
        if let minX = lips.map(\.x).min(), let maxX = lips.map(\.x).max() {
            let ratio = Double((maxX - minX) / fb.width)
            smileBase = smileBase == 0 ? ratio : smileBase * 0.995 + ratio * 0.005
            metrics.smile = Self.clamp((ratio / smileBase - 1) / 0.12)
        }
        // sopracciglia: distanza dagli occhi rispetto alla tua media
        if let by = Self.center(brows)?.y, let ey = Self.center(eyes)?.y {
            let dist = Double((by - ey) / fb.height)
            browBase = browBase == 0 ? dist : browBase * 0.995 + dist * 0.005
            metrics.brows = Self.clamp((dist / max(browBase, 0.001) - 1) / 0.15)
        }
        // sguardo verso la camera: naso al centro del volto
        if let n = Self.center(nose) {
            let frontal = abs(n.x - fb.midX) / fb.width < 0.08
            gazeLog.append((now, frontal))
            gazeLog.removeAll { now.timeIntervalSince($0.0) > 60 }
            metrics.gaze = Double(gazeLog.filter { $0.1 }.count) / Double(max(1, gazeLog.count))
        }
        // movimento della testa
        let c = CGPoint(x: fb.midX, y: fb.midY)
        if let last = lastCenter {
            let step = Double(Self.dist(c, last) / fb.width) * 12
            movement = movement * 0.9 + min(1, step) * 0.1
        }
        lastCenter = c
        metrics.movement = Self.clamp(movement * 3)
    }

    private func publish(_ now: Date) {
        guard now.timeIntervalSince(lastPublish) >= 0.5 else { return }
        lastPublish = now
        let m = metrics
        DispatchQueue.main.async { self.onMetrics?(m) }
    }

    // MARK: geometria

    static func clamp(_ v: Double) -> Double { max(0, min(1, v)) }

    static func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    static func center(_ p: [CGPoint]) -> CGPoint? {
        guard !p.isEmpty else { return nil }
        return CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: p.map(\.y).reduce(0, +) / CGFloat(p.count))
    }

    /// Orecchie: ai lati del volto, tra l'altezza degli occhi e quella del naso.
    static func nearEar(_ tips: [CGPoint], fb: CGRect, eyes: [CGPoint], nose: [CGPoint]) -> Bool {
        let eyeY = center(eyes)?.y ?? fb.midY + fb.height * 0.15
        let noseY = center(nose)?.y ?? fb.midY
        let low = noseY - fb.height * 0.12
        let high = eyeY + fb.height * 0.12
        return tips.contains { t in
            guard t.y >= low, t.y <= high else { return false }
            let leftSide = t.x >= fb.minX - fb.width * 0.25 && t.x <= fb.minX + fb.width * 0.08
            let rightSide = t.x >= fb.maxX - fb.width * 0.08 && t.x <= fb.maxX + fb.width * 0.25
            return leftSide || rightSide
        }
    }

    /// Fronte: sopra le sopracciglia, dentro la larghezza del volto.
    static func onForehead(_ tips: [CGPoint], fb: CGRect, brows: [CGPoint]) -> Bool {
        let browY = brows.map(\.y).max() ?? fb.maxY - fb.height * 0.2
        return tips.contains { t in
            t.y >= browY + fb.height * 0.02 && t.y <= fb.maxY + fb.height * 0.25 &&
            t.x >= fb.minX + fb.width * 0.12 && t.x <= fb.maxX - fb.width * 0.12
        }
    }

    /// Pollice in su: pollice dritto verso l'alto, altre dita chiuse, mano lontana dal volto.
    static func isThumbsUp(_ ok: (VNHumanHandPoseObservation.JointName) -> CGPoint?, faceBox fb: CGRect) -> Bool {
        guard let tip = ok(.thumbTip), let ip = ok(.thumbIP), let wrist = ok(.wrist), let indexMCP = ok(.indexMCP) else { return false }
        let palm = dist(wrist, indexMCP)
        guard palm > 0.02 else { return false }
        guard tip.y > ip.y + palm * 0.35, tip.y > indexMCP.y + palm * 0.5 else { return false }
        let pairs: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] =
            [(.indexTip, .indexMCP), (.middleTip, .middleMCP), (.ringTip, .ringMCP)]
        for (t, m) in pairs {
            guard let tp = ok(t), let mp = ok(m) else { return false }
            if dist(tp, mp) > palm * 0.75 { return false }   // dito disteso: non è un pollice in su
        }
        return !fb.insetBy(dx: -fb.width * 0.1, dy: -fb.height * 0.1).contains(tip)
    }
}

/// Anteprima della camera, specchiata come in una videochiamata.
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: NSView {
        let preview = AVCaptureVideoPreviewLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer = CALayer()
            preview.videoGravity = .resizeAspectFill
            layer?.addSublayer(preview)
        }
        required init?(coder: NSCoder) { nil }
        override func layout() {
            super.layout()
            preview.frame = bounds
            if let c = preview.connection, c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = true
            }
        }
    }

    func makeNSView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.preview.session = session
        return v
    }

    func updateNSView(_ nsView: PreviewView, context: Context) {
        if nsView.preview.session !== session { nsView.preview.session = session }
    }
}

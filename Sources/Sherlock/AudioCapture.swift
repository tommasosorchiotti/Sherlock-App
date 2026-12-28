import Foundation
import AVFoundation
import ScreenCaptureKit
import CoreMedia

/// La tua voce, dal microfono.
final class MicCapture {
    private let engine = AVAudioEngine()
    private var running = false

    func start(handler: @escaping (AVAudioPCMBuffer) -> Void) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "Sherlock", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No microphone available"])
        }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            handler(buffer)
        }
        engine.prepare()
        try engine.start()
        running = true
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
    }
}

/// L'audio che esce dal Mac: le voci degli altri in Zoom, Meet, Teams.
/// Usa ScreenCaptureKit, quindi chiede il permesso "Registrazione schermo e audio di sistema".
final class SystemAudioCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "sherlock.systemaudio")
    private var handler: ((AVAudioPCMBuffer) -> Void)?
    var onStop: ((String) -> Void)?

    func start(handler: @escaping (AVAudioPCMBuffer) -> Void) async throws {
        self.handler = handler
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else {
            throw NSError(domain: "Sherlock", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "No display found to capture audio from"])
        }
        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48_000
        config.channelCount = 1
        // Il video non serve: lo riduciamo al minimo.
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)

        let s = SCStream(filter: filter, configuration: config, delegate: self)
        try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await s.startCapture()
        stream = s
    }

    func stop() async {
        guard let s = stream else { return }
        stream = nil
        try? await s.stopCapture()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid,
              let pcm = Self.pcmBuffer(from: sampleBuffer) else { return }
        handler?(pcm)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let msg = error.localizedDescription
        onMain { self.onStop?(msg) }
    }

    private static func pcmBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let desc = sampleBuffer.formatDescription,
              var asbd = desc.audioStreamBasicDescription,
              let format = AVAudioFormat(streamDescription: &asbd) else { return nil }
        let frames = AVAudioFrameCount(sampleBuffer.numSamples)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
        return status == 0 ? buffer : nil
    }
}

/// Volume istantaneo dei due flussi, per l'onda animata nel pannello.
final class LevelMeter {
    private let lock = NSLock()
    private var value: Double = 0
    private var count = 0

    /// Quanti blocchi audio sono arrivati: se resta a zero, l'audio non entra.
    var buffers: Int {
        lock.lock(); defer { lock.unlock() }
        return count
    }

    func reset() {
        lock.lock(); value = 0; count = 0; lock.unlock()
    }

    func push(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); count += 1; lock.unlock()
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let n = Int(buffer.frameLength)
        let ch = data[0]
        var sum: Float = 0
        var i = 0
        while i < n { sum += ch[i] * ch[i]; i += 4 }
        let rms = Double(sqrt(sum / Float(max(1, n / 4))))
        let normalized = min(1, rms * 9)
        lock.lock()
        value = max(value, normalized)
        lock.unlock()
    }

    /// Legge il picco recente e lo fa decadere.
    func read() -> Double {
        lock.lock(); defer { lock.unlock() }
        let v = value
        value *= 0.55
        return v
    }
}

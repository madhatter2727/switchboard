import AVFoundation
import Speech
import WebKit

/// Nov 13 (Tara's notes, item 2): hands-free Talk mode, listening side.
/// Uses the same on-device recognizer as the mic button (macOS 26 SpeechAnalyzer + SpeechTranscriber,
/// en-US model already installed; nothing is downloaded or sent to the cloud). The page decides when the
/// user has finished (a short pause with no new words) and calls talkStop to get the final text.
/// Test hook: talkStart with "file" feeds a 48 kHz mono audio file through the exact same feed() path in
/// real time (then enough trailing silence for the current pause setting), instead of the microphone.

/// Append one JSON line to ~/Library/Logs/Switchboard-talk.log (Talk mode debug, Nov 23).
enum TalkLog {
    static let path = NSHomeDirectory() + "/Library/Logs/Switchboard-talk.log"
    private static let lock = NSLock()
    static func line(_ obj: [String: Any]) {
        lock.lock(); defer { lock.unlock() }
        var o = obj
        if o["ts"] == nil {
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            o["ts"] = f.string(from: Date())
        }
        let data = (try? JSONSerialization.data(withJSONObject: o, options: [])) ?? Data()
        let s = (String(data: data, encoding: .utf8) ?? "{}") + "\n"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(Data(s.utf8)); try? h.close() }
        else { try? s.write(toFile: path, atomically: true, encoding: .utf8) }
    }
}

final class Talk: @unchecked Sendable {
    static let shared = Talk()
    private let lock = NSLock()
    private var live: AnyObject?
    private var feeder: Task<Void, Never>?
    private var session = 0

    static func push(_ obj: [String: Any]) {
        let j = (try? JSONSerialization.data(withJSONObject: obj)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        DispatchQueue.main.async { MainActor.assumeIsolated { for p in Speech.shared.pages { p()?.evaluateJavaScript("window.__talk && window.__talk(\(j))", completionHandler: nil) } } }
    }
    static func wait<T>(_ f: @escaping @Sendable () async -> T) -> T {
        let sem = DispatchSemaphore(value: 0); var out: T?
        Task.detached { out = await f(); sem.signal() }
        sem.wait(); return out!
    }

    func start(file: String?, pause: Double? = nil) -> [String: Any] {
        guard #available(macOS 26.0, *), SpeechTranscriber.isAvailable else { return ["ok": false, "error": "Talk mode needs the on-device speech recognizer in macOS 26."] }
        _ = Self.wait { await self.stopNow() }   // never two listeners
        if file == nil {
            let st = AVCaptureDevice.authorizationStatus(for: .audio)
            if st == .denied || st == .restricted { return ["ok": false, "error": "Microphone access is off for Switchboard. Turn it on in System Settings > Privacy & Security > Microphone."] }
            if st == .notDetermined {
                let ok = Self.wait { await withCheckedContinuation { c in AVCaptureDevice.requestAccess(for: .audio) { c.resume(returning: $0) } } }
                if !ok { return ["ok": false, "error": "Microphone access was not allowed."] }
            }
        }
        let mine: Int = lock.withLock { session += 1; return session }
        return Self.wait { () -> [String: Any] in
            let lt = LiveTranscriber()
            // Nov 23: Switchboard's own silence timer (on the page) is the only end-of-turn signal.
            // Voice energy and new words reset that timer. Apple's isFinal / endpointing must not end the turn.
            let pauseSec = min(6.0, max(1.0, pause ?? 2.0))
            final class VoiceStamp: @unchecked Sendable { var t: TimeInterval = 0 }
            let voiceAt = VoiceStamp()
            lt.levelHook = { rms, secs in
                if rms > 0.01 {
                    let now = Date().timeIntervalSince1970
                    if now - voiceAt.t >= 0.15 {
                        voiceAt.t = now
                        Talk.push(["session": mine, "voiced": true, "rms": Double(rms)])
                    }
                }
            }
            do {
                try await lt.start(onText: { text in Talk.push(["session": mine, "text": text, "listening": true]) }, useMic: file == nil)
            } catch {
                SpeechInput.log("talk: start failed \(error)")
                TalkLog.line(["event": "start-failed", "session": mine, "error": "\(error)"])
                return ["ok": false, "error": "Listening didn't start (\(error.localizedDescription))."]
            }
            self.lock.withLock { self.live = lt }
            SpeechInput.log("talk: listening session \(mine) pause=\(pauseSec)" + (file != nil ? " (test file)" : ""))
            TalkLog.line(["event": "listen-start", "session": mine, "pauseSec": pauseSec, "source": file == nil ? "mic" : "file", "file": file ?? ""])
            if let f = file { self.lock.withLock { self.feeder = Task.detached { await Self.feedFile(lt, f, trailing: pauseSec + 1.5) } } }
            Talk.push(["session": mine, "text": "", "listening": true])
            return ["ok": true, "session": mine, "source": file == nil ? "mic" : "file", "pause": pauseSec]
        }
    }

    @available(macOS 26.0, *)
    static func feedFile(_ lt: LiveTranscriber, _ path: String, trailing: Double = 3.5) async {
        do {
            let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
            let f48 = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
            TalkLog.line(["event": "feed-file", "path": path, "seconds": Double(file.length) / file.processingFormat.sampleRate, "trailing": trailing])
            while file.framePosition < file.length, !Task.isCancelled {
                guard let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) else { break }
                try file.read(into: b, frameCount: 4096)
                if b.frameLength == 0 { break }
                lt.feed(Self.resample48(b, target: f48) ?? b)
                try await Task.sleep(nanoseconds: UInt64(Double(b.frameLength) / file.processingFormat.sampleRate * 1e9))
            }
            let quietFrames = Int(max(3.0, trailing) * 48000)
            var left = quietFrames
            while left > 0, !Task.isCancelled {
                let n = min(4096, left)
                guard let b = AVAudioPCMBuffer(pcmFormat: f48, frameCapacity: AVAudioFrameCount(n)) else { break }
                b.frameLength = AVAudioFrameCount(n); lt.feed(b)
                try await Task.sleep(nanoseconds: UInt64(Double(n) / 48000 * 1e9))
                left -= n
            }
        } catch { SpeechInput.log("talk: test file error \(error)"); TalkLog.line(["event": "feed-file-error", "path": path, "error": "\(error)"]) }
    }

    /// Convert a buffer to 48 kHz mono Float32 when the test file's format differs.
    static func resample48(_ buf: AVAudioPCMBuffer, target: AVAudioFormat) -> AVAudioPCMBuffer? {
        if buf.format == target { return buf }
        let ratio = target.sampleRate / buf.format.sampleRate
        let frames = AVAudioFrameCount(Double(buf.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: frames) else { return nil }
        guard let conv = AVAudioConverter(from: buf.format, to: target) else { return nil }
        var fed = false; var err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true; status.pointee = .haveData; return buf
        }
        return err == nil && out.frameLength > 0 ? out : nil
    }

    /// Stop listening and return the final words.
    func stop() -> [String: Any] { let t = Self.wait { await self.stopNow() }; return ["ok": true, "text": t] }
    private func stopNow() async -> String {
        let (l, f) = lock.withLock { () -> (AnyObject?, Task<Void, Never>?) in let r = (live, feeder); live = nil; feeder = nil; return r }
        f?.cancel()
        guard #available(macOS 26.0, *), let lt = l as? LiveTranscriber else { return "" }
        let t = await lt.stop()
        Talk.push(["text": t, "listening": false])
        return t
    }
}

/// Nov 13 / Nov 18: tiny voice-activity check for Talk mode. Voice = louder than 0.01 RMS (about -40 dB) for 0.15 s;
/// then `pause` seconds below 0.006 RMS = the person paused (default 2 s; Patient setting 3.5 s). Fires once per listening turn.
final class VAD: @unchecked Sendable {
    private let lock = NSLock(); private let pause: Double
    private var voiced = 0.0, quiet = 0.0, heard = false, fired = false
    init(pause: Double = 2.0) { self.pause = pause }
    func step(rms: Float, secs: Double) -> Bool {
        lock.withLock {
            if fired { return false }
            if rms > 0.01 { voiced += secs; quiet = 0; if voiced >= 0.15 { heard = true } }
            else if rms < 0.006 { quiet += secs }
            if heard && quiet >= pause { fired = true; return true }
            return false
        }
    }
    /// Selftest helper: 0.2 s of voice, then silence, report when it fires (seconds from the start).
    static func probe(pause: Double) -> [String: Any] {
        let v = VAD(pause: pause)
        var t = 0.0, firedAt: Double? = nil
        for _ in 0..<20 { t += 0.01; if v.step(rms: 0.02, secs: 0.01) { firedAt = t } }
        for _ in 0..<800 { t += 0.01; if v.step(rms: 0.001, secs: 0.01) { firedAt = t; break } }
        return ["ok": true, "pause": pause, "firedAt": firedAt as Any, "expected": 0.2 + pause]
    }
}


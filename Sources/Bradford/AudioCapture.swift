import AVFoundation
import CoreAudio

/// Converts mono audio at any rate to the 16 kHz the model expects.
final class Resampler {
    private let input: AVAudioFormat
    private let output = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    private let converter: AVAudioConverter

    init?(rate: Double) {
        guard let input = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let converter = AVAudioConverter(from: input, to: output) else { return nil }
        self.input = input
        self.converter = converter
    }

    func convert(_ samples: [Float]) -> [Float] {
        guard !samples.isEmpty,
              let source = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(samples.count)),
              let target = AVAudioPCMBuffer(pcmFormat: output,
                                            frameCapacity: AVAudioFrameCount(Double(samples.count) * 16_000 / input.sampleRate) + 64)
        else { return [] }
        source.frameLength = AVAudioFrameCount(samples.count)
        source.floatChannelData![0].update(from: samples, count: samples.count)
        var given = false
        var error: NSError?
        converter.convert(to: target, error: &error) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return source
        }
        return Array(UnsafeBufferPointer(start: target.floatChannelData![0], count: Int(target.frameLength)))
    }
}

struct CaptureError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class MicCapture {
    private var engine: AVAudioEngine?

    func start(_ deliver: @escaping ([Float]) -> Void) throws {
        stop()
        let engine = AVAudioEngine()
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, let resampler = Resampler(rate: format.sampleRate) else {
            throw CaptureError("No microphone is available.")
        }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            deliver(resampler.convert(Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))))
        }
        try engine.start()
        self.engine = engine
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}

/// Everything the Mac is playing, through a Core Audio process tap.
final class SystemAudioCapture {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "bradford.system-audio")

    func start(_ deliver: @escaping ([Float]) -> Void) throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tap), "create the audio tap")

        var format = AudioStreamBasicDescription()
        try read(tap, kAudioTapPropertyFormat, into: &format)
        var output = AudioObjectID(kAudioObjectUnknown)
        try read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultSystemOutputDevice, into: &output)
        var uid: Unmanaged<CFString>?
        try read(output, kAudioDevicePropertyDeviceUID, into: &uid)
        guard let outputUID = uid?.takeRetainedValue() as String?, let resampler = Resampler(rate: format.mSampleRate) else {
            stop()
            throw CaptureError("No audio output device was found.")
        }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Bradford system audio",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true,
                                               kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device), "create the capture device")

        let channels = max(1, Int(format.mChannelsPerFrame))
        let interleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            // The tap's stream comes after any inputs belonging to the output device.
            guard let last = buffers.last, let data = last.mData else { return }
            let values = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self),
                                             count: Int(last.mDataByteSize) / MemoryLayout<Float>.size)
            let stride = interleaved ? channels : 1
            var mono = [Float](repeating: 0, count: values.count / stride)
            for frame in mono.indices {
                for channel in 0..<stride { mono[frame] += values[frame * stride + channel] }
                mono[frame] /= Float(stride)
            }
            deliver(resampler.convert(mono))
        }, "read system audio")
        try check(AudioDeviceStart(device, proc), "start capturing")
    }

    func stop() {
        if let proc {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, into value: inout T) throws {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        try check(withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }, "read the audio settings")
    }

    private func check(_ status: OSStatus, _ action: String) throws {
        guard status != noErr else { return }
        stop()
        throw CaptureError("Could not \(action) (error \(status)).")
    }
}

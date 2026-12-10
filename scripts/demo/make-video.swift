// Makes the demo feed's video: feed-2.jpg (the huddle) with a ball rolling into the goal,
// three seconds of H.264 at 800x600, and its poster (the frame at the end).
// No ffmpeg needed: `swift scripts/demo/make-video.swift scripts/demo/assets`

import AVFoundation
import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "scripts/demo/assets")
let background = NSImage(contentsOf: dir.appendingPathComponent("feed-2.jpg"))!
let out = dir.appendingPathComponent("feed-video.mp4")
try? FileManager.default.removeItem(at: out)

let width = 800, height = 600, fps: Int32 = 24, frames = 72
let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 600_000],
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)

func draw(_ t: Double, into ctx: CGContext) {
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    ctx.draw(background.cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: rect)
    // From the bottom right of the 1200x900 picture into the goal, getting smaller
    let s = Double(width) / 1200
    let x = (1100 - 890 * t) * s, y = Double(height) - (800 - 380 * t) * s, r = (56 - 26 * t) * s
    ctx.setFillColor(.white)
    ctx.setStrokeColor(CGColor(red: 0.08, green: 0.12, blue: 0.25, alpha: 1))
    ctx.setLineWidth(5 * s)
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

for i in 0..<frames {
    while !input.isReadyForMoreMediaData { usleep(1000) }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer!), width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
    draw(min(1, Double(i) / Double(frames - 12)), into: ctx)
    CVPixelBufferUnlockBaseAddress(buffer!, [])
    adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()

// The poster: the last frame, as a JPEG
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
draw(1, into: NSGraphicsContext(bitmapImageRep: rep)!.cgContext)
try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82])!.write(to: dir.appendingPathComponent("feed-video-poster.jpg"))
print(writer.status == .completed ? "wrote \(out.lastPathComponent)" : "failed: \(writer.error!)")

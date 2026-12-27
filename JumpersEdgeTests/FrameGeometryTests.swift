//
//  FrameGeometryTests.swift
//  JumpersEdgeTests
//

import AVFoundation
import Testing
import Vision
@testable import JumpersEdge

struct FrameGeometryTests {

    /// One way the iPad can be held. Expected positions are written out by hand
    /// so they don't depend on the code under test.
    struct Turn: CustomTestStringConvertible, Sendable {
        let name: String
        let transform: CGAffineTransform
        let orientation: CGImagePropertyOrientation
        let uprightSize: CGSize
        /// Where a pixel of the 640x360 stored frame appears on the upright image.
        let upright: @Sendable (CGPoint) -> CGPoint
        var testDescription: String { name }
    }

    static let frame = CGSize(width: 640, height: 360)

    static let turns = [
        Turn(name: "landscape right",
             transform: .identity,
             orientation: .up, uprightSize: CGSize(width: 640, height: 360),
             upright: { $0 }),
        Turn(name: "landscape left",
             transform: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 640, ty: 360),
             orientation: .down, uprightSize: CGSize(width: 640, height: 360),
             upright: { CGPoint(x: 640 - $0.x, y: 360 - $0.y) }),
        Turn(name: "portrait",
             transform: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 360, ty: 0),
             orientation: .right, uprightSize: CGSize(width: 360, height: 640),
             upright: { CGPoint(x: 360 - $0.y, y: $0.x) }),
        Turn(name: "portrait upside down",
             transform: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 640),
             orientation: .left, uprightSize: CGSize(width: 360, height: 640),
             upright: { CGPoint(x: $0.y, y: 640 - $0.x) }),
    ]

    // MARK: - Pure functions

    @Test(arguments: turns)
    func transformGivesOrientationAndUprightSize(_ turn: Turn) {
        #expect(FrameGeometry.orientation(from: turn.transform) == turn.orientation)
        #expect(FrameGeometry.uprightSize(ofFrame: Self.frame, orientation: turn.orientation) == turn.uprightSize)
    }

    @Test(arguments: [
        CGAffineTransform(rotationAngle: .pi / 4),
        CGAffineTransform(scaleX: 2, y: 2),
        CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 640, ty: 0),     // mirrored
    ])
    func unknownTransformFallsBackToUp(_ transform: CGAffineTransform) {
        #expect(FrameGeometry.orientation(from: transform) == .up)
    }

    @Test(arguments: [
        // Vision's origin is the bottom left; pixels start at the top left.
        (CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 640)),
        (CGPoint(x: 1, y: 0), CGPoint(x: 360, y: 640)),
        (CGPoint(x: 0, y: 1), CGPoint(x: 0, y: 0)),
        (CGPoint(x: 1, y: 1), CGPoint(x: 360, y: 0)),
        (CGPoint(x: 0.25, y: 0.125), CGPoint(x: 90, y: 560)),
    ])
    func visionPointBecomesUprightPixel(_ vision: CGPoint, _ pixel: CGPoint) {
        #expect(FrameGeometry.pixelPoint(fromVision: vision, imageSize: CGSize(width: 360, height: 640)) == pixel)
    }

    // MARK: - Against the system frameworks

    /// The marks screen shows AVAssetImageGenerator's upright image, and body
    /// positions come from Vision reading the stored frames. The same object must
    /// land on the same pixel both ways. A white box stands in for the athlete.
    @Test(arguments: turns)
    func markAndVisionAgreeOnTheSameObject(_ turn: Turn) async throws {
        let box = CGRect(x: 60, y: 40, width: 160, height: 100)     // off center both ways
        let url = try await makeVideo(showing: box, transform: turn.transform)
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let expected = turn.upright(CGPoint(x: box.midX, y: box.midY))

        // Where the coach sees it, as in MarkRunwayViewController.
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let image = try await generator.image(at: .zero).image
        #expect(CGSize(width: image.width, height: image.height) == turn.uprightSize)
        let tapped = try #require(centerOfWhitePixels(in: image))
        #expect(distance(tapped, expected) < 2, "Image shows the box at \(tapped), expected \(expected)")

        // Where Vision finds it, as in VideoAnalyzer.
        let orientation = FrameGeometry.orientation(from: try await track.load(.preferredTransform))
        let buffer = try firstFrame(of: track, in: asset)
        let request = VNDetectRectanglesRequest()
        request.minimumSize = 0.1
        try VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation).perform([request])
        let found = try #require(request.results?.first, "Vision didn't find the box")
        let size = FrameGeometry.uprightSize(ofFrame: CGSize(width: CVPixelBufferGetWidth(buffer),
                                                             height: CVPixelBufferGetHeight(buffer)),
                                             orientation: orientation)
        let detected = FrameGeometry.pixelPoint(fromVision: CGPoint(x: found.boundingBox.midX,
                                                                   y: found.boundingBox.midY),
                                                imageSize: size)
        #expect(distance(detected, tapped) < 5, "Vision found the box at \(detected), the image shows it at \(tapped)")
    }

    /// A rotation built from an angle isn't exact in memory (cos 90° is about
    /// 6e-17), but the file format rounds it, so the exact comparison still works.
    @Test func rotationSavedFromAnAngleIsRecognized() async throws {
        let url = try await makeVideo(showing: .zero, transform: CGAffineTransform(rotationAngle: .pi / 2))
        defer { try? FileManager.default.removeItem(at: url) }
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        #expect(FrameGeometry.orientation(from: try await track.load(.preferredTransform)) == .right)
    }

    // MARK: - Helpers

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private func centerOfWhitePixels(in image: CGImage) -> CGPoint? {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                    bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        // Rows are stored top first.
        let white = pixels.indices.filter { pixels[$0] > 128 }
        guard !white.isEmpty else { return nil }
        let x = white.reduce(0) { $0 + $1 % width }
        let y = white.reduce(0) { $0 + $1 / width }
        return CGPoint(x: CGFloat(x) / CGFloat(white.count) + 0.5,
                       y: CGFloat(y) / CGFloat(white.count) + 0.5)
    }

    private func firstFrame(of track: AVAssetTrack, in asset: AVAsset) throws -> CVPixelBuffer {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        reader.add(output)
        #expect(reader.startReading())
        let sample = try #require(output.copyNextSampleBuffer())
        return try #require(CMSampleBufferGetImageBuffer(sample))
    }

    /// Writes a few frames of a white box on black, stored at 640x360.
    private func makeVideo(showing box: CGRect, transform: CGAffineTransform) async throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("box_\(UUID().uuidString).mov")
        let width = Int(Self.frame.width), height = Int(Self.frame.height)

        var created: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &created)
        let buffer = try #require(created)
        CVPixelBufferLockBaseAddress(buffer, [])
        let base = try #require(CVPixelBufferGetBaseAddress(buffer))
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        memset(base, 0, rowBytes * height)
        for row in Int(box.minY)..<Int(box.maxY) {
            memset(base + row * rowBytes + Int(box.minX) * 4, 255, Int(box.width) * 4)
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = false
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
                                                           sourcePixelBufferAttributes: nil)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<3 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            #expect(adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed, "Video writer failed: \(String(describing: writer.error))")
        return url
    }
}

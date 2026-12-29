import AVFoundation
import XCTest
@testable import Torgana

/// Обрезка видео в подаче: правила ручек и сам вырезанный файл.
final class VideoTrimTests: XCTestCase {
    func testEdgesKeepBetweenSecondAndMinute() {
        let r = VideoRange(from: 0, to: 60)
        XCTAssertEqual(r.moved(.from, to: 30, total: 90, longest: 60), VideoRange(from: 30, to: 60))
        XCTAssertEqual(r.moved(.to, to: 80, total: 90, longest: 60), VideoRange(from: 20, to: 80), "вышло больше минуты — начало идёт следом")
        XCTAssertEqual(VideoRange(from: 30, to: 90).moved(.from, to: 10, total: 90, longest: 60), VideoRange(from: 10, to: 70))
        XCTAssertEqual(r.moved(.from, to: 59.8, total: 90, longest: 60), VideoRange(from: 59.8, to: 60.8), "короче секунды не бывает")
        XCTAssertEqual(r.moved(.to, to: -5, total: 90, longest: 60), VideoRange(from: 0, to: 1))
        XCTAssertEqual(r.moved(.from, to: 200, total: 90, longest: 60), VideoRange(from: 89, to: 90))
    }

    func testWholePieceStaysInsideTheClip() {
        let r = VideoRange(from: 10, to: 40)
        XCTAssertEqual(r.shifted(to: 80, total: 90), VideoRange(from: 60, to: 90))
        XCTAssertEqual(r.shifted(to: -3, total: 90), VideoRange(from: 0, to: 30))
    }

    func testExportKeepsOnlyChosenPiece() async throws {
        let src = try await clip(seconds: 6)
        let out = try await VideoCut.export(src, VideoRange(from: 2, to: 5), total: 6)
        defer { for u in [src, out] { try? FileManager.default.removeItem(at: u) } }
        let seconds = try await AVURLAsset(url: out).load(.duration).seconds
        XCTAssertEqual(seconds, 3, accuracy: 0.3)
        let frames = await VideoCut.frames(src, total: 6, count: 3)
        XCTAssertEqual(frames.count, 3)
    }

    /// Ролик из одинаковых кадров, 10 в секунду.
    private func clip(seconds: Int) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 160, AVVideoHeightKey: 288])
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for i in 0..<(seconds * 10) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 160, 288, kCVPixelFormatType_32BGRA, nil, &buffer)
            XCTAssertTrue(frames.append(try XCTUnwrap(buffer), withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 10)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        await writer.finishWriting()
        return url
    }
}

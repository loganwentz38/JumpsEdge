//
//  FrameGeometry.swift
//  JumpersEdge
//

import CoreGraphics
import ImageIO

/// Converts between a video's stored frames, Vision's coordinates and pixels of
/// the upright image, which is the space the coach's runway marks use.
nonisolated enum FrameGeometry {

    /// Maps a video track's preferredTransform to the CGImagePropertyOrientation
    /// that Vision needs to correctly interpret the pixel data.
    static func orientation(from transform: CGAffineTransform) -> CGImagePropertyOrientation {
        if transform.a == 0 && transform.b == 1 && transform.c == -1 && transform.d == 0 {
            return .right           // portrait
        } else if transform.a == 0 && transform.b == -1 && transform.c == 1 && transform.d == 0 {
            return .left            // portrait upside down
        } else if transform.a == 1 && transform.b == 0 && transform.c == 0 && transform.d == 1 {
            return .up              // landscape right (natural sensor orientation)
        } else if transform.a == -1 && transform.b == 0 && transform.c == 0 && transform.d == -1 {
            return .down            // landscape left
        }
        return .up                  // fallback: natural sensor orientation
    }

    /// The size of the upright image, which is rotated a quarter turn from the
    /// stored frame in portrait.
    static func uprightSize(ofFrame size: CGSize, orientation: CGImagePropertyOrientation) -> CGSize {
        let isQuarterTurn = orientation == .left || orientation == .right
        return isQuarterTurn ? CGSize(width: size.height, height: size.width) : size
    }

    /// Converts a Vision point (0 to 1, bottom-left origin) to pixels of the
    /// upright image (top-left origin).
    static func pixelPoint(fromVision point: CGPoint, imageSize: CGSize) -> CGPoint {
        CGPoint(x: point.x * imageSize.width,
                y: (1 - point.y) * imageSize.height)
    }
}

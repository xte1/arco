import Foundation
import Vision
import CoreGraphics
import ARKit

final class HandGestureTracker: ObservableObject {
    @Published var cursorNormalizedPoint: CGPoint? = nil // (0...1, 0...1) in screen coordinates
    @Published var isPinching: Bool = false
    @Published var handDetected: Bool = false
    @Published var pinchStrength: CGFloat = 0.0
    
    private let handPoseRequest: VNDetectHumanHandPoseRequest = {
        let req = VNDetectHumanHandPoseRequest()
        req.maximumHandCount = 1
        return req
    }()
    
    private var lastProcessedTime: TimeInterval = 0
    private let processingInterval: TimeInterval = 0.04 // ~25 FPS for smooth, battery-safe tracking
    
    func processFrame(_ frame: ARFrame) {
        let currentTime = frame.timestamp
        guard currentTime - lastProcessedTime >= processingInterval else { return }
        lastProcessedTime = currentTime
        
        let pixelBuffer = frame.capturedImage
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        
        do {
            try handler.perform([handPoseRequest])
            guard let observation = handPoseRequest.results?.first else {
                DispatchQueue.main.async {
                    self.handDetected = false
                    self.cursorNormalizedPoint = nil
                    self.isPinching = false
                }
                return
            }
            
            // Extract Thumb Tip and Index Finger Tip
            let thumbTip = try observation.recognizedPoint(.thumbTip)
            let indexTip = try observation.recognizedPoint(.indexTip)
            
            guard thumbTip.confidence > 0.45 && indexTip.confidence > 0.45 else {
                DispatchQueue.main.async {
                    self.handDetected = false
                }
                return
            }
            
            // Vision coordinates have (0,0) at bottom-left; convert to SwiftUI top-left (0,0)
            let indexPoint = CGPoint(x: indexTip.location.x, y: 1.0 - indexTip.location.y)
            let thumbPoint = CGPoint(x: thumbTip.location.x, y: 1.0 - thumbTip.location.y)
            
            // Midpoint between thumb and index acts as the spatial pinch cursor
            let midPoint = CGPoint(
                x: (indexPoint.x + thumbPoint.x) / 2.0,
                y: (indexPoint.y + thumbPoint.y) / 2.0
            )
            
            // Euclidean distance between thumb and index tip
            let distance = hypot(indexPoint.x - thumbPoint.x, indexPoint.y - thumbPoint.y)
            let pinchThreshold: CGFloat = 0.055
            let currentlyPinching = distance < pinchThreshold
            let normalizedStrength = max(0, min(1, 1.0 - (distance / 0.15)))
            
            DispatchQueue.main.async {
                self.handDetected = true
                // Smooth cursor movement
                if let prev = self.cursorNormalizedPoint {
                    self.cursorNormalizedPoint = CGPoint(
                        x: prev.x * 0.65 + midPoint.x * 0.35,
                        y: prev.y * 0.65 + midPoint.y * 0.35
                    )
                } else {
                    self.cursorNormalizedPoint = midPoint
                }
                self.pinchStrength = normalizedStrength
                self.isPinching = currentlyPinching
            }
        } catch {
            // Ignore frame drop errors
        }
    }
}

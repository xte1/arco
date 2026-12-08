import SwiftUI
import ARKit
import RealityKit
import simd

struct ProjectedAnchorScreenState: Equatable {
    var screenPoint: CGPoint
    var isVisible: Bool
    var distanceMeters: Float
    var dynamicScale: CGFloat
}

final class SpatialWorldController: NSObject, ObservableObject, ARSessionDelegate {
    @Published var projectedStates: [UUID: ProjectedAnchorScreenState] = [:]
    @Published var cameraWorldTransform: simd_float4x4 = matrix_identity_float4x4
    @Published var trackingQualityText: String = "جارٍ مسح الغرفة..."
    @Published var detectedPlanesCount: Int = 0
    
    weak var arView: ARView?
    var windows: [SpatialWindowAnchor] = []
    let handTracker = HandGestureTracker()
    
    // 3D RealityKit entities anchored in the physical room
    private var anchorEntities: [UUID: AnchorEntity] = [:]
    
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // 1. Run Vision Hand Pose tracking on live camera feed
        handTracker.processFrame(frame)
        
        // 2. Update camera transform
        cameraWorldTransform = frame.camera.transform
        
        // 3. Project every 3D world anchor onto current 2D viewport coordinates
        // So when you move or rotate the iPhone, the windows STAY LOCKED in their physical 3D spot!
        guard let arView = arView else { return }
        let viewportSize = arView.bounds.size
        guard viewportSize.width > 0 && viewportSize.height > 0 else { return }
        
        var updatedStates: [UUID: ProjectedAnchorScreenState] = [:]
        let camPos = SIMD3<Float>(
            frame.camera.transform.columns.3.x,
            frame.camera.transform.columns.3.y,
            frame.camera.transform.columns.3.z
        )
        let camForward = -SIMD3<Float>(
            frame.camera.transform.columns.2.x,
            frame.camera.transform.columns.2.y,
            frame.camera.transform.columns.2.z
        )
        
        for window in windows {
            let toAnchor = window.worldPosition - camPos
            let distance = simd_length(toAnchor)
            let dotProduct = simd_dot(simd_normalize(toAnchor), simd_normalize(camForward))
            
            // Only visible if in front of the camera (dot > 0.15)
            if dotProduct > 0.15, let projected = arView.project(window.worldPosition) {
                // Perspective scale: closer = larger, farther = smaller (base reference = 1.2m)
                let perspectiveFactor = max(0.45, min(1.85, 1.2 / max(0.35, distance)))
                updatedStates[window.id] = ProjectedAnchorScreenState(
                    screenPoint: projected,
                    isVisible: true,
                    distanceMeters: distance,
                    dynamicScale: CGFloat(perspectiveFactor * window.scale)
                )
            } else {
                updatedStates[window.id] = ProjectedAnchorScreenState(
                    screenPoint: CGPoint(x: -1000, y: -1000),
                    isVisible: false,
                    distanceMeters: distance,
                    dynamicScale: 1.0
                )
            }
        }
        
        DispatchQueue.main.async {
            self.projectedStates = updatedStates
        }
    }
    
    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        DispatchQueue.main.async {
            switch camera.trackingState {
            case .normal:
                self.trackingQualityText = "التتبع المكاني نشط (3D)"
            case .notAvailable:
                self.trackingQualityText = "التتبع غير متاح"
            case .limited(let reason):
                switch reason {
                case .initializing: self.trackingQualityText = "تهيئة المستشعرات..."
                case .excessiveMotion: self.trackingQualityText = "حرّك الهاتف ببطء..."
                case .insufficientFeatures: self.trackingQualityText = "وجّه الكاميرا نحو مساحة مضاءة"
                case .relocalizing: self.trackingQualityText = "إعادة تحديد الموقع..."
                @unknown default: self.trackingQualityText = "تتبع محدود"
                }
            }
        }
    }
    
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        let planeCount = anchors.compactMap { $0 as? ARPlaneAnchor }.count
        if planeCount > 0 {
            DispatchQueue.main.async {
                self.detectedPlanesCount += planeCount
            }
        }
    }
    
    // Computes a 3D world position 1.1 meters directly in front of where the user is currently looking
    func spawnPositionInFrontOfCamera(distance: Float = 1.15) -> SIMD3<Float> {
        let camTransform = cameraWorldTransform
        let camPos = SIMD3<Float>(camTransform.columns.3.x, camTransform.columns.3.y, camTransform.columns.3.z)
        let forward = -SIMD3<Float>(camTransform.columns.2.x, camTransform.columns.2.y, camTransform.columns.2.z)
        return camPos + simd_normalize(forward) * distance
    }
    
    // Converts a 2D screen drag point into a 3D world position at the same depth
    func worldPositionFromScreenPoint(_ point: CGPoint, depth: Float) -> SIMD3<Float>? {
        guard let arView = arView, let ray = arView.ray(through: point) else { return nil }
        return ray.origin + simd_normalize(ray.direction) * depth
    }
    
    // Raycasts onto real physical walls/tables detected by ARKit
    func raycastOntoPhysicalSurface(from screenPoint: CGPoint) -> SIMD3<Float>? {
        guard let arView = arView else { return nil }
        let results = arView.raycast(from: screenPoint, allowing: .estimatedPlane, alignment: .any)
        if let first = results.first {
            let col = first.worldTransform.columns.3
            return SIMD3<Float>(col.x, col.y, col.z)
        }
        return nil
    }
    
    func sync3DEntities(for windows: [SpatialWindowAnchor]) {
        self.windows = windows
        guard let arView = arView else { return }
        
        let currentIDs = Set(windows.map { $0.id })
        for (id, entity) in anchorEntities where !currentIDs.contains(id) {
            entity.removeFromParent()
            anchorEntities.removeValue(forKey: id)
        }
        
        for window in windows {
            if let existing = anchorEntities[window.id] {
                existing.position = window.worldPosition
            } else {
                // Place a subtle 3D spatial anchor marker in RealityKit world space
                let anchor = AnchorEntity(world: window.worldPosition)
                if window.type == .model3D {
                    let mesh = MeshResource.generateBox(size: 0.18, cornerRadius: 0.03)
                    var material = SimpleMaterial()
                    material.color = .init(tint: .cyan.withAlphaComponent(0.85))
                    material.metallic = 0.8
                    material.roughness = 0.2
                    let modelEntity = ModelEntity(mesh: mesh, materials: [material])
                    modelEntity.position = [0, 0.22, 0]
                    anchor.addChild(modelEntity)
                }
                arView.scene.addAnchor(anchor)
                anchorEntities[window.id] = anchor
            }
        }
    }
    
    func resetTracking() {
        guard let arView = arView else { return }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        detectedPlanesCount = 0
    }
}

struct SpatialARViewContainer: UIViewRepresentable {
    @ObservedObject var controller: SpatialWorldController
    
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.automaticallyConfigureSession = false
        arView.session.delegate = controller
        controller.arView = arView
        
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {}
}

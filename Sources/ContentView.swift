import SwiftUI
import simd

struct ContentView: View {
    @StateObject private var worldController = SpatialWorldController()
    @State private var windows: [SpatialWindowAnchor] = []
    @State private var showAppGrid: Bool = true
    @State private var showEnvironmentSheet: Bool = false
    
    // Environment Isolation Controls
    @State private var environmentMode: EnvironmentMode = .passthrough
    @State private var immersionLevel: Double = 0.0 // 0.0 = AR Camera, 1.0 = Full Isolation
    
    // Hand Pinch Grabbing State
    @State private var grabbedWindowID: UUID? = nil
    
    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 1. Live ARKit 6DoF World Tracking Camera
                SpatialARViewContainer(controller: worldController)
                    .ignoresSafeArea()
                
                // 2. Environment Isolation Layer (Crown Dial Equivalent)
                EnvironmentIsolationView(mode: environmentMode, immersionLevel: immersionLevel)
                
                // 3. World-Locked 3D Spatial Windows Layer
                ZStack {
                    ForEach($windows) { $window in
                        let state = worldController.projectedStates[window.id] ?? ProjectedAnchorScreenState(
                            screenPoint: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2),
                            isVisible: true,
                            distanceMeters: 1.15,
                            dynamicScale: 1.0
                        )
                        
                        SpatialFloatingWindow(
                            window: $window,
                            projectedState: state,
                            isHandGrabbed: grabbedWindowID == window.id,
                            onDragIn3DSpace: { newScreenPoint in
                                if let newWorldPos = worldController.worldPositionFromScreenPoint(
                                    newScreenPoint,
                                    depth: state.distanceMeters
                                ) {
                                    window.worldPosition = newWorldPos
                                    window.isPinnedToWall = false
                                    worldController.sync3DEntities(for: windows)
                                }
                            },
                            onSnapToPhysicalWall: { screenPoint in
                                if let wallPos = worldController.raycastOntoPhysicalSurface(from: screenPoint) {
                                    window.worldPosition = wallPos
                                    window.isPinnedToWall = true
                                    worldController.sync3DEntities(for: windows)
                                }
                            },
                            onClose: {
                                withAnimation(.spring()) {
                                    windows.removeAll { $0.id == window.id }
                                    worldController.sync3DEntities(for: windows)
                                }
                            }
                        )
                    }
                }
                
                // 4. Hand Gesture Spatial Cursor (Vision Hand Pose Pinch Pointer)
                if let normPoint = worldController.handTracker.cursorNormalizedPoint {
                    let screenCursor = CGPoint(
                        x: normPoint.x * geo.size.width,
                        y: normPoint.y * geo.size.height
                    )
                    
                    ZStack {
                        Circle()
                            .stroke(worldController.handTracker.isPinching ? Color.green : Color.cyan, lineWidth: 3)
                            .frame(
                                width: worldController.handTracker.isPinching ? 24 : 42,
                                height: worldController.handTracker.isPinching ? 24 : 42
                            )
                        Circle()
                            .fill(worldController.handTracker.isPinching ? Color.green : Color.white.opacity(0.8))
                            .frame(width: 10, height: 10)
                    }
                    .position(screenCursor)
                    .animation(.interactiveSpring(response: 0.15), value: screenCursor)
                    .onChange(of: screenCursor) { _, newCursor in
                        handleHandPinchInteraction(cursor: newCursor, screenSize: geo.size)
                    }
                    .onChange(of: worldController.handTracker.isPinching) { _, pinching in
                        if !pinching {
                            grabbedWindowID = nil
                        } else {
                            handleHandPinchInteraction(cursor: screenCursor, screenSize: geo.size)
                        }
                    }
                }
                
                // 5. Top Status HUD (Tracking + Hand Detection)
                VStack {
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 8, height: 8)
                            Text(worldController.trackingQualityText)
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        
                        Spacer()
                        
                        HStack(spacing: 6) {
                            Image(systemName: worldController.handTracker.handDetected ? "hand.pinch.fill" : "hand.raised.slash")
                                .foregroundStyle(worldController.handTracker.isPinching ? .green : .cyan)
                            Text(worldController.handTracker.handDetected ? (worldController.handTracker.isPinching ? "ضم الأصابع نشط" : "اليد مرصودة") : "ارفع يدك للإيماءات")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    
                    Spacer()
                }
                
                // 6. VisionOS Home Launcher Grid
                if showAppGrid {
                    VStack(spacing: 18) {
                        Text("التطبيقات المكانية")
                            .font(.headline)
                            .foregroundStyle(.white)
                        
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 18)], spacing: 18) {
                            ForEach(SpatialAppType.allCases) { app in
                                Button {
                                    spawnSpatialWindow(type: app)
                                } label: {
                                    VStack(spacing: 8) {
                                        ZStack {
                                            Circle()
                                                .fill(.ultraThinMaterial)
                                                .frame(width: 64, height: 64)
                                                .overlay(Circle().stroke(Color.white.opacity(0.45), lineWidth: 1))
                                            Image(systemName: app.icon)
                                                .font(.system(size: 26))
                                                .foregroundStyle(app.color)
                                        }
                                        Text(app.rawValue)
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.vertical, 24)
                    .background(.ultraThinMaterial.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 30).stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .padding(.horizontal, 22)
                    .transition(.scale.combined(with: .opacity))
                }
                
                // 7. Environment Isolation Panel (Digital Crown Simulator)
                if showEnvironmentSheet {
                    VStack(spacing: 14) {
                        HStack {
                            Image(systemName: "mountain.2.fill")
                                .foregroundStyle(.cyan)
                            Text("عزل المكان والبيئة المحيطة")
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(immersionLevel * 100))%")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(.cyan)
                        }
                        
                        Slider(value: $immersionLevel, in: 0...1)
                            .tint(.cyan)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(EnvironmentMode.allCases) { mode in
                                    Button {
                                        environmentMode = mode
                                        if mode != .passthrough && immersionLevel < 0.85 {
                                            immersionLevel = 1.0
                                        } else if mode == .passthrough {
                                            immersionLevel = 0.0
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: mode.icon)
                                            Text(mode.rawValue)
                                                .font(.caption2.bold())
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(environmentMode == mode ? Color.cyan.opacity(0.35) : Color.white.opacity(0.12))
                                        .foregroundStyle(.white)
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(environmentMode == mode ? Color.cyan : Color.clear, lineWidth: 1))
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.3), lineWidth: 1))
                    .padding(.horizontal, 18)
                    .padding(.bottom, 86)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                
                // 8. Bottom VisionOS Control Dock
                VStack {
                    Spacer()
                    HStack(spacing: 16) {
                        Button {
                            withAnimation(.spring()) {
                                showAppGrid.toggle()
                                showEnvironmentSheet = false
                            }
                        } label: {
                            Image(systemName: showAppGrid ? "square.grid.2x2.fill" : "square.grid.2x2")
                                .font(.title3)
                                .foregroundStyle(.white)
                                .padding(12)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                        }
                        
                        // Environment Isolation Toggle Button
                        Button {
                            withAnimation(.spring()) {
                                showEnvironmentSheet.toggle()
                                showAppGrid = false
                            }
                        } label: {
                            Image(systemName: immersionLevel > 0.5 ? "eye.slash.fill" : "mountain.2.fill")
                                .font(.title3)
                                .foregroundStyle(immersionLevel > 0.5 ? .cyan : .white)
                                .padding(12)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                        }
                        
                        // Recenter All Windows in Front of User
                        Button {
                            recenterAllWindowsInFrontOfUser()
                        } label: {
                            Image(systemName: "scope")
                                .font(.title3)
                                .foregroundStyle(.white)
                                .padding(12)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                        }
                        
                        if !windows.isEmpty {
                            Button {
                                withAnimation {
                                    windows.removeAll()
                                    worldController.sync3DEntities(for: windows)
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.title3)
                                    .foregroundStyle(.red)
                                    .padding(12)
                                    .background(.ultraThinMaterial)
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial.opacity(0.85))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .padding(.bottom, 14)
                }
            }
        }
    }
    
    // Spawns a window anchored in 3D space right where the user is looking
    private func spawnSpatialWindow(type: SpatialAppType) {
        let spawnPos = worldController.spawnPositionInFrontOfCamera(distance: 1.15)
        let offsetShift = Float(windows.count) * 0.08
        let finalPos = spawnPos + SIMD3<Float>(offsetShift, -offsetShift * 0.5, 0)
        
        let newWindow = SpatialWindowAnchor(type: type, worldPosition: finalPos)
        withAnimation(.spring()) {
            windows.append(newWindow)
            worldController.sync3DEntities(for: windows)
            showAppGrid = false
        }
    }
    
    // Moves all open windows to current gaze direction (like holding Digital Crown in Vision Pro)
    private func recenterAllWindowsInFrontOfUser() {
        let basePos = worldController.spawnPositionInFrontOfCamera(distance: 1.15)
        for index in windows.indices {
            let spread = Float(index - windows.count / 2) * 0.32
            windows[index].worldPosition = basePos + SIMD3<Float>(spread, 0, 0)
            windows[index].isPinnedToWall = false
        }
        worldController.sync3DEntities(for: windows)
    }
    
    // Handles Pinch-and-Drag via live Vision Hand Pose detection
    private func handleHandPinchInteraction(cursor: CGPoint, screenSize: CGSize) {
        guard worldController.handTracker.isPinching else {
            grabbedWindowID = nil
            return
        }
        
        // 1. If pinching over an app icon while launcher is open, launch it!
        if showAppGrid {
            let center = CGPoint(x: screenSize.width / 2, y: screenSize.height / 2)
            if hypot(cursor.x - center.x, cursor.y - center.y) < 110 {
                if let firstApp = SpatialAppType.allCases.first {
                    spawnSpatialWindow(type: firstApp)
                    grabbedWindowID = nil
                    return
                }
            }
        }
        
        // 2. If already grabbing a window, move it in 3D world space following the hand pinch!
        if let activeID = grabbedWindowID, let idx = windows.firstIndex(where: { $0.id == activeID }) {
            let depth = worldController.projectedStates[activeID]?.distanceMeters ?? 1.15
            if let newWorldPos = worldController.worldPositionFromScreenPoint(cursor, depth: depth) {
                windows[idx].worldPosition = newWorldPos
                worldController.sync3DEntities(for: windows)
            }
            return
        }
        
        // 3. Otherwise, find the closest window under the hand cursor to grab it
        for window in windows {
            if let state = worldController.projectedStates[window.id], state.isVisible {
                let dist = hypot(cursor.x - state.screenPoint.x, cursor.y - state.screenPoint.y)
                if dist < 130 {
                    grabbedWindowID = window.id
                    break
                }
            }
        }
    }
}

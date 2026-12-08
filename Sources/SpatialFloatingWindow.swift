import SwiftUI

struct SpatialFloatingWindow: View {
    @Binding var window: SpatialWindowAnchor
    let projectedState: ProjectedAnchorScreenState
    let isHandGrabbed: Bool
    var onDragIn3DSpace: (CGPoint) -> Void
    var onSnapToPhysicalWall: (CGPoint) -> Void
    var onClose: () -> Void
    
    @State private var noteText: String = "ملاحظة مثبتة في الفضاء الثلاثي الأبعاد..."
    @State private var urlInput: String = ""
    @State private var rotationAngle: Double = 0
    
    var body: some View {
        if projectedState.isVisible {
            VStack(spacing: 0) {
                // VisionOS Glass Title Bar
                HStack(spacing: 8) {
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    
                    Image(systemName: window.type.icon)
                        .foregroundStyle(window.type.color)
                    
                    Text(window.type.rawValue)
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                    
                    Spacer()
                    
                    // Distance badge in meters
                    Text(String(format: "%.1fm", projectedState.distanceMeters))
                        .font(.caption2.monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                    
                    // Snap onto real physical wall/surface button
                    Button {
                        onSnapToPhysicalWall(projectedState.screenPoint)
                    } label: {
                        Image(systemName: window.isPinnedToWall ? "pin.fill" : "pin")
                            .font(.caption)
                            .foregroundStyle(window.isPinnedToWall ? .green : .white)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial)
                
                Divider().background(Color.white.opacity(0.25))
                
                // App Content
                Group {
                    switch window.type {
                    case .browser, .youtube, .cinema:
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                TextField("أدخل الرابط...", text: $urlInput)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.caption2)
                                    .autocapitalization(.none)
                                Button("فتح") {
                                    if !urlInput.isEmpty {
                                        window.urlString = urlInput.hasPrefix("http") ? urlInput : "https://\(urlInput)"
                                    }
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(6)
                            }
                            .padding(.horizontal, 8)
                            .padding(.top, 6)
                            
                            WebViewWrapper(urlString: window.urlString)
                        }
                        
                    case .notes:
                        TextEditor(text: $noteText)
                            .scrollContentBackground(.hidden)
                            .padding(10)
                            .foregroundColor(.white)
                            .font(.subheadline)
                        
                    case .calculator:
                        MiniCalculatorView()
                        
                    case .model3D:
                        VStack(spacing: 12) {
                            Image(systemName: "cube.transparent.fill")
                                .font(.system(size: 64))
                                .foregroundStyle(.cyan)
                                .rotationEffect(.degrees(rotationAngle))
                                .onAppear {
                                    withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) {
                                        rotationAngle = 360
                                    }
                                }
                            Text("مجسم ثلاثي الأبعاد مثبت في الغرفة")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                            Text("تحرك بالكاميرا حوله لرؤيته من مكانك")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
                .frame(width: 280, height: 310)
                .background(.ultraThinMaterial.opacity(0.88))
                
                // VisionOS Bottom Grabber Bar
                Capsule()
                    .fill(isHandGrabbed ? Color.green : Color.white.opacity(0.65))
                    .frame(width: 75, height: 5)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        isHandGrabbed ? Color.green : Color.white.opacity(0.5),
                        lineWidth: isHandGrabbed ? 2.5 : 1.2
                    )
            )
            .shadow(color: isHandGrabbed ? .green.opacity(0.4) : .black.opacity(0.5), radius: 18, y: 10)
            .scaleEffect(projectedState.dynamicScale)
            .position(projectedState.screenPoint)
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { value in
                        onDragIn3DSpace(value.location)
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { value in
                        window.scale = max(0.5, min(2.0, Float(value)))
                    }
            )
            .onAppear {
                urlInput = window.urlString
            }
        }
    }
}

struct MiniCalculatorView: View {
    @State private var display = "0"
    let buttons = [
        ["7", "8", "9", "÷"],
        ["4", "5", "6", "×"],
        ["1", "2", "3", "-"],
        ["C", "0", "=", "+"]
    ]
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                Text(display)
                    .font(.system(size: 28, weight: .light, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            
            ForEach(buttons, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { btn in
                        Button(action: { handleTap(btn) }) {
                            Text(btn)
                                .font(.headline)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color.white.opacity(0.18))
                                .foregroundColor(.white)
                                .clipShape(Circle())
                        }
                    }
                }
            }
        }
        .padding(10)
    }
    
    private func handleTap(_ btn: String) {
        if btn == "C" {
            display = "0"
        } else if btn == "=" {
            let exprString = display
                .replacingOccurrences(of: "×", with: "*")
                .replacingOccurrences(of: "÷", with: "/")
            let expr = NSExpression(format: exprString)
            if let result = expr.expressionValue(with: nil, context: nil) as? NSNumber {
                display = "\(result)"
            }
        } else {
            display = (display == "0") ? btn : display + btn
        }
    }
}

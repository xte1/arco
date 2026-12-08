import SwiftUI

struct EnvironmentIsolationView: View {
    let mode: EnvironmentMode
    let immersionLevel: Double // 0.0 (transparent camera) -> 1.0 (100% isolated virtual world)
    
    var body: some View {
        ZStack {
            switch mode {
            case .passthrough:
                Color.black.opacity(immersionLevel * 0.75)
                
            case .spaceDark:
                ZStack {
                    RadialGradient(
                        colors: [Color(red: 0.05, green: 0.07, blue: 0.16), Color.black],
                        center: .center,
                        startRadius: 40,
                        endRadius: 500
                    )
                    StarfieldOverlay()
                }
                .opacity(max(0.15, immersionLevel))
                
            case .aurora:
                LinearGradient(
                    colors: [
                        Color(red: 0.02, green: 0.18, blue: 0.22),
                        Color(red: 0.08, green: 0.04, blue: 0.24),
                        Color.black
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(max(0.2, immersionLevel))
                
            case .cyberGrid:
                ZStack {
                    Color(red: 0.03, green: 0.04, blue: 0.08)
                    SpatialGridPattern()
                }
                .opacity(max(0.2, immersionLevel))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct StarfieldOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                for i in 0..<70 {
                    let x = CGFloat((i * 73) % Int(max(1, size.width)))
                    let y = CGFloat((i * 137) % Int(max(1, size.height)))
                    let radius = CGFloat((i % 3) + 1)
                    let rect = CGRect(x: x, y: y, width: radius, height: radius)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.65)))
                }
            }
        }
    }
}

struct SpatialGridPattern: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 44
            var path = Path()
            for x in stride(from: 0, through: size.width, by: step) {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 0, through: size.height, by: step) {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(.cyan.opacity(0.22)), lineWidth: 0.8)
        }
    }
}

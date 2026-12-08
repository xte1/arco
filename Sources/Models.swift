import Foundation
import SwiftUI
import simd

enum EnvironmentMode: String, CaseIterable, Identifiable {
    case passthrough = "الواقع الحقيقي (Passthrough)"
    case spaceDark = "عزل الفضاء الداكن (Immersive)"
    case aurora = "بيئة الشفق (Aurora Space)"
    case cyberGrid = "شبكة مكانية (Spatial Grid)"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .passthrough: return "camera.viewfinder"
        case .spaceDark: return "moon.stars.fill"
        case .aurora: return "sparkles"
        case .cyberGrid: return "cube.transparent.fill"
        }
    }
}

enum SpatialAppType: String, CaseIterable, Identifiable {
    case browser = "المتصفح"
    case youtube = "يوتيوب"
    case cinema = "مشغل سينما"
    case notes = "الملاحظات"
    case calculator = "الحاسبة"
    case model3D = "مجسم 3D"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .browser: return "safari.fill"
        case .youtube: return "play.rectangle.fill"
        case .cinema: return "film.fill"
        case .notes: return "note.text"
        case .calculator: return "plus.forwardslash.minus"
        case .model3D: return "cube.fill"
        }
    }
    
    var color: Color {
        switch self {
        case .browser: return .blue
        case .youtube: return .red
        case .cinema: return .purple
        case .notes: return .yellow
        case .calculator: return .orange
        case .model3D: return .cyan
        }
    }
    
    var defaultURL: String {
        switch self {
        case .browser: return "https://www.google.com"
        case .youtube: return "https://m.youtube.com"
        case .cinema: return "https://m.youtube.com/results?search_query=4k+hdr+nature"
        default: return ""
        }
    }
}

struct SpatialWindowAnchor: Identifiable, Equatable {
    let id = UUID()
    let type: SpatialAppType
    var worldPosition: SIMD3<Float>
    var scale: Float = 1.0
    var urlString: String
    var isPinnedToWall: Bool = false
    
    init(type: SpatialAppType, worldPosition: SIMD3<Float>) {
        self.type = type
        self.worldPosition = worldPosition
        self.urlString = type.defaultURL
    }
}

#if DEBUG
import SwiftUI
import HaruCore

/// `-iconArt water|moon|heart` (DEBUG): one hero alone on a square stage, for drawing the app icon from
/// the app's own shaders. Screenshot it and crop the centered square. `-iconBG dark` draws the hero
/// on plain black with no bloom, for the dark and tinted home screen icons.
struct IconStage: View {
    let art: String
    private let plain = UserDefaults.standard.string(forKey: "iconBG") == "dark"

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                if plain {
                    Color.black
                } else {
                    Theme.bg
                    RadialGradient(colors: [bloom.opacity(0.9), bloom.opacity(0.25), .clear], center: .center,
                                   startRadius: 0, endRadius: w * 0.55)
                }
                hero
                    .frame(width: w * size, height: w * size)
                    .environment(\.pageActive, true)
            }
            .frame(width: w, height: w)
            .position(x: w / 2, y: geo.size.height / 2)
        }
        .background(plain ? Color.black : Theme.bg)
        .ignoresSafeArea()
        .statusBarHidden()
    }

    private var size: CGFloat { art == "moon" ? 0.66 : 0.8 }

    private var bloom: Color {
        switch art {
        case "moon": RoutineID.sleep.bloom
        case "heart": RoutineID.workout.bloom
        default: Theme.waterBloom
        }
    }

    @ViewBuilder private var hero: some View {
        switch art {
        case "moon": MoonView(phase: 1)
        case "heart": HeartView(fill: 0.62, pulse: 0)
        default: WaterGlass(fill: 0.62)
        }
    }
}
#endif

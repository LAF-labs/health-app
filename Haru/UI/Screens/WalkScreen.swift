import SwiftUI
import HaruCore

struct WalkScreen: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let steps = store.steps(store.today), goal = Double(store.settings.goals.steps)
        PageLayout(
            bloom: RoutineID.walk.bloom,
            statLeft: steps >= goal ? L("Goal reached") : L("\(Format.int(goal - steps)) to go"),
            // Steps only come from Apple Health: say so when it is switched off rather than show a silent 0.
            statRight: !store.settings.healthOn(.walk) ? StatTrailing.health(L("Apple Health off"))
                : store.healthSilent(.walk) ? StatTrailing.healthLink : StatTrailing.health(),
            hero: { Footprints(lit: steps / max(1, goal) * 8) },
            number: { HeroNumber(parts: [(Format.int(steps), false)]) },
            sub: { subLine(L("of "), L("\(Format.int(goal)) steps"), "") },
            action: { Color.clear })
    }
}

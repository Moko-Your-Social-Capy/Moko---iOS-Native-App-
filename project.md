# Moko — iOS Native App — Project Context

**Platform:** iOS 17+, SwiftUI (Swift 6)  
**Backend:** Supabase (Auth, Edge Functions, Realtime)  
**Dependencies:** Lottie, RiveRuntime, GoogleSignIn, AppAuth  
**Build:** Xcode project (`Moko.xcodeproj`), SwiftPM for package dependencies  
**Pattern:** `@Observable` classes, `NavigationStack`, `Tab` inside `TabView`, `.task` for async work

---

## Current file map (after the 2026-12 consolidation)

The app is now **22 Swift files**. Duplicated per-type files were merged by feature;
old folders are gone.

```
Moko/Moko/
  App/
    AppState.swift          AppRootView: splash → intro → auth → onboarding → home flow,
                            session end, widget deep links, onboarding saving.
  Design/
    Theme.swift             All colours, palette, typography, spacing, motion, haptics,
                            button CTA style, theme manager, water-flow backdrop.
    Components.swift        Reusable UI: cards, backdrop, charts, profile blocks, skeleton,
                            auth field, loaders, Lottie, completion/celebration effects.
    Mascot.swift            MokoMood + one MokoMascot(mood:size:) body view, blinking auth head.
  Models/
    Models.swift            Every SwiftData and value model in one file.
  Screens/
    Start.swift             Splash, intro, auth, auth backdrop.
    Onboarding.swift        Welcome, familiar, name, questions, reflection, done.
    Home.swift              Tab root (Overview/Quests/Relax/Library), 3 Overview states,
                            insights, summaries, radar.
    Quests.swift            Quest list/detail/new, navigation, debrief.
    Relax.swift             Box breathing, breathing, grounding, imagery, mirror, completions.
    Library.swift           Quest library list/filters/cards and the guided simulation.
    Profile.swift           Profile, streak, achievements, wardrobe, settings, account flows.
  Services/
    Auth.swift              Supabase client, email + Google auth, account deletion.
    Coach.swift             Apple Foundation Models coach, scoring, calibration, missions,
                            debrief audio (transcriber + sound player).
    Store.swift             Settings, streak, quest library service, widget snapshot.
  Core/
    LiveActivity/           LiveActivityController + MokoActivityAttributes (app target).
  Features/
    Animation/              Bundled animation assets (Lottie JSON, SVG, HTML).
    Logging/MokoLog.swift   `Logger` categories + `ModelContext.saveOrLog`.
    DesignSystem/           Water-flow Metal shader.
  Tests/                    In-app regression suites (not run on launch).
  MokoApp.swift             @main entry; sets `AppRootView` and the SwiftData container.

MokoLiveActivity/
  MokoWidgets.swift         Widget bundle, streak widget, live activity widget, attributes.
```

---

## Screens and routes

| Area | File | Notes |
|------|------|-------|
| App root | `App/AppState.swift` | `AppRootView`, `AppScreen` state machine. |
| Splash / Intro / Auth | `Screens/Start.swift` | `SplashScreenView`, `OnboardingIntroView`, `OnboardingAuthView`. |
| Onboarding | `Screens/Onboarding.swift` | Carousel → name → age → welcome → swipe questions → done → reflection. |
| Home | `Screens/Home.swift` | `MokoRootView` tabs; `OverviewMode` (`.todo`, `.resume`, `.debriefDone`). |
| Quests | `Screens/Quests.swift` | List, detail, new quest, debrief conversation. |
| Relax | `Screens/Relax.swift` | Breathing, grounding, imagery, mirror reflection. |
| Library | `Screens/Library.swift` | Quest library + simulation. |
| Profile | `Screens/Profile.swift` | Settings, streak, achievements, wardrobe, account. |
| Widgets | `MokoLiveActivity/MokoWidgets.swift` | Streak widget + live activity. |

---

## Design system rules

- **One theme file:** `Design/Theme.swift`. Screens read named tokens; no raw hex in screens.
- **One component file:** `Design/Components.swift`.
- **One mascot:** `MokoMascot(mood:)` with `.idle`, `.waving`, `.celebrate`, `.sleeping`.
- **No WebKit animation views:** completion uses the `success_check` Lottie; loading uses the
  native `MokoLoadingView`.

---

## Architecture rules (from AGENTS.md)

1. **Language:** Swift 6, SwiftUI only (no UIKit unless no SwiftUI alternative exists).
2. **State:** `@Observable` classes with `@State`, `@Bindable`, `@Environment`.
3. **Navigation:** `NavigationStack` with `navigationDestination(for:)`.
4. **Tabs:** `Tab` inside `TabView`.
5. **Styling:** `foregroundStyle`, semantic colours, `.font(...)` text styles.
6. **Async:** `.task { }`, not `.onAppear { Task { } }`.
7. **Change watching:** `.onChange(of: value) { old, new in }`.
8. **Haptics:** `.sensoryFeedback(...)`.
9. **No:** `AnyView`, `print`, force unwrap `!`, `DispatchQueue.main.async`.
10. **One view = one struct.** Keep `body` short; extract child views.
11. **Folder structure:** feature-first; one home per concern.

---

## Recent changes (2026-12-04 consolidation)

- Theme, components and mascot are now one file each under `Design/`.
- All models merged into `Models/Models.swift`.
- Auth, Coach and Store services are one file each under `Services/`.
- Every screen area is one file under `Screens/`.
- Widget target merged into `MokoLiveActivity/MokoWidgets.swift`.
- Removed the WebKit SVG/HTML animation views, the unused Lottie demo, dead button styles,
  an unused animation coordinator, and several unused settings/onboarding views.
- Debug regression suites no longer run on launch (still in `Tests/`; a dedicated unit-test
  target is the remaining follow-up).

### Build status
✅ Xcode simulator build (iPhone 17, iOS 27.0): PASSED for both `Moko` and `MokoLiveActivity`.

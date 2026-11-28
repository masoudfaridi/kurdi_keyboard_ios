import SwiftUI

@main
struct KurdiKeyboardApp: App {
    @StateObject private var settings = SettingsModel.shared
    @Environment(\.scenePhase) private var scenePhase

    // Right-to-left comes from the app being a Persian app (fa.lproj, CFBundleLocalizations = [fa]):
    // iOS then lays out SwiftUI and its UIKit parts (lists, bars) RTL on any phone language.
    // Do NOT force it (SwiftUI layoutDirection or UIView.appearance().semanticContentAttribute):
    // a forced direction makes list cells mirror their text.

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environment(\.locale, Locale(identifier: "fa_IR"))
        }
        .onChange(of: scenePhase) { phase in
            // the keyboard may have changed values while the app was in the background
            if phase == .active { settings.reload() }
        }
    }
}

/// Tabs: home/guide, themes, settings, ready sentences, clipboard.
struct RootView: View {
    enum Tab: Hashable { case home, themes, settings, ready, clipboard }

    @State private var tab: Tab = .home

    var body: some View {
        TabView(selection: $tab) {
            NavigationView { GuideView() }
                .navigationViewStyle(StackNavigationViewStyle())
                .tabItem { Label("خانه", systemImage: "keyboard") }
                .tag(Tab.home)

            NavigationView { ThemePickerView() }
                .navigationViewStyle(StackNavigationViewStyle())
                .tabItem { Label("تم", systemImage: "paintpalette") }
                .tag(Tab.themes)

            NavigationView { SettingsView() }
                .navigationViewStyle(StackNavigationViewStyle())
                .tabItem { Label("تنظیمات", systemImage: "gearshape") }
                .tag(Tab.settings)

            NavigationView { ReadySentencesView() }
                .navigationViewStyle(StackNavigationViewStyle())
                .tabItem { Label("جمله‌های آماده", systemImage: "text.bubble") }
                .tag(Tab.ready)

            NavigationView { ClipboardView() }
                .navigationViewStyle(StackNavigationViewStyle())
                .tabItem { Label("کلیپ‌بورد", systemImage: "doc.on.clipboard") }
                .tag(Tab.clipboard)
        }
    }
}

import SwiftUI

@main
public struct SoulKnightEditorApp: App {
    @StateObject private var vm = EditorViewModel()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            ZStack {
                TabView {
                    WorkspaceView(vm: vm, onPickFile: { vm.openFilePicker() })
                        .tabItem {
                            Label("工作台", systemImage: "sparkles.rectangle.stack")
                        }

                    HeroesView(vm: vm)
                        .tabItem {
                            Label("角色", systemImage: "person.3.fill")
                        }

                    ItemsView(vm: vm)
                        .tabItem {
                            Label("物品", systemImage: "shippingbox.fill")
                        }

                    WeaponsView(vm: vm)
                        .tabItem {
                            Label("武器", systemImage: "flame.fill")
                        }

                    MoreView(vm: vm)
                        .tabItem {
                            Label("更多", systemImage: "ellipsis.circle.fill")
                        }
                }
                .tint(GlassPalette.accent)

                if vm.isBusy {
                    ZStack {
                        Color.black.opacity(0.25).ignoresSafeArea()
                        VStack(spacing: 14) {
                            ProgressView()
                                .controlSize(.large)
                            Text(vm.busyMessage.isEmpty ? "处理中…" : vm.busyMessage)
                                .font(.subheadline.weight(.medium))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 22)
                        .liquidGlassCard(cornerRadius: 22)
                    }
                    .transition(.opacity)
                }
            }
            .alert(vm.alertTitle, isPresented: $vm.showAlert) {
                Button("好的", role: .cancel) {}
            } message: {
                Text(vm.alertMessage)
            }
            .onOpenURL { url in
                vm.loadFromURL(url)
            }
        }
    }
}

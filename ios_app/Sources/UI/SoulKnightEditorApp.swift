import SwiftUI

@main
public struct SoulKnightEditorApp: App {
    @StateObject private var vm = EditorViewModel()
    @State private var showImporter = false

    public init() {}

    public var body: some Scene {
        WindowGroup {
            ZStack {
                TabView {
                    WorkspaceView(vm: vm, onPickFile: { showImporter = true })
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
            .sheet(isPresented: $showImporter) {
                DocumentOpenPicker(
                    onPick: { url in
                        showImporter = false
                        vm.loadFromURL(url)
                    },
                    onCancel: {
                        showImporter = false
                    }
                )
                .ignoresSafeArea()
            }
            .sheet(isPresented: $vm.showExporter) {
                if let url = vm.exportFileURL {
                    DocumentExportPicker(fileURL: url) { savedURL in
                        vm.showExporter = false
                        if let saved = savedURL {
                            vm.presentInfo(
                                "导出成功",
                                "已保存至：\(saved.lastPathComponent)\n（同时已在「我的 iPhone → 元气改档」留存副本）\n\n可直接回到元气骑士，用存档工具导入该 .gamesave 包（建议先断网进游戏核对）。"
                            )
                        }
                    }
                    .ignoresSafeArea()
                }
            }
            .sheet(isPresented: $vm.showShareSheet) {
                if let url = vm.exportFileURL {
                    ShareSheet(items: [url])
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

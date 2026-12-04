import SwiftUI
import UniformTypeIdentifiers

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
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 22)
                        .liquidGlassCard(cornerRadius: 22)
                    }
                    .transition(.opacity)
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.gamesave, .zip, .data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let first = urls.first {
                        vm.loadFromURL(first)
                    }
                case .failure(let err):
                    vm.presentError("无法选择文件", err.localizedDescription)
                }
            }
            .fileExporter(
                isPresented: $vm.showExporter,
                document: vm.exportDocument,
                contentType: .gamesave,
                defaultFilename: vm.exportFileName
            ) { result in
                switch result {
                case .success(let savedURL):
                    vm.presentInfo(
                        "导出成功",
                        "已保存至：\(savedURL.lastPathComponent)\n\n可直接回到元气骑士，用存档工具导入该 .gamesave 包（建议先断网进游戏核对）。"
                    )
                case .failure(let err):
                    vm.presentError("保存失败", err.localizedDescription)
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

import SwiftUI
import WebKit

struct ContentView: View {
    @StateObject private var model = BrowserModel()
    @FocusState private var isAddressFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Address bar + AdBlock toggle
            HStack(spacing: 8) {
                Button {
                    model.adBlockEnabled.toggle()
                } label: {
                    Image(systemName: model.adBlockEnabled ? "shield.fill" : "shield.slash")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(model.adBlockEnabled ? .green : .secondary)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel(model.adBlockEnabled ? "Disable ad blocker" : "Enable ad blocker")

                TextField("ค้นหา Google หรือพิมพ์ URL", text: $model.urlText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($isAddressFocused)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(10)
                    .onSubmit {
                        isAddressFocused = false
                        model.loadInput()
                    }

                Button {
                    model.desktopModeEnabled.toggle()
                } label: {
                    Image(systemName: model.desktopModeEnabled ? "desktopcomputer" : "iphone")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(model.desktopModeEnabled ? .orange : .secondary)
                        .frame(width: 28, height: 32)
                }
                .accessibilityLabel(model.desktopModeEnabled ? "Switch to mobile site" : "Switch to desktop site")

                Button {
                    isAddressFocused = false
                    model.reloadOrStop()
                } label: {
                    Image(systemName: model.isLoading && !model.showingHome ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 32, height: 32)
                }
                .disabled(model.showingHome)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.systemBackground))

            // Loading progress bar
            if model.isLoading && model.progress < 1.0 && !model.showingHome {
                ProgressView(value: model.progress)
                    .progressViewStyle(.linear)
                    .tint(.blue)
            }

            Divider()

            // Home screen or Web content (keep WKWebView alive so background audio continues)
            ZStack {
                WebViewRepresentable(webView: model.webView)
                    .ignoresSafeArea(edges: .horizontal)
                    .opacity(model.showingHome ? 0 : 1)
                    .allowsHitTesting(!model.showingHome)

                if model.showingHome {
                    HomeView(model: model)
                }
            }

            Divider()

            // Bottom navigation bar
            HStack {
                Button { model.goBack() } label: {
                    Image(systemName: "chevron.left")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .disabled(model.showingHome)

                Button { model.goForward() } label: {
                    Image(systemName: "chevron.right")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .disabled(!model.canGoForward && !(model.showingHome && model.webView.url != nil))

                Button {
                    isAddressFocused = false
                    model.loadHome()
                } label: {
                    Image(systemName: model.showingHome ? "house.fill" : "house")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .contextMenu {
                    Button {
                        isAddressFocused = false
                        model.showDefaultHome()
                    } label: {
                        Label("หน้าค้นหา + บุ๊กมาร์ก", systemImage: "magnifyingglass")
                    }

                    Button {
                        isAddressFocused = false
                        model.showingHomeSettings = true
                    } label: {
                        Label("ตั้งค่าหน้าแรก...", systemImage: "gearshape")
                    }
                }

                Button {
                    model.backgroundPlayEnabled.toggle()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: model.backgroundPlayEnabled ? "play.circle.fill" : "play.slash")
                        Text("BG")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(model.backgroundPlayEnabled ? .blue : .secondary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                }
                .accessibilityLabel(model.backgroundPlayEnabled ? "Disable background playback" : "Enable background playback")

                Button {
                    model.adBlockEnabled.toggle()
                } label: {
                    Text(model.adBlockEnabled ? "AdBlock" : "Ads ON")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(model.adBlockEnabled ? .green : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
            }
            .padding(.horizontal, 8)
            .background(Color(.systemBackground))
        }
        .sheet(isPresented: $model.showingHomeSettings) {
            HomeSettingsSheet(model: model)
        }
    }
}

private struct WebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

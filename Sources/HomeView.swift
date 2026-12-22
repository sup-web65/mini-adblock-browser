import SwiftUI

struct BookmarkItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var url: String

    var hostDisplay: String {
        guard let parsed = URL(string: url), let host = parsed.host else {
            return url
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var badgeText: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.first {
            return String(first).uppercased()
        }
        if let first = hostDisplay.first {
            return String(first).uppercased()
        }
        return "B"
    }

    var badgeColor: Color {
        let palette: [Color] = [.blue, .red, .green, .orange, .purple, .pink, .teal, .indigo]
        let hash = abs(title.hashValue ^ url.hashValue)
        return palette[hash % palette.count]
    }
}

struct HomeView: View {
    @ObservedObject var model: BrowserModel
    @State private var searchText: String = ""
    @State private var isEditing: Bool = false
    @State private var showingEditor: Bool = false
    @State private var editingBookmark: BookmarkItem? = nil

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                ZStack(alignment: .topTrailing) {
                    VStack(spacing: 6) {
                        Image(systemName: "globe")
                            .font(.system(size: 40, weight: .light))
                            .foregroundColor(.red)
                        Text("Browser")
                            .font(.title2.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)

                    Button {
                        model.showingHomeSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(12)
                    }
                    .accessibilityLabel("ตั้งค่าหน้าแรก")
                    .padding(.top, 8)
                    .padding(.trailing, 8)
                }

                // Google Search Box
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)

                    TextField("ค้นหา Google หรือพิมพ์ URL", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.body)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .onSubmit {
                            submitSearch()
                        }

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                    }

                    Button {
                        submitSearch()
                    } label: {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.blue)
                    }
                    .accessibilityLabel("ค้นหา")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color(.secondarySystemBackground))
                .cornerRadius(16)
                .padding(.horizontal, 16)

                // Bookmarks Section
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("บุ๊กมาร์ก")
                            .font(.headline)

                        Spacer()

                        Button {
                            editingBookmark = nil
                            showingEditor = true
                        } label: {
                            Label("เพิ่ม", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                        }

                        if !model.bookmarks.isEmpty {
                            Button {
                                withAnimation { isEditing.toggle() }
                            } label: {
                                Text(isEditing ? "เสร็จ" : "แก้ไข")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(isEditing ? .green : .secondary)
                            }
                            .padding(.leading, 10)
                        }
                    }
                    .padding(.horizontal, 16)

                    if model.bookmarks.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bookmark")
                                .font(.title2)
                                .foregroundColor(.secondary)
                            Text("ยังไม่มีบุ๊กมาร์ก กด \"+ เพิ่ม\" เพื่อสร้างทางลัด")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                        .background(Color(.secondarySystemBackground).opacity(0.6))
                        .cornerRadius(14)
                        .padding(.horizontal, 16)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(model.bookmarks) { item in
                                bookmarkCard(item)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                Spacer(minLength: 24)
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $showingEditor) {
            BookmarkEditorSheet(
                existing: editingBookmark,
                onSave: { title, url in
                    if let existing = editingBookmark {
                        model.updateBookmark(id: existing.id, title: title, url: url)
                    } else {
                        model.addBookmark(title: title, url: url)
                    }
                }
            )
        }
    }

    @ViewBuilder
    private func bookmarkCard(_ item: BookmarkItem) -> some View {
        ZStack(alignment: .topTrailing) {
            Button {
                if isEditing {
                    editingBookmark = item
                    showingEditor = true
                } else {
                    model.openURLString(item.url)
                }
            } label: {
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(item.badgeColor.opacity(0.18))
                            .frame(width: 52, height: 52)
                        Text(item.badgeText)
                            .font(.title3.weight(.bold))
                            .foregroundColor(item.badgeColor)
                    }

                    Text(item.title)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(item.hostDisplay)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 6)
                .background(Color(.secondarySystemBackground).opacity(0.75))
                .cornerRadius(14)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button {
                    editingBookmark = item
                    showingEditor = true
                } label: {
                    Label("แก้ไข", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    model.deleteBookmark(id: item.id)
                } label: {
                    Label("ลบ", systemImage: "trash")
                }
            }

            if isEditing {
                Button {
                    model.deleteBookmark(id: item.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.red)
                        .background(Circle().fill(Color(.systemBackground)))
                }
                .offset(x: 4, y: -4)
            }
        }
    }

    private func submitSearch() {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchText = ""
        model.openURLString(trimmed)
    }
}

private struct BookmarkEditorSheet: View {
    let existing: BookmarkItem?
    let onSave: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String = ""
    @State private var url: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("รายละเอียดบุ๊กมาร์ก")) {
                    TextField("ชื่อ (เช่น YouTube)", text: $title)
                    TextField("URL (เช่น youtube.com)", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(existing == nil ? "เพิ่มบุ๊กมาร์ก" : "แก้ไขบุ๊กมาร์ก")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ยกเลิก") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("บันทึก") {
                        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanURL.isEmpty else { return }
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(cleanTitle.isEmpty ? cleanURL : cleanTitle, cleanURL)
                        dismiss()
                    }
                    .disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let existing = existing {
                    title = existing.title
                    url = existing.url
                }
            }
        }
    }
}

struct HomeSettingsSheet: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var homeURLInput: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section(
                    header: Text("หน้าแรก (Home Page)"),
                    footer: Text("เว้นว่างไว้เพื่อใช้หน้าค้นหา Google + บุ๊กมาร์ก หรือกดค้างที่ปุ่มบ้านเพื่อเปิดตั้งค่านี้ได้ทุกเมื่อ")
                ) {
                    TextField("เช่น https://m.youtube.com", text: $homeURLInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if let currentURL = model.webView.url?.absoluteString, !model.showingHome {
                        Button {
                            homeURLInput = currentURL
                        } label: {
                            Label("ใช้หน้าเว็บปัจจุบัน", systemImage: "link")
                        }
                    }

                    Button(role: .destructive) {
                        homeURLInput = ""
                    } label: {
                        Label("ใช้หน้าแรกเริ่มต้น (ค้นหา + บุ๊กมาร์ก)", systemImage: "house")
                    }
                }
            }
            .navigationTitle("ตั้งค่าหน้าแรก")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ยกเลิก") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("บันทึก") {
                        model.setCustomHomeURL(homeURLInput)
                        dismiss()
                    }
                }
            }
            .onAppear {
                homeURLInput = model.customHomeURL
            }
        }
    }
}

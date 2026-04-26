import SwiftUI
import UniformTypeIdentifiers

@main
struct ExeconApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .navigationTitle("Execon")
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

struct ExtractedIcon: Identifiable {
    let id = UUID()
    let image: NSImage
    let rawData: Data
    let description: String
    let suggestedName: String
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = .underWindowBackground
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct ContentView: View {
    @State private var icons: [ExtractedIcon] = []
    @State private var errorMessage: String?
    @State private var isHoveringDrop = false
    
    let columns = [GridItem(.adaptive(minimum: 140), spacing: 20)]

    var body: some View {
        ZStack {
            VisualEffectBackground()
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "square.dashed.inset.filled")
                        .font(.system(size: 48, weight: .light))
                        .foregroundStyle(.linearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(.bottom, 4)
                    
                    Text("Execon")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("Extract Icons from Windows Executables")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Button(action: openFile) {
                        Label("Select .exe File", systemImage: "doc.badge.plus")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.large)
                    .padding(.top, 10)
                }
                .padding(.vertical, 30)
                .frame(maxWidth: .infinity)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.5))
                
                Divider()
                
                // Content Area
                ZStack {
                    if icons.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "arrow.down.doc")
                                .font(.system(size: 40))
                                .foregroundColor(Color(NSColor.tertiaryLabelColor))
                            Text("Drag & Drop .exe here")
                                .font(.title3)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 20) {
                                ForEach(icons) { icon in
                                    IconCard(icon: icon, onSave: saveIcon)
                                }
                            }
                            .padding(20)
                        }
                    }
                    
                    if let error = errorMessage {
                        VStack {
                            Spacer()
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text(error)
                            }
                            .padding()
                            .background(Material.ultraThinMaterial)
                            .foregroundColor(.red)
                            .cornerRadius(12)
                            .shadow(radius: 10)
                            .padding(.bottom, 20)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 600, minHeight: 500)
        .onDrop(of: [.fileURL], isTargeted: $isHoveringDrop) { providers in
            if let provider = providers.first {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { (item, error) in
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        DispatchQueue.main.async {
                            if url.pathExtension.lowercased() == "exe" {
                                self.errorMessage = nil
                                self.extract(url: url)
                            } else {
                                self.errorMessage = "Please drop a .exe file."
                            }
                        }
                    }
                }
                return true
            }
            return false
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.blue, lineWidth: isHoveringDrop ? 4 : 0)
                .ignoresSafeArea()
        )
    }
    
    // ... [openFile, extract, saveIcon Logic remains the same, omitted for space but keep it!]
    func openFile() {
        let panel = NSOpenPanel()
        panel.treatsFilePackagesAsDirectories = true
        if let type = UTType(filenameExtension: "exe") {
            panel.allowedContentTypes = [type]
        } else if let exeType = UTType("com.microsoft.portable-executable") {
            panel.allowedContentTypes = [exeType]
        }
        panel.allowsMultipleSelection = false
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                errorMessage = nil
                extract(url: url)
            }
        }
    }
    
    func extract(url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let parser = PEParser(data: data)
            let rawIcoFiles = try parser.extractIcoFiles()
            
            var extracted: [ExtractedIcon] = []
            for (index, ico) in rawIcoFiles.enumerated() {
                if let image = NSImage(data: ico.data) {
                    let desc = (ico.name.isEmpty || ico.name == "icon") ? "Icon \(index + 1)" : ico.name
                    extracted.append(ExtractedIcon(image: image, rawData: ico.data, description: desc, suggestedName: desc))
                }
            }
            
            if extracted.isEmpty {
                errorMessage = "No icons found in this executable."
            }
            
            self.icons = extracted
        } catch {
            errorMessage = "Failed to parse: \(error.localizedDescription)"
        }
    }
    
    func saveIcon(_ icon: ExtractedIcon) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .ico]
        panel.nameFieldStringValue = "\(icon.suggestedName).png"
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                do {
                    if url.pathExtension.lowercased() == "png" {
                        guard let tiffData = icon.image.tiffRepresentation,
                              let bitmap = NSBitmapImageRep(data: tiffData),
                              let pngData = bitmap.representation(using: .png, properties: [:]) else {
                            throw NSError(domain: "Execon", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG変換に失敗しました"])
                        }
                        try pngData.write(to: url)
                    } else {
                        try icon.rawData.write(to: url)
                    }
                } catch {
                    errorMessage = "Failed to save icon: \(error.localizedDescription)"
                }
            }
        }
    }
}

struct IconCard: View {
    let icon: ExtractedIcon
    let onSave: (ExtractedIcon) -> Void
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: icon.image)
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            Text(icon.description)
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(1)
                .truncationMode(.middle)
            
            Button {
                onSave(icon)
            } label: {
                Label("Save", systemImage: "square.and.arrow.down")
                    .font(.caption)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .opacity(isHovering ? 1.0 : 0.0)
            .animation(.easeInOut(duration: 0.2), value: isHovering)
        }
        .padding()
        .background(Material.regularMaterial)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
        .scaleEffect(isHovering ? 1.02 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isHovering)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

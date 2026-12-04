import EvaCore
import SwiftUI

/// How Eva thinks: private models sized to this Mac, or a provider with the user's key.
struct ModelsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var connecting: ProviderKind?
    @Local private var showAll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Models & keys")
                        .font(EvaFont.ui(26, .bold))
                        .foregroundStyle(palette.text)
                    Text("Choose how Eva thinks. Models on this Mac are private and work offline. A key lets Eva use the most capable cloud models.")
                        .font(EvaFont.ui(14))
                        .foregroundStyle(palette.textSecondary)
                }

                MacCard()

                if !model.engine.isAvailable {
                    Label("Eva's built-in model engine is missing from this copy of Eva. Reinstall Eva to run models on this Mac.", systemImage: "exclamationmark.triangle.fill")
                        .font(EvaFont.bodySmall)
                        .foregroundStyle(palette.warning)
                }

                section("Picked for this Mac", note: "Private, free and offline. Chosen for \(model.mac.memoryGB) GB of memory; pick one, or try them all.") {
                    VStack(spacing: 10) {
                        ForEach(model.mac.picks) { pick in
                            LocalModelRow(local: pick.model, pick: pick.kind)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Button { showAll.toggle() } label: {
                        Label(showAll ? "Hide other models" : "Show all \(LocalModel.catalog.count) models", systemImage: showAll ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    if showAll {
                        ForEach(LocalModel.catalog.filter { local in !model.mac.picks.contains { $0.model.id == local.id } }) { local in
                            LocalModelRow(local: local)
                        }
                    }
                }

                section("With your API key", note: "Your key stays on this Mac. Eva sends your messages straight to the provider; nothing passes through anyone else.") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                        ForEach(ProviderKind.allCases) { provider in
                            ProviderCard(provider: provider) { connecting = provider }
                        }
                    }
                }
            }
            .padding(.horizontal, 36)
            .padding(.top, 48)
            .padding(.bottom, 40)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(ChatBackdrop())
        .sheet(item: Binding(get: { connecting.map(ProviderSheetItem.init) }, set: { connecting = $0?.provider })) { item in
            ThemedRoot { KeySheet(provider: item.provider) }
                .environment(model)
        }
    }

    private func section<Content: View>(_ title: String, note: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(EvaFont.ui(16, .semibold)).foregroundStyle(palette.text)
                Text(note).font(EvaFont.ui(12.5)).foregroundStyle(palette.textTertiary)
            }
            content()
        }
    }
}

private struct ProviderSheetItem: Identifiable {
    let provider: ProviderKind
    var id: String { provider.rawValue }
}

/// This Mac at a glance: what Eva weighs when it recommends a model.
struct MacCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        let mac = model.mac
        HStack(spacing: 16) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(palette.cyan)
                .frame(width: 54, height: 54)
                .background(palette.cyan.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("Your Mac").font(EvaFont.ui(12, .medium)).foregroundStyle(palette.textTertiary)
                Text(mac.chip).font(EvaFont.ui(16, .semibold)).foregroundStyle(palette.text)
                HStack(spacing: 14) {
                    stat("memorychip", "\(mac.memoryGB) GB memory")
                    stat("internaldrive", "\(Format.bytes(mac.freeDiskBytes)) free")
                    if model.downloads.bytesOnDisk > 0 {
                        stat("shippingbox", "\(Format.bytes(model.downloads.bytesOnDisk)) in models")
                    }
                }
            }
            Spacer()
        }
        .padding(16)
        .card(radius: 16, fill: palette.surface.opacity(0.8))
    }

    private func stat(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(EvaFont.ui(12.5))
            .foregroundStyle(palette.textSecondary)
    }
}

struct LocalModelRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let local: LocalModel
    /// Shown as one of the three picks for this Mac.
    var pick: ModelPick.Kind?
    @Local private var confirmDelete = false

    private var featured: Bool { pick == .smartest }

    var body: some View {
        let fit = model.mac.fit(local)
        let installed = model.downloads.isInstalled(local)
        let inUse = model.brain == .local(local.id)
        HStack(alignment: .center, spacing: 16) {
            if let pick {
                VStack(spacing: 5) {
                    Image(systemName: Self.symbol(pick))
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(palette.cyan)
                        .frame(width: 44, height: 44)
                        .background(palette.cyan.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                if let pick {
                    Text(pick.title.uppercased())
                        .font(EvaFont.mono(10.5, .semibold))
                        .tracking(1)
                        .foregroundStyle(palette.cyan)
                }
                HStack(spacing: 8) {
                    Text(local.name).font(EvaFont.ui(featured ? 18 : 15, .semibold)).foregroundStyle(palette.text)
                    Text(local.maker).font(EvaFont.ui(11.5)).foregroundStyle(palette.textTertiary)
                    if inUse { badge("In use", palette.cyan) }
                }
                Text(pick.map { "\($0.explanation) \(local.summary)" } ?? local.summary).font(EvaFont.ui(13)).foregroundStyle(palette.textSecondary)
                HStack(spacing: 8) {
                    badge(fit.title, fit == .great ? palette.success : fit == .tight ? palette.warning : palette.danger)
                    if local.fast { badge("Quick", palette.cyan) }
                    if !local.usesTools { badge("Chat only", palette.textTertiary) }
                    Text("\(Format.bytes(local.bytes)) download · \(local.license)")
                        .font(EvaFont.ui(11.5))
                        .foregroundStyle(palette.textTertiary)
                }
                if let progress = model.downloads.progress[local.id] {
                    VStack(alignment: .leading, spacing: 4) {
                        if case .failed = progress.phase {} else {
                            ProgressView(value: progress.fraction).tint(palette.cyan).frame(maxWidth: 380)
                        }
                        Text(progress.detail)
                            .font(EvaFont.ui(11.5))
                            .foregroundStyle(progress.phase == .downloading || progress.phase == .verifying ? palette.textTertiary : palette.danger)
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 12)
            actions(installed: installed, inUse: inUse, fit: fit)
        }
        .padding(featured ? 20 : 14)
        .background {
            if featured {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [palette.cyan.opacity(0.12), palette.attention.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .card(radius: featured ? 18 : 14, fill: featured ? palette.surface.opacity(0.5) : palette.surface.opacity(0.8), stroke: featured ? palette.cyan.opacity(0.35) : nil)
        .confirmationDialog("Delete \(local.name)?", isPresented: $confirmDelete) {
            Button("Delete \(Format.bytes(local.bytes))", role: .destructive) {
                model.downloads.delete(local)
                if inUse { model.brain = nil }
            }
        } message: {
            Text("You can download it again any time.")
        }
    }

    @ViewBuilder
    private func actions(installed: Bool, inUse: Bool, fit: ModelFit) -> some View {
        HStack(spacing: 8) {
            if installed {
                if !inUse {
                    Button("Use") { model.brain = .local(local.id) }
                        .buttonStyle(PrimaryButtonStyle())
                }
                Button { confirmDelete = true } label: { Image(systemName: "trash") }
                    .buttonStyle(IconButtonStyle())
                    .help("Delete from this Mac")
            } else if model.downloads.isDownloading(local) {
                Button("Cancel") { model.downloads.cancel(local) }
                    .buttonStyle(SecondaryButtonStyle())
            } else if fit == .tooBig {
                Text("Needs about \(Int((Double(local.workingSetBytes) / 0.68 / 1_073_741_824).rounded(.up))) GB")
                    .font(EvaFont.ui(12))
                    .foregroundStyle(palette.textTertiary)
            } else if !model.mac.hasRoom(for: local) {
                Text("Not enough free disk space")
                    .font(EvaFont.ui(12))
                    .foregroundStyle(palette.danger)
            } else {
                Button {
                    model.use(local)
                } label: {
                    Label(model.downloads.progress[local.id] == nil ? "Download" : "Try again", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private static func symbol(_ kind: ModelPick.Kind) -> String {
        switch kind {
        case .smartest: "brain.head.profile"
        case .balanced: "scalemass"
        case .fastest: "bolt.fill"
        }
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(EvaFont.ui(11, .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct ProviderCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let provider: ProviderKind
    let action: () -> Void

    var body: some View {
        let connected = model.isSetUp(provider)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(provider.displayName).font(EvaFont.ui(14, .semibold)).foregroundStyle(palette.text)
                    Spacer()
                    if connected {
                        Label("Connected", systemImage: "checkmark.circle.fill")
                            .font(EvaFont.ui(11, .semibold))
                            .foregroundStyle(palette.success)
                    } else {
                        Image(systemName: "plus.circle").foregroundStyle(palette.textTertiary)
                    }
                }
                Text(provider.blurb).font(EvaFont.ui(12)).foregroundStyle(palette.textTertiary).lineLimit(2)
                if provider.isOnDevice {
                    Label("Private", systemImage: "lock.fill").font(EvaFont.ui(10.5, .medium)).foregroundStyle(palette.success)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .card(radius: 14, fill: palette.surface.opacity(0.8), stroke: connected ? palette.success.opacity(0.3) : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Connects a provider: get a key, paste it, Eva checks it and lists the models it unlocks.
struct KeySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let provider: ProviderKind
    @Local private var key = ""
    @Local private var endpoint = ""
    @Local private var checking = false
    @Local private var problem: String?
    @Local private var models: [String] = []
    @Local private var chosen = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Connect \(provider.displayName)").font(EvaFont.ui(20, .bold)).foregroundStyle(palette.text)
                    Text(provider.blurb).font(EvaFont.ui(13)).foregroundStyle(palette.textSecondary)
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(IconButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            if models.isEmpty {
                if let console = provider.consoleURL, provider.needsKey {
                    step("1", "Create a key on \(provider.vendorName)'s website. It takes a minute; most providers need a payment method or have a free tier.") {
                        Link(destination: console) { Label("Get a key", systemImage: "arrow.up.right.square") }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                } else if provider == .ollama {
                    step("1", "Ollama must be running on this Mac.") {
                        Link(destination: provider.consoleURL!) { Label("Get Ollama", systemImage: "arrow.up.right.square") }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                }
                if provider.hasEditableEndpoint {
                    step(provider == .ollama ? "2" : "1", "The server's address.") {
                        field(provider.endpointPlaceholder, text: $endpoint, secure: false)
                    }
                }
                if provider.needsKey || provider == .custom {
                    step("2", provider.needsKey ? "Paste your key here. It stays on this Mac, readable only by you." : "Its key, if it needs one.") {
                        field(provider.keyPlaceholder, text: $key, secure: true)
                    }
                }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(EvaFont.ui(12.5))
                        .foregroundStyle(palette.danger)
                }
                HStack {
                    if model.isSetUp(provider) {
                        Button("Disconnect", role: .destructive) {
                            model.forget(provider)
                            dismiss()
                        }
                        .buttonStyle(SecondaryButtonStyle(tint: palette.danger))
                    }
                    Spacer()
                    if checking { ProgressView().controlSize(.small) }
                    Button("Connect") { Task { await connect() } }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(checking || (provider.needsKey && key.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            } else {
                Label("Connected. Pick the model Eva should use.", systemImage: "checkmark.circle.fill")
                    .font(EvaFont.ui(13.5, .medium))
                    .foregroundStyle(palette.success)
                Picker("Model", selection: $chosen) {
                    ForEach(models, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                HStack {
                    Spacer()
                    Button("Use \(chosen)") {
                        model.brain = .cloud(provider, chosen)
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
                }
            }
        }
        .padding(26)
        .frame(width: 520)
        .background(palette.background)
        .onAppear {
            if provider.hasEditableEndpoint {
                endpoint = SecretStore.shared.endpoint(for: provider)?.absoluteString ?? (provider == .ollama ? provider.endpointPlaceholder : "")
            }
        }
    }

    private func connect() async {
        problem = nil
        checking = true
        defer { checking = false }
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        var base = provider.upstream
        if provider.hasEditableEndpoint {
            guard var url = SecretStore.endpointURL(endpoint) else {
                problem = "Enter an address like \(provider.endpointPlaceholder)."
                return
            }
            if provider == .ollama, url.path.hasSuffix("/v1") { url = SecretStore.endpointURL(String(url.absoluteString.dropLast(3))) ?? url }
            base = url
        }
        guard let base else { return }
        do {
            let found = try await ModelCatalog.fetch(provider, base: base, key: trimmedKey.isEmpty ? nil : trimmedKey)
            try model.saveKey(trimmedKey, endpoint: provider.hasEditableEndpoint ? endpoint : nil, for: provider)
            let list = found.isEmpty ? provider.suggestedModels : found
            model.cloudModels[provider] = list
            let preferred = provider.suggestedModels.first { list.contains($0) } ?? list.first ?? ""
            models = list.isEmpty ? [provider.defaultModel] : list
            chosen = preferred
        } catch {
            problem = provider == .ollama && (error as? URLError) != nil
                ? "Ollama isn't answering at that address. Open the Ollama app and try again."
                : error.localizedDescription
        }
    }

    private func step<Content: View>(_ number: String, _ text: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(EvaFont.ui(12, .bold))
                .foregroundStyle(palette.onAccent)
                .frame(width: 22, height: 22)
                .background(palette.accent, in: Circle())
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(EvaFont.ui(13)).foregroundStyle(palette.textSecondary)
                content()
            }
        }
    }

    private func field(_ placeholder: String, text: Binding<String>, secure: Bool) -> some View {
        Group {
            if secure {
                SecureField(placeholder, text: text)
            } else {
                TextField(placeholder, text: text)
            }
        }
        .textFieldStyle(.plain)
        .font(EvaFont.mono(13, .regular))
        .foregroundStyle(palette.text)
        .padding(10)
        .background(palette.recessed, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(palette.border))
    }
}

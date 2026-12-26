import AppKit
import UniformTypeIdentifiers
import SwiftUI
import RobaltCore

struct MacroView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @State private var showingSave = false
    @State private var showingLoad = false

    private var canOperate: Bool {
        model.macroAcceptedRisk && Permissions.current().accessibility
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Macro recorder").font(.robaltDisplay(28)).foregroundStyle(theme.onSurface)
                Text("Record your own keys and clicks on one account, then replay them at the original rhythm on another.")
                    .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Moderation risk").font(.robaltTitle(16)).foregroundStyle(theme.onSurface)
                        Spacer()
                        StatusChip(text: model.macroAcceptedRisk ? "Opted in" : "Off",
                                   tone: model.macroAcceptedRisk ? .running : .alert)
                    }
                    Text("Synthetic keyboard and mouse input may violate Roblox's terms and can put accounts at risk. Robalt only replays macros you record yourself, with the follower window focused, and lifts every key on stop or focus loss.")
                        .font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
                    Button(model.macroAcceptedRisk ? "I understand the risk" : "I understand the risk, enable macros") {
                        model.setMacroRiskAccepted(!model.macroAcceptedRisk)
                    }
                    .pillButton(model.macroAcceptedRisk ? .soft : .filled)
                }
            }

            HStack(spacing: 16) {
                pickerCard(title: "Record on", selection: Binding(
                    get: { model.sourceInstanceID ?? model.instances.first?.id },
                    set: { model.sourceInstanceID = $0 }))
                pickerCard(title: "Replay on", selection: Binding(
                    get: { model.targetInstanceID ?? model.instances.last?.id },
                    set: { model.targetInstanceID = $0 }))
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(model.macroRecording ? "Recording…" : "Capture")
                            .font(.robaltTitle(16)).foregroundStyle(theme.onSurface)
                        Spacer()
                        if let macro = model.currentMacro {
                            Text("\(macro.events.count) inputs · \(String(format: "%.1f", Double(macro.durationNs) / 1_000_000_000))s")
                                .font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant)
                        }
                    }
                    HStack(spacing: 8) {
                        Button(model.macroRecording ? "Stop recording" : "Record") {
                            if model.macroRecording { model.stopMacroRecording() } else { model.startMacroRecording() }
                        }
                        .pillButton(model.macroRecording ? .soft : .filled)
                        .disabled(!canOperate && !model.macroRecording)

                        Button("Save…") { showingSave = true }.pillButton(.soft)
                            .disabled(model.currentMacro == nil)
                        Button("Load…") { showingLoad = true }.pillButton(.soft)
                    }
                }
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Replay").font(.robaltTitle(16)).foregroundStyle(theme.onSurface)
                        Spacer()
                        Text("Loop").font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant)
                        HStack(spacing: 4) {
                            loopButton("Once", .once)
                            loopButton("2×", .count(2))
                            loopButton("5×", .count(5))
                            loopButton("Infinite", .infinite)
                        }
                    }
                    HStack(spacing: 8) {
                        Button(model.macroReplaying ? "Stop replay" : "Replay") {
                            if model.macroReplaying { model.stopMacroReplay() } else { model.startMacroReplay() }
                        }
                        .pillButton(model.macroReplaying ? .soft : .filled)
                        .disabled(!canOperate && !model.macroReplaying)
                        Spacer()
                    }
                }
            }

            if let status = model.macroStatus {
                HStack(spacing: 10) {
                    Image(systemName: "shield.checkered").foregroundStyle(theme.tertiary)
                    Text(status).font(.robaltBody(12)).foregroundStyle(theme.onSurface)
                    Spacer()
                    Button("Dismiss") { model.macroStatus = nil }.pillButton(.soft)
                }
                .padding(12)
                .background(theme.surfaceContainerLow)
                .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
            }
            Spacer()
        }
        .fileImporter(isPresented: $showingLoad, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { model.loadMacro(from: url) }
        }
        .fileExporter(isPresented: $showingSave, document: MacroDocument(recording: model.currentMacro),
                      contentType: .json, defaultFilename: "RobaltMacro.json") { result in
            if case .success(let url) = result { model.saveMacro(to: url) }
        }
    }

    private func pickerCard(title: String, selection: Binding<UUID?>) -> some View {
        ExpressiveCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.robaltLabel(12)).foregroundStyle(theme.onSurfaceVariant)
                Picker(title, selection: selection) {
                    Text("Choose account").tag(nil as UUID?)
                    ForEach(model.instances) { Text($0.displayName).tag(Optional($0.id)) }
                }
                .pickerStyle(.menu)
                .foregroundStyle(theme.onSurface)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func loopButton(_ label: String, _ value: MacroLoop) -> some View {
        Button {
            model.macroLoop = value
        } label: {
            Text(label).font(.robaltLabel(11))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .foregroundStyle(model.macroLoop == value ? theme.onSurface : theme.onSurfaceVariant)
                .background(Capsule().fill(model.macroLoop == value ? theme.surfaceContainerHighest : .clear))
        }.buttonStyle(.plain)
    }
}

private struct MacroDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let recording: MacroRecording?

    init(recording: MacroRecording?) { self.recording = recording }

    init(configuration: ReadConfiguration) throws {
        recording = try MacroRecording.decode(data: configuration.file.regularFileContents ?? Data())
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let recording else { throw MacroError.emptyRecording }
        return FileWrapper(regularFileWithContents: try recording.encoded())
    }
}

import AppKit
import CoreGraphics
import SwiftUI
import UniformTypeIdentifiers
import RobaltCore

struct WatchView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @Namespace private var targetNamespace
    @Namespace private var frequencyNamespace

    @State private var isDropTargeted = false
    @State private var showingImagePicker = false

    private enum FrequencyOption: String, CaseIterable, Identifiable {
        case once = "Once"
        case every = "Every appearance"
        case cooldown = "Cooldown"
        var id: String { rawValue }
    }

    private var frequencyBinding: Binding<FrequencyOption> {
        Binding(
            get: {
                switch model.watchSettings.frequency {
                case .once: return .once
                case .everyAppearance: return .every
                case .cooldown: return .cooldown
                }
            },
            set: { option in
                let freq: AlertFrequency
                switch option {
                case .once: freq = .once
                case .every: freq = .everyAppearance
                case .cooldown: freq = .cooldown(30)
                }
                model.updateWatchSettings(WatchSettings(
                    target: model.watchSettings.target,
                    frequency: freq,
                    saveScreenshot: model.watchSettings.saveScreenshot,
                    threshold: model.watchSettings.threshold))
            })
    }

    private struct TargetOption: Hashable {
        let label: String
        let target: WatchTarget
    }

    private var targetOptions: [TargetOption] {
        [TargetOption(label: "All instances", target: .all)]
            + model.instances.map { TargetOption(label: $0.displayName, target: .instance($0.id)) }
    }

    private var selectedTarget: Binding<TargetOption> {
        Binding(
            get: {
                targetOptions.first { $0.target == model.watchSettings.target } ?? targetOptions[0]
            },
            set: { option in
                model.updateWatchSettings(WatchSettings(
                    target: option.target,
                    frequency: model.watchSettings.frequency,
                    saveScreenshot: model.watchSettings.saveScreenshot,
                    threshold: model.watchSettings.threshold))
            })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Watch")
                        .font(.robaltDisplay(34))
                        .tracking(-1.1)
                        .foregroundStyle(theme.onSurface)
                    Text("Show Robalt what to look for. It watches your screens and pings you when it appears.")
                        .font(.robaltBody(14))
                        .foregroundStyle(theme.onSurfaceVariant)
                }

                HStack(spacing: 12) {
                    Button(model.isFarming ? "Stop farm" : "Start farm") {
                        model.isFarming ? model.stopFarm() : model.startFarm()
                    }
                    .pillButton(model.isFarming ? .soft : .filled)
                    StatusChip(text: model.isFarming ? "Watching" : "Idle",
                               tone: model.isFarming ? .running : .stopped)
                    Spacer()
                    Button("Test alert") { model.testAlert() }.pillButton(.tonal)
                    Button("Test against preview") { model.calibrateAgainstPreview() }.pillButton(.soft)
                }

                if let message = model.watchMessage {
                    Text(message)
                        .font(.robaltBody(13))
                        .foregroundStyle(theme.onSurface)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(theme.surfaceContainerHigh))
                        .transition(.opacity)
                }

                ExpressiveCard {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("What to look for")
                            .font(.robaltTitle(20))
                            .foregroundStyle(theme.onSurface)
                        referencePreview
                        HStack(spacing: 10) {
                            Button("Choose picture") { showingImagePicker = true }.pillButton(.tonal)
                            Button("Paste screenshot") { pasteFromClipboard() }.pillButton(.soft)
                            Spacer()
                            if let score = model.calibrationScore {
                                StatusChip(text: String(format: "Score %.2f", score), tone: .running)
                            }
                        }
                    }
                }

                ExpressiveCard {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Where and how")
                            .font(.robaltTitle(20))
                            .foregroundStyle(theme.onSurface)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Where it watches")
                                .font(.robaltLabel(13))
                                .foregroundStyle(theme.onSurfaceVariant)
                            SegmentedPill(items: targetOptions, selection: selectedTarget,
                                          label: { Text($0.label) }, namespace: targetNamespace)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Alert frequency")
                                .font(.robaltLabel(13))
                                .foregroundStyle(theme.onSurfaceVariant)
                            SegmentedPill(items: FrequencyOption.allCases, selection: frequencyBinding,
                                          label: { Text($0.rawValue) }, namespace: frequencyNamespace)
                        }

                        ExpressiveToggle(
                            title: "Save match screenshot",
                            subtitle: "Saved to Pictures/Robalt and attached to your Discord ping",
                            isOn: Binding(
                                get: { model.watchSettings.saveScreenshot },
                                set: {
                                    model.updateWatchSettings(WatchSettings(
                                        target: model.watchSettings.target,
                                        frequency: model.watchSettings.frequency,
                                        saveScreenshot: $0,
                                        threshold: model.watchSettings.threshold))
                                }))
                    }
                }

                if !model.recentMatches.isEmpty {
                    ExpressiveCard {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Recent matches")
                                .font(.robaltTitle(20))
                                .foregroundStyle(theme.onSurface)
                            ScrollView(.horizontal) {
                                HStack(spacing: 14) {
                                    ForEach(model.recentMatches) { match in
                                        VStack(alignment: .leading, spacing: 6) {
                                            if let url = match.screenshotURL,
                                               let data = try? Data(contentsOf: url),
                                               let ns = NSImage(data: data) {
                                                Image(nsImage: ns)
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fill)
                                                    .frame(width: 150, height: 94)
                                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                            } else {
                                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                    .fill(theme.surfaceContainerHigh)
                                                    .frame(width: 150, height: 94)
                                            }
                                            Text(match.date.formatted(date: .omitted, time: .shortened))
                                                .font(.robaltLabel(11))
                                                .foregroundStyle(theme.onSurfaceVariant)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 30)
        }
        .fileImporter(isPresented: $showingImagePicker, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result,
               let data = try? Data(contentsOf: url),
               let image = NSBitmapImageRep(data: data)?.cgImage {
                model.setReferenceImage(image)
            }
        }
        .onDrop(of: [.image, .fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
            return true
        }
    }

    private var referencePreview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isDropTargeted ? theme.primaryContainer : theme.surfaceContainerLow)
                .frame(height: 190)
            if let image = model.referenceImage {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(16)
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 26))
                        .foregroundStyle(theme.onSurfaceVariant)
                    Text("Drop a screenshot here, paste, or choose a picture")
                        .font(.robaltBody(13))
                        .foregroundStyle(theme.onSurfaceVariant)
                }
            }
        }
        .animation(RobaltTheme.fadeAnimation, value: model.referenceImage != nil)
    }

    private func pasteFromClipboard() {
        guard let image = NSImage(pasteboard: .general),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            model.watchMessage = "No image on the clipboard. Take a screenshot first."
            return
        }
        model.setReferenceImage(cg)
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        for provider in providers {
            if provider.canLoadObject(ofClass: NSImage.self) {
                provider.loadObject(ofClass: NSImage.self) { object, _ in
                    if let ns = object as? NSImage,
                       let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                        Task { @MainActor in model.setReferenceImage(cg) }
                    }
                }
                return
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                    guard let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil),
                          let ns = NSImage(contentsOf: url),
                          let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
                    Task { @MainActor in model.setReferenceImage(cg) }
                }
                return
            }
        }
    }
}

import SwiftUI

/// Picks what to export, PNGs or the race data, shows it, and hands it to the share sheet.
/// Data is its own choice rather than an extra file beside the images, so sharing images
/// still offers to save them to Photos.
struct ExportSheet: View {
    enum Selection: String, CaseIterable, Identifiable {
        case both = "Both"
        case maze = "Maze"
        case overlay = "Overlays"
        case data = "Data"

        var id: Self { self }

        var styles: [MazeExport.Style] {
            switch self {
            case .both: MazeExport.Style.allCases
            case .maze: [.maze]
            case .overlay: [.overlay]
            case .data: []
            }
        }
    }

    let document: MazeDocument

    @Environment(\.dismiss) private var dismiss
    @State private var selection = Selection.both
    @State private var files: [URL] = []
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Export", selection: $selection) {
                    ForEach(Selection.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)

                Group {
                    if selection == .data {
                        RaceDataSummary(data: raceData)
                    } else {
                        HStack(spacing: 12) {
                            ForEach(files, id: \.self) { file in
                                ExportThumbnail(file: file)
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)

                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                ShareLink(items: files) {
                    Label(shareTitle, systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(files.isEmpty)
            }
            .padding()
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onChange(of: selection, initial: true) { render() }
    }

    private var raceData: MazeRaceData { MazeExport.raceData(of: document) }

    private var shareTitle: String {
        if selection == .data { return "Share data" }
        return files.count == 1 ? "Share image" : "Share \(files.count) images"
    }

    private var summary: String {
        if selection == .data {
            return raceData.routes.isEmpty
                ? "There is nothing to export until a path runs from a Start to an End."
                : "JSON with every stop on each finished path, measured to line up with the PNG."
        }
        let size = MazeExport.pixelSize(of: document)
        return "Transparent PNG, \(Int(size.width)) × \(Int(size.height)) pixels. Always exported in the light look."
    }

    private func render() {
        do {
            if selection == .data {
                files = raceData.routes.isEmpty ? [] : [try MazeExport.writeJSON(of: document)]
            } else {
                files = try selection.styles.map { try MazeExport.writePNG(of: document, style: $0) }
            }
            errorMessage = nil
        } catch {
            files = []
            errorMessage = "Couldn't create the export. \(error.localizedDescription)"
        }
    }
}

/// One exported image on a white card, since the PNG itself has no background.
private struct ExportThumbnail: View {
    let file: URL

    var body: some View {
        if let image = UIImage(contentsOfFile: file.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(8)
                .background(.white, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.4)))
        }
    }
}

/// Each team's route at a glance, to check the step and point counts before sharing.
private struct RaceDataSummary: View {
    let data: MazeRaceData

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Team.allCases, id: \.self) { team in
                VStack(alignment: .leading, spacing: 4) {
                    Text(team.name).font(.headline)
                    if let route = data.routes[team.rawValue] {
                        Text("\(route.points) points, \(route.steps) steps at \(data.stepsPerPoint) per point")
                        Text(roomSummary(route))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("No finished path, so it is left out")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func roomSummary(_ route: MazeRaceData.Route) -> String {
        let count = route.stops.count { $0.room != nil } - 2
        return count == 1 ? "1 room on the way" : "\(count) rooms on the way"
    }
}

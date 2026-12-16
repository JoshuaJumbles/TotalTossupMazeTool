import Foundation
import Testing
@testable import MazeTool

@MainActor
struct MazeRaceDataTests {
    private func addRoom(_ maze: inout Maze, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int, _ marker: Room.Marker?) {
        maze.addRoom(Room(from: Cell(x: x1, y: y1), to: Cell(x: x2, y: y2)))
        while maze.room(at: Cell(x: x1, y: y1))?.marker != marker {
            maze.cycleMarker(at: Cell(x: x1, y: y1))
        }
    }

    private func path(_ maze: inout Maze, _ points: (Int, Int)...) {
        for (start, end) in zip(points, points.dropFirst()) {
            maze.carvePath(from: Cell(x: start.0, y: start.1), to: Cell(x: end.0, y: end.1))
        }
    }

    private func point(_ x: Int, _ y: Int) -> MazeRaceData.Point { .init(Cell(x: x, y: y)) }

    /// Blue goes right along the top, through a 2 × 2 room it leaves by another cell, and
    /// down to the End, crossing red's straight run on the way.
    private func makeDocument() -> MazeDocument {
        var document = MazeDocument(name: "Harbor", width: 10, height: 10)
        addRoom(&document.maze, 0, 0, 0, 0, .blueStart)
        addRoom(&document.maze, 3, 0, 4, 1, nil)
        addRoom(&document.maze, 6, 8, 8, 9, .end)
        path(&document.maze, (0, 0), (3, 0))
        path(&document.maze, (4, 1), (7, 1), (7, 8))
        addRoom(&document.maze, 0, 5, 0, 5, .redStart)
        document.maze.toggleCrossover(at: Cell(x: 7, y: 5))
        path(&document.maze, (0, 5), (9, 5), (9, 8), (8, 8))
        return document
    }

    @Test func stopsRunFromTheStartToTheEndOnePerStep() throws {
        let route = try #require(MazeExport.raceData(of: makeDocument()).routes["blue"])

        #expect(route.stops == [
            .init(step: 0, room: "blue-start", exit: point(0, 0)),
            .init(step: 1, room: "blue-room-1", enter: point(3, 0), exit: point(4, 1)),
            .init(step: 2, corner: point(7, 1)),
            .init(step: 3, room: "end", enter: point(7, 8)),
        ])
        #expect(route.steps == 3)
        #expect(route.points == 1)
    }

    @Test func crossingsSayWhichPathIsOnTop() throws {
        var document = makeDocument()
        let data = MazeExport.raceData(of: document)

        #expect(data.routes["red"]?.crossings == [.init(x: 7, y: 5, horizontal: true, onTop: true)])
        #expect(data.routes["blue"]?.crossings == [.init(x: 7, y: 5, horizontal: false, onTop: false)])

        document.maze.toggleCrossover(at: Cell(x: 7, y: 5))
        #expect(MazeExport.raceData(of: document).routes["blue"]?.crossings.first?.onTop == true)
    }

    @Test func aSharedEndIsListedOnce() {
        let rooms = MazeExport.raceData(of: makeDocument()).rooms

        #expect(rooms.map(\.id) == ["blue-start", "blue-room-1", "end", "red-start"])
        #expect(rooms[1] == .init(id: "blue-room-1", x: 3, y: 0, width: 2, height: 2))
    }

    @Test func separateEndsAreNamedByTeam() {
        var document = MazeDocument(name: "Two ends", width: 8, height: 4)
        addRoom(&document.maze, 0, 0, 0, 0, .blueStart)
        addRoom(&document.maze, 6, 0, 6, 0, .end)
        path(&document.maze, (0, 0), (6, 0))
        addRoom(&document.maze, 0, 2, 0, 2, .redStart)
        addRoom(&document.maze, 6, 2, 6, 2, .end)
        path(&document.maze, (0, 2), (6, 2))

        let data = MazeExport.raceData(of: document)

        #expect(data.rooms.map(\.id) == ["blue-start", "blue-end", "red-start", "red-end"])
        #expect(data.routes["red"]?.stops.last?.room == "red-end")
    }

    @Test func aTeamWithoutAFinishedRouteIsLeftOut() {
        var document = MazeDocument(name: "One team", width: 8, height: 4)
        addRoom(&document.maze, 0, 0, 0, 0, .redStart)
        addRoom(&document.maze, 6, 0, 6, 0, .end)
        path(&document.maze, (0, 0), (6, 0))
        addRoom(&document.maze, 0, 2, 0, 2, .blueStart)
        path(&document.maze, (0, 2), (4, 2))

        let data = MazeExport.raceData(of: document)

        #expect(Array(data.routes.keys) == ["red"])
        #expect(data.rooms.map(\.id) == ["red-start", "end"])
    }

    @Test func theImageMeasurementsMatchThePNG() throws {
        let document = makeDocument()
        let image = MazeExport.raceData(of: document).image
        let png = try #require(MazeExport.image(of: document, style: .maze)?.cgImage)

        #expect(image.width == png.width)
        #expect(image.height == png.height)
        #expect(Double(image.width) == image.inset * 2 + image.cellSize * 10)
    }

    @Test func theFileIsNamedAfterTheMazeAndReadsBack() throws {
        let document = makeDocument()
        let url = try MazeExport.writeJSON(of: document)

        #expect(url.lastPathComponent == "Harbor-data.json")
        let decoded = try JSONDecoder().decode(MazeRaceData.self, from: Data(contentsOf: url))
        #expect(decoded == MazeExport.raceData(of: document))
    }
}

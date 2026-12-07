import Foundation
import Testing
@testable import MazeTool

struct TunnelTests {
    private func cell(_ x: Int, _ y: Int) -> Cell { Cell(x: x, y: y) }

    private func addRoom(_ maze: inout Maze, at cell: Cell, _ marker: Room.Marker?) {
        maze.addRoom(Room(from: cell, to: cell))
        while maze.room(at: cell)?.marker != marker {
            maze.cycleMarker(at: cell)
        }
    }

    private func path(_ maze: inout Maze, _ points: (Int, Int)...) {
        for (start, end) in zip(points, points.dropFirst()) {
            maze.carvePath(from: cell(start.0, start.1), to: cell(end.0, end.1))
        }
    }

    /// Blue runs left to right along y = 4 and red runs top to bottom along x = 4, each to its own End.
    private func crossingMaze(marked: Bool) -> Maze {
        var maze = Maze(width: 10, height: 10)
        addRoom(&maze, at: cell(0, 4), .blueStart)
        addRoom(&maze, at: cell(8, 4), .end)
        addRoom(&maze, at: cell(4, 0), .redStart)
        addRoom(&maze, at: cell(4, 8), .end)
        if marked { maze.toggleCrossover(at: cell(4, 4)) }
        path(&maze, (0, 4), (8, 4))
        path(&maze, (4, 0), (4, 8))
        return maze
    }

    @Test func tappingMarksThenFlipsWhichPathIsOnTop() {
        var maze = Maze(width: 6, height: 6)

        let marked = maze.toggleCrossover(at: cell(2, 2))
        #expect(marked)
        #expect(maze.crossover(at: cell(2, 2))?.horizontalOnTop == true)
        #expect(!maze.isCarved(cell(2, 2)))

        maze.toggleCrossover(at: cell(2, 2))
        #expect(maze.crossover(at: cell(2, 2))?.horizontalOnTop == false)
        #expect(maze.crossovers.count == 1)
    }

    @Test func borderAndRoomCellsCannotBeMarked() {
        var maze = Maze(width: 6, height: 6)
        maze.addRoom(Room(from: cell(2, 2), to: cell(3, 3)))

        for refused in [cell(0, 2), cell(5, 2), cell(2, 0), cell(2, 5), cell(2, 2)] {
            let marked = maze.toggleCrossover(at: refused)
            #expect(!marked)
        }
        #expect(maze.crossovers.isEmpty)
    }

    @Test func crossoverIsBridgedOnceBothPathsRunThrough() {
        var maze = Maze(width: 6, height: 6)
        maze.toggleCrossover(at: cell(2, 2))

        path(&maze, (0, 2), (4, 2))
        #expect(!maze.isBridged(cell(2, 2)))

        path(&maze, (2, 0), (2, 4))
        #expect(maze.isBridged(cell(2, 2)))
        #expect(!maze.isBridged(cell(2, 1)))
    }

    @Test func eraseAndRoomsRemoveTheMark() {
        var maze = Maze(width: 8, height: 8)
        maze.toggleCrossover(at: cell(2, 2))
        maze.toggleCrossover(at: cell(5, 5))

        maze.erase(cell(2, 2))
        maze.addRoom(Room(from: cell(4, 4), to: cell(5, 5)))

        #expect(maze.crossovers.isEmpty)
    }

    @Test func codingRoundTripsCrossoversAndOldFilesLoadWithNone() throws {
        var maze = Maze(width: 6, height: 6)
        maze.toggleCrossover(at: cell(2, 2))
        maze.toggleCrossover(at: cell(3, 3))
        maze.toggleCrossover(at: cell(3, 3))

        let decoded = try JSONDecoder().decode(Maze.self, from: JSONEncoder().encode(maze))
        #expect(decoded == maze)

        let old = ###"{"width":2,"height":1,"cells":["##"],"right":["#."],"down":[".."]}"###
        #expect(try JSONDecoder().decode(Maze.self, from: Data(old.utf8)).crossovers.isEmpty)
    }

    @Test func unmarkedCrossingIsStillAJunction() {
        let analysis = MazeAnalysis(maze: crossingMaze(marked: false), stepsPerMove: 4)

        #expect(analysis.routes[.blue]?.totalSteps == nil)
        #expect(analysis.issues.contains { $0.message == "Blue path splits at a junction" })
    }

    @Test func bothTeamsGoStraightThroughACrossoverWithoutAStop() {
        let analysis = MazeAnalysis(maze: crossingMaze(marked: true), stepsPerMove: 4)
        let blue = analysis.routes[.blue]
        let red = analysis.routes[.red]

        #expect(blue?.totalSteps == 1)
        #expect(red?.totalSteps == 1)
        #expect(blue?.stops.isEmpty == true)
        #expect(blue?.crossings == [Route.Crossing(cell: cell(4, 4), horizontal: true)])
        #expect(red?.crossings == [Route.Crossing(cell: cell(4, 4), horizontal: false)])
        #expect(blue?.cells.contains(cell(4, 4)) == false)
        #expect(analysis.issues.isEmpty)
    }

    @Test func onePathCanCrossOverItself() {
        var maze = Maze(width: 10, height: 10)
        addRoom(&maze, at: cell(0, 4), .blueStart)
        addRoom(&maze, at: cell(8, 1), .end)
        maze.toggleCrossover(at: cell(3, 4))
        path(&maze, (0, 4), (6, 4), (6, 7), (3, 7), (3, 1), (8, 1))

        let route = MazeAnalysis(maze: maze, stepsPerMove: 4).routes[.blue]

        #expect(route?.stops.map(\.step) == [1, 2, 3, 4])
        #expect(route?.totalSteps == 5)
        #expect(route?.crossings == [
            Route.Crossing(cell: cell(3, 4), horizontal: true),
            Route.Crossing(cell: cell(3, 4), horizontal: false),
        ])
    }

    @Test func bendInsideACrossoverStopsTheRouteThere() {
        var maze = Maze(width: 10, height: 10)
        addRoom(&maze, at: cell(0, 4), .blueStart)
        maze.toggleCrossover(at: cell(4, 4))
        path(&maze, (0, 4), (4, 4), (4, 8))

        let analysis = MazeAnalysis(maze: maze, stepsPerMove: 4)

        #expect(analysis.routes[.blue]?.totalSteps == nil)
        #expect(analysis.issues.contains(MazeIssue(
            message: "Blue path can't go straight through a crossover", cells: [cell(4, 4)], marksCanvas: true
        )))
    }

    @Test func unfinishedAndRoomSideCrossoversAreReported() {
        var maze = crossingMaze(marked: true)
        maze.toggleCrossover(at: cell(7, 6))
        maze.toggleCrossover(at: cell(7, 4))

        let messages = MazeAnalysis(maze: maze, stepsPerMove: 4).issues.map(\.message)

        #expect(messages.contains("2 crossovers without two paths straight through"))
        #expect(messages.contains("1 crossover next to a room"))
    }
}

@MainActor
struct TunnelEditingTests {
    private let directory = URL.temporaryDirectory.appending(path: "MazeToolTests-\(UUID().uuidString)")

    private func makeModel(width: Int = 8, height: Int = 6, _ symmetry: Symmetry = .off) throws -> EditorModel {
        let store = DocumentStore(directory: directory)
        let model = EditorModel(document: try store.create(name: "Test", width: width, height: height), store: store)
        model.symmetry = symmetry
        return model
    }

    private func tap(_ model: EditorModel, _ tool: EditorModel.Tool, _ cell: Cell) {
        model.tool = tool
        model.drag(to: cell, vertex: cell)
        model.endStroke()
    }

    @Test func tunnelToolMarksAndFlipsAsUndoSteps() throws {
        let model = try makeModel()

        tap(model, .tunnel, Cell(x: 2, y: 2))
        tap(model, .tunnel, Cell(x: 2, y: 2))
        #expect(model.maze.crossover(at: Cell(x: 2, y: 2))?.horizontalOnTop == false)
        #expect(model.undoStack.count == 2)

        model.undo()
        #expect(model.maze.crossover(at: Cell(x: 2, y: 2))?.horizontalOnTop == true)

        tap(model, .tunnel, Cell(x: 0, y: 2))
        #expect(model.maze.crossovers.count == 1)
        #expect(model.undoStack.count == 1)
    }

    @Test func marksAndFlipsAreMirrored() throws {
        let model = try makeModel(.leftRight)

        tap(model, .tunnel, Cell(x: 2, y: 2))
        #expect(model.maze.crossover(at: Cell(x: 5, y: 2))?.horizontalOnTop == true)

        tap(model, .tunnel, Cell(x: 5, y: 2))
        #expect(model.maze.crossover(at: Cell(x: 2, y: 2))?.horizontalOnTop == false)
        #expect(model.maze.crossover(at: Cell(x: 5, y: 2))?.horizontalOnTop == false)
    }

    @Test func cellThatIsItsOwnMirrorImageIsToggledOnce() throws {
        let model = try makeModel(width: 7, height: 7, .rotate)

        tap(model, .tunnel, Cell(x: 3, y: 3))

        #expect(model.maze.crossovers == [Crossover(x: 3, y: 3, horizontalOnTop: true)])
    }

    @Test func eraseRemovesAMarkAndItsMirrorImage() throws {
        let model = try makeModel(.leftRight)
        tap(model, .tunnel, Cell(x: 2, y: 2))

        tap(model, .erase, Cell(x: 2, y: 2))

        #expect(model.maze.crossovers.isEmpty)
        #expect(model.undoStack.count == 2)
    }
}

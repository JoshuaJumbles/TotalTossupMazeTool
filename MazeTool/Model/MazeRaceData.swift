import Foundation

/// What another program needs to draw each team's progress over an exported maze: where
/// every step of a finished route ends, and how those places line up with the PNG.
/// See docs/race-data.md for the format.
struct MazeRaceData: Codable, Equatable {
    static let currentVersion = 1

    struct Point: Codable, Equatable {
        var x: Int
        var y: Int

        init(_ cell: Cell) {
            x = cell.x
            y = cell.y
        }
    }

    struct Grid: Codable, Equatable {
        var width: Int
        var height: Int
    }

    /// The exported PNG in pixels. The centre of cell (x, y) is at
    /// `inset + (x + 0.5) * cellSize`, and likewise down.
    struct Image: Codable, Equatable {
        var width: Int
        var height: Int
        var cellSize: Double
        var inset: Double
    }

    struct Room: Codable, Equatable {
        /// `blue-start`, `blue-room-1` and so on in the order the team reaches them, and `end`.
        var id: String
        var x: Int
        var y: Int
        var width: Int
        var height: Int
    }

    /// Where a step ends: a corner, or a room. Step 0 is the Start and the last is the End.
    struct Stop: Codable, Equatable {
        var step: Int
        var corner: Point?
        var room: String?
        /// The room cells the route comes in and goes out by.
        var enter: Point?
        var exit: Point?
    }

    /// A pass straight through a crossover, which is not a stop.
    struct Crossing: Codable, Equatable {
        var x: Int
        var y: Int
        var horizontal: Bool
        /// Whether this pass is the bridge rather than the tunnel.
        var onTop: Bool
    }

    struct Route: Codable, Equatable {
        var steps: Int
        /// Points needed to finish, counting a short last one.
        var points: Int
        var stops: [Stop]
        var crossings: [Crossing]
    }

    var version = MazeRaceData.currentVersion
    var name: String
    var grid: Grid
    var image: Image
    var stepsPerPoint: Int
    var rooms: [Room] = []
    /// Finished routes by team, `blue` and `red`. A team without one is left out.
    var routes: [String: Route] = [:]

    init(document: MazeDocument, image: Image) {
        let maze = document.maze
        let analysis = MazeAnalysis(maze: maze, stepsPerMove: document.settings.stepsPerMove)
        name = document.name
        grid = Grid(width: maze.width, height: maze.height)
        self.image = image
        stepsPerPoint = analysis.stepsPerMove

        let finished = Team.allCases.compactMap { team in
            analysis.routes[team].flatMap { $0.totalSteps == nil ? nil : $0 }
        }
        let sharesEnd = Set(finished.compactMap { $0.visits.last.map { Cell(x: $0.room.x, y: $0.room.y) } }).count <= 1

        for route in finished {
            guard let steps = route.totalSteps, let points = analysis.moves(for: route.team) else { continue }
            let team = route.team.rawValue
            let ids = route.visits.indices.map { index in
                switch index {
                case 0: "\(team)-start"
                case route.visits.count - 1: sharesEnd ? "end" : "\(team)-end"
                default: "\(team)-room-\(index)"
                }
            }
            for (id, visit) in zip(ids, route.visits) where !rooms.contains(where: { $0.id == id }) {
                let room = visit.room
                rooms.append(Room(id: id, x: room.x, y: room.y, width: room.width, height: room.height))
            }

            func stop(_ step: Int, visit index: Int) -> Stop {
                let visit = route.visits[index]
                return Stop(step: step, room: ids[index], enter: visit.entrance.map(Point.init), exit: visit.exit.map(Point.init))
            }
            var stops = [stop(0, visit: 0)]
            var visit = 0
            for routeStop in route.stops {
                switch routeStop.anchor {
                case .cell(let cell):
                    stops.append(Stop(step: routeStop.step, corner: Point(cell)))
                case .room:
                    visit += 1
                    stops.append(stop(routeStop.step, visit: visit))
                }
            }
            stops.append(stop(steps, visit: route.visits.count - 1))

            routes[team] = Route(
                steps: steps,
                points: points,
                stops: stops,
                // A crossover only one path uses draws as plain corridor, so it isn't a crossing.
                crossings: route.crossings.filter { maze.isBridged($0.cell) }.compactMap { crossing in
                    maze.crossover(at: crossing.cell).map {
                        Crossing(
                            x: crossing.cell.x,
                            y: crossing.cell.y,
                            horizontal: crossing.horizontal,
                            onTop: crossing.horizontal == $0.horizontalOnTop
                        )
                    }
                }
            )
        }
    }
}

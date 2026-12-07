import Foundation

struct Cell: Hashable {
    var x: Int
    var y: Int

    func neighbor(_ direction: Direction) -> Cell {
        Cell(x: x + direction.dx, y: y + direction.dy)
    }
}

enum Direction: CaseIterable {
    case up, down, left, right

    var dx: Int {
        switch self {
        case .left: -1
        case .right: 1
        case .up, .down: 0
        }
    }

    var dy: Int {
        switch self {
        case .up: -1
        case .down: 1
        case .left, .right: 0
        }
    }
}

/// A cell where two straight paths cross without joining: one bridges over, the other
/// tunnels under. Marked first, then fulfilled by drawing a path through on each axis.
struct Crossover: Codable, Equatable {
    var x: Int
    var y: Int
    /// Whether the left-to-right path is the bridge. Purely a matter of looks.
    var horizontalOnTop = true

    var cell: Cell { Cell(x: x, y: y) }
}

/// Grid maze content. A carved cell is open floor; connections live on the edges
/// between adjacent cells, and a wall is any edge of a carved cell with no connection.
struct Maze: Equatable {
    let width: Int
    let height: Int
    /// Rooms never overlap each other.
    private(set) var rooms: [Room] = []
    private(set) var crossovers: [Crossover] = []

    private var carved: [Bool]
    /// Connection from each cell to its right-hand neighbour, row-major. The last column is unused.
    private var openRight: [Bool]
    /// Connection from each cell to the neighbour below, row-major. The last row is unused.
    private var openDown: [Bool]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        carved = Array(repeating: false, count: width * height)
        openRight = carved
        openDown = carved
    }

    var isEmpty: Bool { !carved.contains(true) }

    func contains(_ cell: Cell) -> Bool {
        (0..<width).contains(cell.x) && (0..<height).contains(cell.y)
    }

    func isCarved(_ cell: Cell) -> Bool {
        contains(cell) && carved[index(cell)]
    }

    /// Whether two adjacent cells are connected. False for cells that aren't neighbours.
    func isOpen(_ a: Cell, _ b: Cell) -> Bool {
        guard let edge = edge(a, b) else { return false }
        return edge.horizontal ? openRight[edge.index] : openDown[edge.index]
    }

    mutating func carve(_ cell: Cell) {
        guard contains(cell) else { return }
        carved[index(cell)] = true
    }

    /// Carves both cells and opens the edge between them. Ignored unless the cells are neighbours.
    mutating func connect(_ a: Cell, _ b: Cell) {
        guard let edge = edge(a, b) else { return }
        carved[index(a)] = true
        carved[index(b)] = true
        setOpen(true, edge)
    }

    func crossover(at cell: Cell) -> Crossover? {
        crossovers.first { $0.cell == cell }
    }

    /// Whether the crossover at `cell` has a path through on both axes, so it draws as a bridge.
    func isBridged(_ cell: Cell) -> Bool {
        crossover(at: cell) != nil && Direction.allCases.allSatisfy { isOpen(cell, cell.neighbor($0)) }
    }

    /// A crossover needs a cell on every side for its paths to run straight through, so it
    /// can't sit on the border, and it can't sit inside a room.
    func canMarkCrossover(at cell: Cell) -> Bool {
        (1..<width - 1).contains(cell.x) && (1..<height - 1).contains(cell.y) && room(at: cell) == nil
    }

    /// Marks `cell` as a crossover, or flips which path is on top if it already is one.
    @discardableResult
    mutating func toggleCrossover(at cell: Cell) -> Bool {
        if let index = crossovers.firstIndex(where: { $0.cell == cell }) {
            crossovers[index].horizontalOnTop.toggle()
            return true
        }
        guard canMarkCrossover(at: cell) else { return false }
        crossovers.append(Crossover(x: cell.x, y: cell.y))
        return true
    }

    func room(at cell: Cell) -> Room? {
        rooms.first { $0.contains(cell) }
    }

    /// A room fits when it lies inside the grid and overlaps no other room.
    func canAddRoom(_ room: Room) -> Bool {
        room.x >= 0 && room.y >= 0 && room.x + room.width <= width && room.y + room.height <= height
            && !rooms.contains { $0.overlaps(room) }
    }

    /// Carves the room and opens its interior. Paths already under it are absorbed, and
    /// their connections to cells outside remain as doorways.
    @discardableResult
    mutating func addRoom(_ room: Room) -> Bool {
        guard canAddRoom(room) else { return false }
        rooms.append(room)
        crossovers.removeAll { room.contains($0.cell) }
        for cell in room.cells {
            for direction in [Direction.right, .down] where room.contains(cell.neighbor(direction)) {
                connect(cell, cell.neighbor(direction))
            }
            carve(cell)
        }
        return true
    }

    /// Removes the room covering `cell`, filling its cells back in and closing its doorways.
    @discardableResult
    mutating func removeRoom(at cell: Cell) -> Bool {
        guard let index = rooms.firstIndex(where: { $0.contains(cell) }) else { return false }
        let room = rooms.remove(at: index)
        room.cells.forEach { erase($0) }
        return true
    }

    /// Advances the marker of the room covering `cell` to the next one in the cycle.
    @discardableResult
    mutating func cycleMarker(at cell: Cell) -> Bool {
        guard let index = rooms.firstIndex(where: { $0.contains(cell) }) else { return false }
        rooms[index].marker = Room.Marker.next(after: rooms[index].marker)
        return true
    }

    /// Fills the cell back in, closes its connections and removes any crossover mark.
    /// Room cells are left alone; a room is only removed whole, with `removeRoom(at:)`.
    mutating func erase(_ cell: Cell) {
        guard contains(cell), room(at: cell) == nil else { return }
        carved[index(cell)] = false
        crossovers.removeAll { $0.cell == cell }
        for direction in Direction.allCases {
            if let edge = edge(cell, cell.neighbor(direction)) {
                setOpen(false, edge)
            }
        }
    }

    /// Carves a connected corridor from `start` to `end`, one cardinal step at a time.
    mutating func carvePath(from start: Cell, to end: Cell) {
        carve(start)
        var current = start
        for step in Maze.steps(from: start, to: end) {
            connect(current, step)
            current = step
        }
    }

    /// Carves two parallel corridors, one on each side of the grid line running from vertex
    /// `start` to the adjacent vertex `end`. Vertex (x, y) is the top-left corner of cell (x, y).
    ///
    /// Passing the vertex the line came from as `previous` joins each corridor to its earlier
    /// stretch. On a turn the inside corridor pivots on one cell and the outside one takes the
    /// corner cell, so the two stay side by side and never connect to each other.
    mutating func carveDoublePath(from start: Cell, to end: Cell, after previous: Cell? = nil) {
        guard let lanes = Maze.lanes(from: start, to: end), contains(lanes.left), contains(lanes.right) else { return }
        carve(lanes.left)
        carve(lanes.right)
        guard let previous, previous != end, let earlier = Maze.lanes(from: previous, to: start) else { return }
        join(earlier.left, lanes.left, around: lanes.right)
        join(earlier.right, lanes.right, around: lanes.left)
    }

    /// Connects two cells of one corridor across a turn. Diagonal cells are joined through
    /// the corner cell that isn't `pivot`, the other corridor's cell on the inside of the turn.
    private mutating func join(_ a: Cell, _ b: Cell, around pivot: Cell) {
        guard a.x != b.x, a.y != b.y else {
            connect(a, b)
            return
        }
        let corner = Cell(x: a.x, y: b.y) == pivot ? Cell(x: b.x, y: a.y) : Cell(x: a.x, y: b.y)
        connect(a, corner)
        connect(corner, b)
    }

    /// The cells to the left and right of the grid line from one vertex to the next, facing along it.
    private static func lanes(from start: Cell, to end: Cell) -> (left: Cell, right: Cell)? {
        switch (end.x - start.x, end.y - start.y) {
        case (1, 0): (Cell(x: start.x, y: start.y - 1), Cell(x: start.x, y: start.y))
        case (-1, 0): (Cell(x: start.x - 1, y: start.y), Cell(x: start.x - 1, y: start.y - 1))
        case (0, 1): (Cell(x: start.x, y: start.y), Cell(x: start.x - 1, y: start.y))
        case (0, -1): (Cell(x: start.x - 1, y: start.y - 1), Cell(x: start.x, y: start.y - 1))
        default: nil
        }
    }

    /// The cells visited walking from `start` to `end` in cardinal steps, excluding `start`.
    /// A diagonal becomes a staircase that follows the straight line between the two cells.
    static func steps(from start: Cell, to end: Cell) -> [Cell] {
        var steps: [Cell] = []
        var current = start
        while current != end {
            let dx = end.x - current.x
            let dy = end.y - current.y
            if abs(dx) >= abs(dy) {
                current.x += dx.signum()
            } else {
                current.y += dy.signum()
            }
            steps.append(current)
        }
        return steps
    }

    private struct Edge {
        var horizontal: Bool
        var index: Int
    }

    private func index(_ cell: Cell) -> Int {
        cell.y * width + cell.x
    }

    private func edge(_ a: Cell, _ b: Cell) -> Edge? {
        guard contains(a), contains(b) else { return nil }
        switch (b.x - a.x, b.y - a.y) {
        case (1, 0): return Edge(horizontal: true, index: index(a))
        case (-1, 0): return Edge(horizontal: true, index: index(b))
        case (0, 1): return Edge(horizontal: false, index: index(a))
        case (0, -1): return Edge(horizontal: false, index: index(b))
        default: return nil
        }
    }

    private mutating func setOpen(_ isOpen: Bool, _ edge: Edge) {
        if edge.horizontal {
            openRight[edge.index] = isOpen
        } else {
            openDown[edge.index] = isOpen
        }
    }
}

/// Encoded as one string per row ("#" set, "." clear) so saved files stay small and readable.
extension Maze: Codable {
    private enum CodingKeys: String, CodingKey {
        case width, height, cells, right, down, rooms, crossovers
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            width: try container.decode(Int.self, forKey: .width),
            height: try container.decode(Int.self, forKey: .height)
        )
        carved = try flags(in: container, forKey: .cells)
        openRight = try flags(in: container, forKey: .right)
        openDown = try flags(in: container, forKey: .down)
        // Files saved before rooms existed have no rooms key.
        rooms = try container.decodeIfPresent([Room].self, forKey: .rooms) ?? []
        crossovers = try container.decodeIfPresent([Crossover].self, forKey: .crossovers) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        try container.encode(rows(carved), forKey: .cells)
        try container.encode(rows(openRight), forKey: .right)
        try container.encode(rows(openDown), forKey: .down)
        try container.encode(rooms, forKey: .rooms)
        try container.encode(crossovers, forKey: .crossovers)
    }

    private func rows(_ flags: [Bool]) -> [String] {
        (0..<height).map { y in
            String(flags[y * width..<(y + 1) * width].map { $0 ? "#" : "." })
        }
    }

    private func flags(in container: KeyedDecodingContainer<CodingKeys>, forKey key: CodingKeys) throws -> [Bool] {
        let rows = try container.decode([String].self, forKey: key)
        guard rows.count == height, rows.allSatisfy({ $0.count == width }) else {
            throw DecodingError.dataCorruptedError(
                forKey: key, in: container,
                debugDescription: "Expected \(height) rows of \(width) characters."
            )
        }
        return rows.flatMap { $0.map { $0 == "#" } }
    }
}

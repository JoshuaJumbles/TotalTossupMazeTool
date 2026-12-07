import SwiftUI

/// Draws a maze scaled to fit: uncarved cells shaded, carved cells clear, walls on every
/// carved edge that has no connection.
struct MazeCanvas: View {
    let maze: Maze
    var wallThickness: CGFloat = 2
    var showsGrid = true
    /// Draws only the walls, in the foreground colour, with nothing behind them. Uncarved cells
    /// are left as blank as open space. Hides all editor overlays.
    var isPreview = false
    /// Fills behind the maze: shaded uncarved cells, clear floor and the outer border. Off for
    /// export, where everything but the drawing itself stays transparent.
    var showsBackdrop = true
    /// The colour of walls and marker letters. Export pins it to black whatever the appearance.
    var ink = Color.primary
    /// Space kept clear around the grid, so walls on its edge aren't cut in half.
    var inset: CGFloat = 0
    /// Zoom and pan. The maze is redrawn at the zoomed size, so it stays sharp.
    var viewport = Viewport()
    /// Rooms being dragged out, drawn as dashed outlines over the maze.
    var roomPreviews: [Room] = []
    var canPlaceRoomPreview = true
    /// Editor overlays: team colour along each route, stop labels and issue rings. Nil draws the bare maze.
    var analysis: MazeAnalysis?
    var highlightedIssue: MazeIssue?
    /// Draws the mirror axis, or the pivot for a rotation, while symmetry is on.
    var symmetry = Symmetry.off

    var body: some View {
        Canvas { context, size in
            var context = context
            context.translateBy(x: inset, y: inset)
            context.translateBy(x: viewport.offset.x, y: viewport.offset.y)
            let size = viewport.contentSize(in: CGSize(width: size.width - inset * 2, height: size.height - inset * 2))
            let geometry = GridGeometry(columns: maze.width, rows: maze.height, size: size)
            // Walls keep their proportion to the cells on any screen, at any zoom, down to a hairline.
            let wallThickness = max(wallThickness * geometry.cellSize / GridGeometry.referenceCellSize, 0.5)
            var floor = Path()
            var walls = Path()
            for y in 0..<maze.height {
                for x in 0..<maze.width {
                    let cell = Cell(x: x, y: y)
                    guard maze.isCarved(cell) else { continue }
                    let rect = geometry.rect(for: cell)
                    floor.addRect(rect)
                    if let crossover = maze.crossover(at: cell), maze.isBridged(cell) {
                        walls.addPath(BridgeShape(rect: rect, horizontal: crossover.horizontalOnTop).walls)
                        continue
                    }
                    for direction in Direction.allCases where !maze.isOpen(cell, cell.neighbor(direction)) {
                        let (start, end) = Self.side(direction, of: rect)
                        walls.move(to: start)
                        walls.addLine(to: end)
                    }
                }
            }

            if isPreview {
                context.stroke(
                    walls, with: .color(ink),
                    style: StrokeStyle(lineWidth: wallThickness, lineCap: .square)
                )
                return
            }
            if showsBackdrop {
                context.fill(Path(geometry.frame), with: .color(Color(.systemGray5)))
                context.fill(floor, with: .color(Color(.systemBackground)))
            }
            for room in maze.rooms {
                Self.draw(room, in: geometry.rect(for: room), cellSize: geometry.cellSize, ink: ink, context: context)
            }
            for route in analysis?.routes.values.map({ $0 }) ?? [] {
                var tinted = Path()
                route.cells.forEach { tinted.addRect(geometry.rect(for: $0)) }
                for crossing in route.crossings {
                    let rect = geometry.rect(for: crossing.cell)
                    guard let crossover = maze.crossover(at: crossing.cell), maze.isBridged(crossing.cell) else {
                        tinted.addRect(rect)
                        continue
                    }
                    // The bridging route colours the deck; the tunnelling one shows at the mouths.
                    let shape = BridgeShape(rect: rect, horizontal: crossover.horizontalOnTop)
                    tinted.addPath(crossing.horizontal == crossover.horizontalOnTop ? shape.deck : shape.mouths)
                }
                route.rooms.forEach { tinted.addRect(geometry.rect(for: $0)) }
                context.fill(tinted, with: .color(route.team.color.opacity(0.2)))
            }
            if showsGrid {
                var lines = Self.gridLines(geometry)
                // With no backdrop there is no border, so the grid closes its own outer edge.
                if !showsBackdrop {
                    lines.addRect(geometry.frame)
                }
                context.stroke(lines, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
                // Heavier lines mark 2 × 2 blocks, the room a path needs to turn back on itself.
                context.stroke(Self.blockLines(geometry), with: .color(.secondary.opacity(0.6)), lineWidth: 1.5)
            }
            context.stroke(
                walls, with: .color(ink),
                style: StrokeStyle(lineWidth: wallThickness, lineCap: .square)
            )
            if showsBackdrop {
                context.stroke(Path(geometry.frame), with: .color(ink), lineWidth: 1)
                Self.drawCrossoverMarks(maze, geometry: geometry, context: context)
            }

            if let analysis {
                for route in analysis.routes.values {
                    for stop in route.stops {
                        Self.draw(stop, of: route.team, completing: analysis.moveCompleted(at: stop), geometry: geometry, context: context)
                    }
                }
                let ringed = analysis.issues.filter(\.marksCanvas).flatMap(\.cells) + (highlightedIssue?.cells ?? [])
                var rings = Path()
                for cell in ringed {
                    rings.addRoundedRect(in: geometry.rect(for: cell).insetBy(dx: 2, dy: 2), cornerSize: CGSize(width: 4, height: 4))
                }
                context.stroke(rings, with: .color(.orange), lineWidth: 2.5)
            }

            Self.drawGuide(for: symmetry, in: geometry.frame, context: context)

            for roomPreview in roomPreviews {
                let outline = Path(geometry.rect(for: roomPreview))
                let color: Color = canPlaceRoomPreview ? .accentColor : .red
                context.fill(outline, with: .color(color.opacity(0.2)))
                context.stroke(outline, with: .color(color), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
        }
    }

    /// Marks crossover spots that don't yet have both paths through: a solid line along the
    /// axis that will bridge, a dashed one along the axis that will tunnel. Editor only.
    private static func drawCrossoverMarks(_ maze: Maze, geometry: GridGeometry, context: GraphicsContext) {
        var over = Path()
        var under = Path()
        for crossover in maze.crossovers where !maze.isBridged(crossover.cell) {
            let rect = geometry.rect(for: crossover.cell).insetBy(dx: geometry.cellSize * 0.12, dy: geometry.cellSize * 0.12)
            var horizontal = Path()
            horizontal.move(to: CGPoint(x: rect.minX, y: rect.midY))
            horizontal.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            var vertical = Path()
            vertical.move(to: CGPoint(x: rect.midX, y: rect.minY))
            vertical.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            over.addPath(crossover.horizontalOnTop ? horizontal : vertical)
            under.addPath(crossover.horizontalOnTop ? vertical : horizontal)
        }
        let width = max(geometry.cellSize * 0.1, 1.5)
        context.stroke(under, with: .color(.indigo), style: StrokeStyle(lineWidth: width, dash: [width * 1.5, width * 1.5]))
        context.stroke(over, with: .color(.indigo), style: StrokeStyle(lineWidth: width * 1.6, lineCap: .round))
    }

    private static func drawGuide(for symmetry: Symmetry, in frame: CGRect, context: GraphicsContext) {
        var axis = Path()
        switch symmetry {
        case .off:
            return
        case .leftRight:
            axis.move(to: CGPoint(x: frame.midX, y: frame.minY))
            axis.addLine(to: CGPoint(x: frame.midX, y: frame.maxY))
        case .topBottom:
            axis.move(to: CGPoint(x: frame.minX, y: frame.midY))
            axis.addLine(to: CGPoint(x: frame.maxX, y: frame.midY))
        case .rotate:
            // A hollow ring, so a marker label in a room at the centre stays readable.
            let pivot = CGRect(x: frame.midX - 10, y: frame.midY - 10, width: 20, height: 20)
            context.stroke(Path(ellipseIn: pivot), with: .color(.purple), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
        context.stroke(axis, with: .color(.purple), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
    }

    /// Tints the room and, for a marked room, labels it S or E.
    private static func draw(_ room: Room, in rect: CGRect, cellSize: CGFloat, ink: Color, context: GraphicsContext) {
        let (tint, label): (Color, String?) = switch room.marker {
        case .blueStart: (.blue, "S")
        case .redStart: (.red, "S")
        case .end: (.yellow, "E")
        case nil: (.secondary, nil)
        }
        context.fill(Path(rect), with: .color(tint.opacity(room.marker == nil ? 0.12 : 0.3)))
        guard let label else { return }
        let fontSize = min(min(rect.width, rect.height) * 0.7, cellSize * 1.5)
        context.draw(
            Text(label).font(.system(size: fontSize, weight: .bold)).foregroundStyle(ink),
            at: CGPoint(x: rect.midX, y: rect.midY)
        )
    }

    /// Labels a stop with its step number in the team colour. A stop that completes a move
    /// gets a filled badge holding the move number instead.
    private static func draw(
        _ stop: Route.Stop, of team: Team, completing move: Int?,
        geometry: GridGeometry, context: GraphicsContext
    ) {
        let rect = switch stop.anchor {
        case .cell(let cell): geometry.rect(for: cell)
        case .room(let room): geometry.rect(for: room)
        }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let fontSize = geometry.cellSize * 0.55
        if let move {
            let radius = geometry.cellSize * 0.42
            let badge = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: badge), with: .color(team.color))
            context.draw(
                Text("\(move)").font(.system(size: fontSize, weight: .bold)).foregroundStyle(.white),
                at: center
            )
        } else {
            context.draw(
                Text("\(stop.step)").font(.system(size: fontSize, weight: .semibold)).foregroundStyle(team.color),
                at: center
            )
        }
    }

    private static func side(_ direction: Direction, of rect: CGRect) -> (CGPoint, CGPoint) {
        switch direction {
        case .up: (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY))
        case .down: (CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY))
        case .left: (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY))
        case .right: (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY))
        }
    }

    private static func gridLines(_ geometry: GridGeometry) -> Path {
        lines(atColumns: Array(1..<max(geometry.columns, 1)), rows: Array(1..<max(geometry.rows, 1)), geometry)
    }

    private static func blockLines(_ geometry: GridGeometry) -> Path {
        lines(
            atColumns: GridGeometry.blockLines(count: geometry.columns),
            rows: GridGeometry.blockLines(count: geometry.rows),
            geometry
        )
    }

    /// Full-length lines along the given column and row boundaries.
    private static func lines(atColumns columns: [Int], rows: [Int], _ geometry: GridGeometry) -> Path {
        var lines = Path()
        let frame = geometry.frame
        for column in columns {
            let x = frame.minX + CGFloat(column) * geometry.cellSize
            lines.move(to: CGPoint(x: x, y: frame.minY))
            lines.addLine(to: CGPoint(x: x, y: frame.maxY))
        }
        for row in rows {
            let y = frame.minY + CGFloat(row) * geometry.cellSize
            lines.move(to: CGPoint(x: frame.minX, y: y))
            lines.addLine(to: CGPoint(x: frame.maxX, y: y))
        }
        return lines
    }
}

/// The outlines of a fulfilled crossover cell. The bridging path's two walls bow inward like
/// a waist, leaving a sliver at each end of the other axis where the tunnelling path shows.
private struct BridgeShape {
    /// The bridge's two bowed walls.
    let walls: Path
    /// The bridge's floor, between its walls.
    let deck: Path
    /// The two slivers of the tunnelling path, outside the bridge's walls.
    let mouths: Path

    init(rect: CGRect, horizontal: Bool) {
        // A quadratic curve reaches half its control point's offset, so the waist narrows the
        // bridge by an eighth of the cell on each side.
        let bow = rect.width * 0.25
        let topLeft = CGPoint(x: rect.minX, y: rect.minY)
        let bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        let topRight = CGPoint(x: rect.maxX, y: rect.minY)
        let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY)
        // Each wall runs from `start` to `end`, pulled towards `control`.
        let first: (start: CGPoint, end: CGPoint, control: CGPoint)
        let second: (start: CGPoint, end: CGPoint, control: CGPoint)
        if horizontal {
            first = (topLeft, topRight, CGPoint(x: rect.midX, y: rect.minY + bow))
            second = (bottomLeft, bottomRight, CGPoint(x: rect.midX, y: rect.maxY - bow))
        } else {
            first = (topLeft, bottomLeft, CGPoint(x: rect.minX + bow, y: rect.midY))
            second = (topRight, bottomRight, CGPoint(x: rect.maxX - bow, y: rect.midY))
        }

        var walls = Path()
        var mouths = Path()
        for wall in [first, second] {
            walls.move(to: wall.start)
            walls.addQuadCurve(to: wall.end, control: wall.control)
            mouths.move(to: wall.start)
            mouths.addLine(to: wall.end)
            mouths.addQuadCurve(to: wall.start, control: wall.control)
            mouths.closeSubpath()
        }
        var deck = Path()
        deck.move(to: first.start)
        deck.addQuadCurve(to: first.end, control: first.control)
        deck.addLine(to: second.end)
        deck.addQuadCurve(to: second.start, control: second.control)
        deck.closeSubpath()

        self.walls = walls
        self.deck = deck
        self.mouths = mouths
    }
}

#Preview {
    var maze = Maze(width: 8, height: 12)
    maze.carvePath(from: Cell(x: 1, y: 1), to: Cell(x: 6, y: 1))
    maze.carvePath(from: Cell(x: 6, y: 1), to: Cell(x: 6, y: 9))
    return MazeCanvas(maze: maze)
        .padding()
}

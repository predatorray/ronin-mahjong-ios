import QuartzCore
import SwiftUI
import UIKit

/// The bare table. Apart from the tiles, so that the scoreboard can lie between the two.
struct TableMatView: UIViewRepresentable {
    var camera: TableCamera

    func makeUIView(context: Context) -> TableMatUIView { TableMatUIView() }

    func updateUIView(_ view: TableMatUIView, context: Context) { view.show(camera) }
}

final class TableMatUIView: UIView {
    private let mat = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        mat.anchorPoint = .zero
        mat.bounds = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        mat.contents = Art.uiImage("table_mat").cgImage
        mat.minificationFilter = .trilinear
        layer.addSublayer(mat)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ camera: TableCamera) {
        let e = TableScene.edge
        let step = e * 2 / 1024
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mat.transform = camera.transform(origin: Vector(-e, e), right: Vector(step, 0), down: Vector(0, -step))
        CATransaction.commit()
    }
}

/// Draws the tiles on the table. Every visible side of a tile is a layer with its own perspective
/// transform; Core Animation does the rest on the GPU.
struct TableLayersView: UIViewRepresentable {
    var scene: TableScene
    var camera: TableCamera
    var style: AppSettings.TileStyle

    func makeUIView(context: Context) -> TableUIView { TableUIView() }

    func updateUIView(_ view: TableUIView, context: Context) {
        view.show(scene, camera: camera, style: style)
    }
}

final class TableUIView: UIView {
    private let shadows = CALayer()
    private let tiles = CALayer()
    private var pieces: [Int: PieceLayer] = [:]
    private var camera: TableCamera?
    private var style = AppSettings.TileStyle.ivory

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for l in [shadows, tiles] { layer.addSublayer(l) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ scene: TableScene, camera: TableCamera, style: AppSettings.TileStyle) {
        let first = self.camera == nil
        let moved = camera != self.camera || style != self.style
        self.camera = camera
        self.style = style

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var gone = pieces
        let eye = camera.position
        // what is further away is drawn first
        let ordered = scene.pieces.sorted { distance($0.pose.center, eye) > distance($1.pose.center, eye) }
        for (order, piece) in ordered.enumerated() {
            let old = gone.removeValue(forKey: piece.id)
            let layer = old ?? PieceLayer()
            if old == nil {
                pieces[piece.id] = layer
                shadows.addSublayer(layer.shadow)
                tiles.addSublayer(layer.body)
            }
            let previous = layer.piece
            layer.body.zPosition = CGFloat(order)
            if moved || previous != piece { layer.update(piece, camera: camera, style: style) }
            // a tile that was in a hand a moment ago, or comes from a hand nobody sees
            if let from = piece.from, !first, previous?.from == nil { layer.drop(from: from, camera: camera, at: piece.pose.center) }
        }
        for (id, layer) in gone {
            layer.body.removeFromSuperlayer()
            layer.shadow.removeFromSuperlayer()
            pieces[id] = nil
        }
        CATransaction.commit()
    }

    private func distance(_ a: Vector, _ b: Vector) -> CGFloat {
        let d = a - b
        return d.dot(d)
    }
}

/// The layers of one tile or riichi stick.
@MainActor
private final class PieceLayer {
    /// Texture sizes in points; the transforms bring them to size.
    private static let face = CGSize(width: 60, height: 80)
    private static let edge = CGSize(width: 64, height: 48)

    let body = CALayer()
    let shadow = CALayer()
    private(set) var piece: TableScene.Piece?

    init() {
        shadow.anchorPoint = .zero
        shadow.bounds = CGRect(x: 0, y: 0, width: 92, height: 112)
    }

    func update(_ piece: TableScene.Piece, camera: TableCamera, style: AppSettings.TileStyle) {
        self.piece = piece
        body.sublayers?.forEach { $0.removeFromSuperlayer() }
        switch piece.kind {
        case .stick: addStick(piece.pose, camera)
        case .tile(let id, let gold): addTile(piece, id: id, gold: gold, camera, style)
        }
    }

    private func addStick(_ pose: TilePose, _ camera: TableCamera) {
        shadow.contents = nil
        let size = CGSize(width: 4.4, height: 0.3)
        let stick = side(Art.uiImage("table_stick"), CGSize(width: 176, height: 12))
        stick.transform = camera.transform(
            origin: pose.center - pose.right * (size.width / 2) + pose.up * (size.height / 2),
            right: pose.right * (size.width / 176), down: -pose.up * (size.height / 12))
        body.addSublayer(stick)
    }

    private func addTile(_ piece: TableScene.Piece, id: Int?, gold: Bool, _ camera: TableCamera, _ style: AppSettings.TileStyle) {
        let pose = piece.pose
        let w: CGFloat = 1, h = TilePose.height, d = TilePose.depth
        let r = pose.right, u = pose.up, n = pose.out
        let eye = camera.position
        func sees(_ normal: Vector, _ half: CGFloat) -> Bool { (eye - (pose.center + normal * half)).dot(normal) > 0 }

        let edge = Art.uiImage("tile_edge_\(style.rawValue)")
        // corner of the side (as printed), its two directions, its size and how much light it gets
        let sides: [(normal: Vector, half: CGFloat, origin: Vector, right: Vector, down: Vector, width: CGFloat)] = [
            (-u, h / 2, -r * (w / 2) - u * (h / 2) + n * (d / 2), r, -n, w),
            (u, h / 2, r * (w / 2) + u * (h / 2) + n * (d / 2), -r, -n, w),
            (r, w / 2, r * (w / 2) - u * (h / 2) + n * (d / 2), u, -n, h),
            (-r, w / 2, -r * (w / 2) + u * (h / 2) + n * (d / 2), -u, -n, h),
        ]
        for s in sides where sees(s.normal, s.half) {
            let layer = side(edge, PieceLayer.edge)
            layer.transform = camera.transform(
                origin: pose.center + s.origin, right: s.right * (s.width / PieceLayer.edge.width), down: s.down * (d / PieceLayer.edge.height))
            // sides that face left or right are a little darker, tops of standing tiles brighter
            let shade = CALayer()
            shade.frame = layer.bounds
            shade.backgroundColor = UIColor(white: 0.1, alpha: s.normal.z > 0.5 ? 0 : abs(s.normal.x) > 0.5 ? 0.2 : 0.07).cgColor
            layer.addSublayer(shade)
            body.addSublayer(layer)
        }
        let front = sees(n, d / 2)
        let face: UIImage
        if front, let id { face = Art.uiImage(Tile.art(id, gold: gold, style: style)) } else { face = Art.uiImage("tile_back") }
        let layer = side(face, PieceLayer.face)
        // fills the notches that the round corners leave towards the sides
        layer.backgroundColor = (front ? (style == .ivory ? UIColor(red: 0.93, green: 0.89, blue: 0.82, alpha: 1) : UIColor(white: 0.2, alpha: 1)) : UIColor(red: 0.84, green: 0.22, blue: 0.43, alpha: 1)).cgColor
        layer.cornerRadius = 3
        let across = front ? r : -r
        layer.transform = camera.transform(
            origin: pose.center - across * (w / 2) + u * (h / 2) + (front ? n : -n) * (d / 2),
            right: across * (w / PieceLayer.face.width), down: -u * (h / PieceLayer.face.height))
        if piece.fresh {
            let glow = CALayer()
            glow.frame = layer.bounds
            glow.cornerRadius = 7
            glow.borderWidth = 6
            glow.borderColor = UIColor(red: 1, green: 0.42, blue: 0.62, alpha: 1).cgColor
            layer.addSublayer(glow)
        }
        body.addSublayer(layer)

        // a soft shadow on the mat, a little larger than what the tile covers
        shadow.contents = Art.uiImage("tile_shadow").cgImage
        let flat = abs(n.z) > 0.5
        let ground = Vector(pose.center.x + 0.06, pose.center.y - 0.1)
        let across2 = r, along = flat ? u : -n
        let long = flat ? h : d
        // the texture has a margin of 16 points around a body of 60 x 80
        shadow.transform = camera.transform(
            origin: ground - across2 * (46.0 / 60 * w) + along * (56.0 / 80 * long),
            right: across2 * (w / 60), down: -along * (long / 80))
    }

    private func side(_ image: UIImage, _ size: CGSize) -> CALayer {
        let layer = CALayer()
        layer.anchorPoint = .zero
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.contents = image.cgImage
        layer.minificationFilter = .trilinear
        layer.allowsEdgeAntialiasing = true
        return layer
    }

    /// Fly from the player to the place where the tile lies now.
    func drop(from player: Int, camera: TableCamera, at target: Vector) {
        let start = camera.project(Vector(0, -TableScene.rack).turned(player))
        let end = camera.project(target)
        let fly = CABasicAnimation(keyPath: "transform.translation")
        fly.fromValue = CGSize(width: start.x - end.x, height: start.y - end.y)
        fly.toValue = CGSize.zero
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.2
        fade.toValue = 1
        for animation in [fly, fade] {
            animation.duration = 0.2
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            body.add(animation, forKey: animation.keyPath)
        }
        let late = CABasicAnimation(keyPath: "opacity")
        late.fromValue = 0
        late.toValue = 0
        late.duration = 0.18
        shadow.add(late, forKey: "opacity")
    }
}

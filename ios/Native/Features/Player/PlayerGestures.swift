import SwiftUI
import UIKit

/// Receives touches outside the on-screen controls. UIKit arbitrates tap, swipe and pinch.
@MainActor
struct PlayerGestures: UIViewRepresentable {
    let model: PlayerModel

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeUIView(context: Context) -> UIView {
        let surface = UIView()
        let input = context.coordinator
        let single = UITapGestureRecognizer(target: input, action: #selector(Coordinator.tap(_:)))
        let double = UITapGestureRecognizer(target: input, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        let pan = UIPanGestureRecognizer(target: input, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: input, action: #selector(Coordinator.pinch(_:)))
        let hover = UIHoverGestureRecognizer(target: input, action: #selector(Coordinator.hover(_:)))
        let recognizers: [UIGestureRecognizer] = [single, double, pan, pinch, hover]
        recognizers.forEach(surface.addGestureRecognizer)
        return surface
    }

    func updateUIView(_ view: UIView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject {
        let model: PlayerModel
        private enum Gesture { case idle, close, seek, zap, level(Int32) }
        private var gesture: Gesture = .idle
        private var initialTime: Double = 0
        private var initialLevel: Float = 0
        private var session: UInt32 = 0

        init(_ model: PlayerModel) { self.model = model }

        @objc func tap(_ recognizer: UITapGestureRecognizer) {
            model.action(model.state.failed && model.state.panel == 0 ? SB_PLAYER_RETRY : SB_PLAYER_CONTROLS)
        }

        @objc func doubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let x = recognizer.location(in: view).x / max(1, view.bounds.width)
            if model.state.panel != 0 || model.state.live || model.state.locked || !model.state.playing || (0.35...0.65).contains(x) {
                tap(recognizer)
            } else {
                model.action(SB_PLAYER_JUMP, x < 0.35 ? -1 : 1)
            }
        }

        @objc func pan(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let bounds = view.bounds
            let travel = recognizer.translation(in: view)
            let current = model.state
            switch recognizer.state {
            case .began:
                gesture = .idle
                session = current.session
                guard !current.locked, current.panel == 0 else { return }
                let x = (recognizer.location(in: view).x - travel.x) / max(1, bounds.width)
                if abs(travel.x) > abs(travel.y) {
                    if current.channels && current.playing { gesture = .zap }
                    else if !current.live && current.playing && current.duration > 0 {
                        initialTime = sb_player_state().time
                        gesture = .seek
                        model.scrub(0, at: initialTime)
                    }
                } else if travel.y > 0 && (!current.playing || (0.25...0.75).contains(x)) {
                    gesture = .close
                } else if current.playing && (x < 0.25 || x > 0.75) {
                    let kind: Int32 = x < 0.5 ? 2 : 3
                    initialLevel = sb_player_level(kind)
                    gesture = .level(kind)
                }
            case .changed:
                guard session == current.session else { return }
                switch gesture {
                case .seek: model.scrub(1, at: seekTime(travel.x, width: bounds.width))
                case .level(let kind):
                    let change = Float(travel.y / max(1, bounds.height * 0.6))
                    sb_player_set_level(session, kind, initialLevel - change)
                    model.refresh()
                default: break
                }
            case .ended:
                defer { gesture = .idle }
                guard session == current.session else { return }
                let velocity = recognizer.velocity(in: view)
                switch gesture {
                case .close where travel.y > bounds.height * 0.15 && travel.y + velocity.y * 0.18 > bounds.height * 0.32:
                    model.action(SB_PLAYER_BACK)
                case .zap where abs(travel.x) > bounds.width * 0.12 || abs(velocity.x) > 700:
                    model.action(SB_PLAYER_ZAP, travel.x < 0 ? 1 : -1)
                case .seek: model.scrub(2, at: seekTime(travel.x, width: bounds.width))
                default: break
                }
            case .cancelled, .failed:
                if session == current.session, case .seek = gesture { model.scrub(3, at: initialTime) }
                gesture = .idle
            default: break
            }
        }

        @objc func pinch(_ recognizer: UIPinchGestureRecognizer) {
            if recognizer.state == .began { session = model.state.session }
            guard session == model.state.session else { return }
            let scale = Float(recognizer.scale)
            switch recognizer.state {
            case .began, .changed: sb_player_pinch(session, 0, scale)
            case .ended: sb_player_pinch(session, 1, scale)
            case .cancelled, .failed: sb_player_pinch(session, 2, 1)
            default: break
            }
        }

        @objc func hover(_ recognizer: UIHoverGestureRecognizer) {
            if recognizer.state == .began || recognizer.state == .changed {
                sb_player_hover(model.state.session)
                model.refresh()
            }
        }

        private func seekTime(_ x: CGFloat, width: CGFloat) -> Double {
            initialTime + Double(x / max(1, width)) * min(600, model.state.duration)
        }
    }
}

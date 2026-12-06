// Based on Apple's visionOS Foveated Streaming App template.

import SwiftUI
import RealityKit
import AVKit

struct ImmersiveView: View {
    @Environment(AppModel.self) var appModel
    @AppStorage("faceCapture") private var faceCapture = true

    var body: some View {
        RealityView { content, attachments in
            // The Persona camera views the user from the view marked with cameraAnchor. Holding it 1 m in front of
            // the face keeps the Persona face-on for the desktop tracker however the head turns.
            if let anchorView = attachments.entity(for: "persona_camera") {
                let head = AnchorEntity(.head)
                anchorView.position = [0, 0, -1]
                head.addChild(anchorView)
                content.add(head)
            }
        } attachments: {
            Attachment(id: "persona_camera") {
                Text("").cameraAnchor(isActive: faceCapture)
            }
        }
        .onAppear {
            appModel.immersiveSpaceState = .open
            if faceCapture {
                PersonaCamera.shared.start()
            }
        }
        .onDisappear {
            appModel.immersiveSpaceState = .closed
            PersonaCamera.shared.stop()
        }
    }
}

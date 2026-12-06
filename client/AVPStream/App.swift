// Based on Apple's visionOS Foveated Streaming App template.

import SwiftUI
import FoveatedStreaming

@main
struct AVPStreamApp: App {
    @State private var appModel = AppModel()
    @State private var receiverModel = ReceiverModel()
    @State private var controllerInput = ControllerInputChannel()
    @State private var session: FoveatedStreamingSession = FoveatedStreamingSession()

    var body: some Scene {
        WindowGroup {
            visionOSContentView(session: session)
                .environment(appModel)
                .environment(receiverModel)
                .environment(controllerInput)
                .task {
                    session.requestedInputCapabilities = [.accessoryTracking]
                    controllerInput.start(session: session)
                }
        }
        .defaultSize(width: 480, height: 640)

        ImmersiveSpace(foveatedStreaming: session) {
            ImmersiveView()
                .environment(appModel)
        }
        .immersionStyle(selection: .constant(.progressive), in: .progressive)
    }
}

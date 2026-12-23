import SwiftUI
import FoundationModels

struct PlaygroundHomeView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("AFM", destination: AFMPlaygroundView())
                NavigationLink("AFM Tool Calling", destination: AFMToolCallingPlaygroundView())
                NavigationLink("AFM Follow-up", destination: AFMFollowupPlaygroundView())
                NavigationLink("Fish Audio", destination: FishAudioPlaygroundView())
                NavigationLink("System Voice", destination: SystemVoicePlaygroundView())
            }
            .navigationTitle("Playground")
        }
    }
}

#Preview {
    PlaygroundHomeView()
}

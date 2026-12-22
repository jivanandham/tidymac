import SwiftUI

struct DockerView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var includeVolumes = false
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Docker", subtitle: "Images, containers and build cache") {
                RefreshButton(isLoading: viewModel.docker.isLoading, label: "Check Docker again") { viewModel.loadDocker() }
            }
            Divider()
            LoadableContent(state: viewModel.docker, loading: "Asking Docker…", retry: viewModel.loadDocker) { docker in
                if !docker.installed {
                    EmptyState(title: "Docker isn't installed", icon: "shippingbox", message: "There is nothing to clean here.")
                } else if !docker.running {
                    EmptyState(title: "Docker isn't running", icon: "power", message: "Start Docker to see what it stores.") {
                        Button("Check again") { viewModel.loadDocker() }
                    }
                } else {
                    usage(docker)
                }
            }
        }
        .onAppear { if viewModel.docker.isIdle { viewModel.loadDocker() } }
    }

    private func usage(_ docker: DockerResult) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(docker.totalSizeFormatted) used by Docker").font(.title3).fontWeight(.semibold)
                    ForEach(docker.parts) { part in
                        HStack(spacing: 10) {
                            Image(systemName: part.icon).foregroundStyle(.secondary).frame(width: 22).accessibilityHidden(true)
                            Text(part.name)
                            if let count = part.count {
                                Text("\(count)").foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer()
                            Text(formatBytes(part.size)).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Clean Docker").font(.headline)
                    Text("Removes stopped containers, untagged images and the build cache. Running containers and tagged images stay. Docker deletes these itself, so this can't be undone.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle(isOn: $includeVolumes) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Also delete unused volumes")
                            Text("Volumes hold data such as databases. It is lost for good.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    Button("Clean Docker…") { confirm = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.activity != nil)
                }
                .card()
            }
            .padding(20)
        }
        .confirmationDialog(includeVolumes ? "Clean Docker and delete unused volumes?" : "Clean Docker?", isPresented: $confirm) {
            Button(includeVolumes ? "Clean and delete volumes" : "Clean Docker", role: .destructive) {
                viewModel.pruneDocker(includeVolumes: includeVolumes)
                includeVolumes = false
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(includeVolumes
                ? "Data in volumes that no container uses is deleted for good. This can't be undone."
                : "About \(docker.reclaimableFormatted) can be freed. Volumes stay. This can't be undone.")
        }
    }
}

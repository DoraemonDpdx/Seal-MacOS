import SealKit
import SwiftUI

struct CommandsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: CommandTemplate.ID?
    @State private var links = ""

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Commands", subtitle: "Your own yt-dlp option sets") {
                Button("New Template") {
                    let template = CommandTemplate(name: "New Template", text: "")
                    model.templates.append(template)
                    selected = template.id
                }
                .buttonStyle(.pill)
            }
            HStack(alignment: .top, spacing: 12) {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(model.templates) { template in
                            Button { selected = template.id } label: {
                                Text(template.name).lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10).frame(height: 30)
                                    .background(.primary.opacity(selected == template.id ? 0.12 : 0), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(width: 180)
                .card(padding: 8)

                if let template = model.templates.first(where: { $0.id == selected }) {
                    editor(template)
                } else {
                    EmptyState(title: "No Template Selected", symbol: "terminal", message: "Make one to run your own options.")
                }
            }
            .padding(20)
        }
        .onAppear { selected = selected ?? model.templates.first?.id }
    }

    private func editor(_ template: CommandTemplate) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                GlassField(prompt: "Name", text: Binding(
                    get: { template.name }, set: { value in update(template.id) { $0.name = value } }))
                GlassIconButton("Delete Template", "trash") {
                    model.templates.removeAll { $0.id == template.id }
                    selected = model.templates.first?.id
                }
            }
            TextEditor(text: Binding(
                get: { template.text }, set: { value in update(template.id) { $0.text = value } }))
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.primary.opacity(0.06), in: .rect(cornerRadius: 10))
                .frame(minHeight: 160)
            Text("One option per line. A template can run any command through --exec, so only paste ones you trust.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                GlassField(prompt: "Links to run it on", text: $links, symbol: "link")
                Button("Run") {
                    model.enqueue([DownloadTask(url: links, kind: .command(template), options: model.options)])
                    links = ""
                }
                .buttonStyle(.pillProminent)
                .disabled(Links.extract(from: links).isEmpty)
            }
        }
        .card()
    }

    private func update(_ id: CommandTemplate.ID, _ change: (inout CommandTemplate) -> Void) {
        guard let i = model.templates.firstIndex(where: { $0.id == id }) else { return }
        change(&model.templates[i])
    }
}

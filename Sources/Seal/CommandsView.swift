import SealKit
import SwiftUI

struct CommandsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: CommandTemplate.ID?
    @State private var links = ""

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(model.templates, selection: $selected) { Text($0.name).tag($0.id) }
                Divider()
                HStack {
                    Button("Add", systemImage: "plus") {
                        let template = CommandTemplate(name: "New Template", text: "")
                        model.templates.append(template)
                        selected = template.id
                    }
                    Button("Delete", systemImage: "minus") {
                        model.templates.removeAll { $0.id == selected }
                        selected = model.templates.first?.id
                    }
                    .disabled(selected == nil)
                    Spacer()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .padding(8)
            }
            .frame(minWidth: 150, idealWidth: 180, maxWidth: 260)

            if let index = model.templates.firstIndex(where: { $0.id == selected }) {
                editor(index)
            } else {
                ContentUnavailableView("Select a Template", systemImage: "terminal")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { selected = selected ?? model.templates.first?.id }
    }

    private func editor(_ index: Int) -> some View {
        @Bindable var model = model
        let template = model.templates[index]
        return Form {
            TextField("Name", text: Binding(
                get: { template.name }, set: { value in update(template.id) { $0.name = value } }))
            VStack(alignment: .leading) {
                Text("yt-dlp options, one per line")
                TextEditor(text: Binding(
                    get: { template.text }, set: { value in update(template.id) { $0.text = value } }))
                    .font(.body.monospaced())
                    .frame(minHeight: 140)
                Text("A template can run any command through --exec. Only paste templates you trust.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Links", text: $links, axis: .vertical).lineLimit(2...4)
            HStack {
                Spacer()
                Button("Run") {
                    model.enqueue([DownloadTask(url: links, kind: .command(template), options: model.options)])
                    links = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(Links.extract(from: links).isEmpty)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 340, maxWidth: .infinity)
    }

    private func update(_ id: CommandTemplate.ID, _ change: (inout CommandTemplate) -> Void) {
        guard let i = model.templates.firstIndex(where: { $0.id == id }) else { return }
        change(&model.templates[i])
    }
}

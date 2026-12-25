import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var installer: Installer
    @EnvironmentObject var book: Notebook
    @AppStorage("remember") var remember = false
    @AppStorage("autoplay") var autoplay = false
    @State private var importing = false
    @State private var deleting = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("TranslateGemma 4B",systemImage:"cpu").font(.headline)
                    Text("Q4_K_M  ·  2.49 GB  ·  中 / 英 / 印尼语").font(.subheadline)
                    if installer.installed {
                        Label("模型已安装，翻译无需联网",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                        Button("移除模型",role:.destructive) { deleting = true }
                    } else if installer.work != nil {
                        ProgressView(value:installer.fraction)
                        Text(installer.fraction >= 1 ? "正在校验文件…" : "准备中或下载中 · \(Int(installer.fraction * 100))%")
                        Button("取消安装",role:.cancel) { installer.work?.cancel() }
                    } else {
                        Text("建议连接 Wi-Fi，预留 6 GB 空间。下载期间保持 App 在前台，网络中断后需重新开始。也可以从电脑传入指定版本的模型。")
                        Button("下载并安装模型") { installer.install() }
                        Button("从「文件」导入 GGUF") { importing = true }
                    }
                    if !installer.message.isEmpty { Text(installer.message).font(.callout) }
                } header: { Text("设备上的 AI") } footer: {
                    Text("根据关闭其他 App 后的实际运行情况判断内存是否足够。文件大小不代表运行内存。")
                }
                Section("偏好") {
                    Toggle("自动朗读译文",isOn:$autoplay)
                    Toggle("在本机保留最近 80 条翻译",isOn:$remember)
                    if !book.recent.isEmpty {
                        Button("清空翻译历史",role:.destructive) { book.recent = [] }
                    }
                }
                Section("使用提示") {
                    Text("语音输入只使用系统离线听写，语言支持取决于设备。照片请先保存在本机，识字后可手动修正。")
                    Text("生僻词和地名可能误译。可在随身本中保存指定译法。请复核金额、单位、否定词和操作指令。")
                }
                Section("来源与许可") {
                    Link("Google · Gemma 使用条款",destination:URL(string:"https://ai.google.dev/gemma/terms")!)
                    Link("第三方量化模型 · mradermacher",destination:URL(string:"https://huggingface.co/mradermacher/translategemma-4b-it-GGUF")!)
                    Link("llama.cpp · MIT",destination:URL(string:"https://github.com/ggml-org/llama.cpp/blob/b13709/LICENSE")!)
                    Text("点击下载会请求 Hugging Face 上的模型文件，请先阅读并遵守模型条款。翻译内容不会随下载请求发送。").font(.footnote)
                }
            }
            .navigationTitle("离线设置")
            .fileImporter(isPresented:$importing,allowedContentTypes:[.data]) { response in
                switch response {
                case .success(let url): installer.install(url)
                case .failure(let error): installer.message = error.localizedDescription
                }
            }
            .confirmationDialog("删除后需重新安装才能翻译",isPresented:$deleting) {
                Button("移除 2.49 GB 模型",role:.destructive) { Task { await installer.remove() } }
            }
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var book: Notebook
    var pair: Pair
    let choose: (Entry) -> Void
    @State private var section = 0
    @State private var query = ""
    @State private var edit: Entry?
    var rows: [Entry] {
        let all = section == 0 ? book.saved : (section == 1 ? book.words : book.recent)
        return all.filter { query.isEmpty || $0.original.localizedCaseInsensitiveContains(query) || $0.result.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        NavigationStack {
            List {
                Picker("分类",selection:$section) {
                    Text("收藏").tag(0)
                    Text("我的词库").tag(1)
                    Text("历史").tag(2)
                }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                if rows.isEmpty {
                    ContentUnavailableView("暂无记录",systemImage:"book",description:Text(section == 1 ? "点右上角加号，自定义生词或整句的译法。" : (section == 0 ? "点译文旁边的星标保存常用句。" : "可在离线设置中开启历史记录。")))
                }
                ForEach(rows) { entry in
                    Button { if section == 1 { edit = entry } else { choose(entry) } } label: {
                        VStack(alignment:.leading,spacing:7) {
                            Text(entry.pair.title).font(.caption).foregroundStyle(.secondary)
                            Text(entry.original).foregroundStyle(.primary).lineLimit(3)
                            Text(entry.result).lineLimit(4)
                        }.padding(.vertical,4)
                    }.swipeActions {
                        Button("删除",role:.destructive) {
                            if section == 0 { book.saved.removeAll { $0.id == entry.id } }
                            if section == 1 { book.words.removeAll { $0.id == entry.id } }
                            if section == 2 { book.recent.removeAll { $0.id == entry.id } }
                        }
                    }
                }
            }.navigationTitle("随身本").searchable(text:$query,prompt:"搜索原文或译文")
                .toolbar { Button { section = 1; edit = Entry(pair:pair,original:"",result:"") } label: { Label("添加词条",systemImage:"plus") } }
                .sheet(item:$edit) { TermEditor(entry:$0) }
        }
    }
}

struct TermEditor: View {
    @EnvironmentObject var book: Notebook
    @Environment(\.dismiss) var dismiss
    @State var entry: Entry
    @State var both = false
    var body: some View {
        NavigationStack {
            Form {
                Picker("方向",selection:$entry.pair) {
                    ForEach(Pair.all) { pair in Text(pair.title).tag(pair) }
                }
                TextField("原词或原句",text:$entry.original,axis:.vertical)
                TextField("指定译法",text:$entry.result,axis:.vertical)
                Toggle("同时保存反向词条",isOn:$both)
                Text("同方向同原文会覆盖已有译法。句内优先匹配较长词条。如模型改变占位符，会自动重译并提醒核对。").font(.footnote)
            }.navigationTitle("自定义译法").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("保存") {
                            book.words.removeAll { $0.id == entry.id }
                            let word = Entry(pair:entry.pair,original:entry.original.clean,result:entry.result.clean)
                            book.put(word)
                            if both { book.put(Entry(pair:word.pair.reverse,original:word.result,result:word.original)) }
                            dismiss()
                        }.disabled(entry.original.clean.isEmpty || entry.result.clean.isEmpty)
                    }
                }
        }
    }
}

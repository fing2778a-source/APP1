import SwiftUI
import PhotosUI

@main
struct YibanApp: App {
    @StateObject private var book = Notebook()
    @StateObject private var installer = Installer()
    @StateObject private var audio = Audio()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Home()
                .environmentObject(book).environmentObject(installer).environmentObject(audio)
                .tint(Color(red:0.08,green:0.54,blue:0.43))
                .onChange(of: phase) { _, newPhase in
                    if newPhase == .background {
                        audio.stop()
                        Task { await Translator.shared.unload() }
                    }
                }
        }
    }
}

struct Home: View {
    @EnvironmentObject var book: Notebook
    @EnvironmentObject var installer: Installer
    @EnvironmentObject var audio: Audio
    @Environment(\.scenePhase) var phase
    @AppStorage("remember") var remember = false
    @AppStorage("autoplay") var autoplay = false
    @AppStorage("pair") var code = "zh-Hans_id"
    @State var page = 0
    @State var text = ""
    @State var result = ""
    @State var note = ""
    @State var task: Task<Void,Never>?
    @State var generation = UUID()
    @State var preview = false
    @State var photo: PhotosPickerItem?
    @State var edit: Entry?
    @FocusState var focus: Bool
    var pair: Pair { Pair.all.first { $0.id == code } ?? Pair(from:.zh,to:.idn) }
    var current: Entry { Entry(pair:pair,original:text.clean,result:result) }
    var favorite: Bool { book.saved.contains { $0.pair == pair && $0.original == text.clean && $0.result == result } }
    var suggestion: Lang? {
        guard text.count >= 3, let detected = Engine.detect(text), detected != pair.from else { return nil }
        return detected
    }
    var body: some View {
        TabView(selection:$page) {
            NavigationStack {
                ScrollView {
                    VStack(spacing:16) {
                        if !installer.installed {
                            Button { page = 2 } label: {
                                Label(installer.work == nil ? "首次使用 · 安装离线模型 2.49 GB" : "正在安装模型，查看进度", systemImage:"arrow.down.circle")
                                    .font(.subheadline.bold()).frame(maxWidth:.infinity).padding(12)
                                    .background(Color.accentColor.opacity(0.1),in:RoundedRectangle(cornerRadius:16))
                            }
                        }
                        HStack {
                            languagePicker(true)
                            Button { reverse() } label: {
                                Image(systemName:"arrow.left.arrow.right").frame(width:46,height:44)
                            }.accessibilityLabel("交换语言")
                            languagePicker(false)
                        }.padding(6).background(.background,in:Capsule())
                        inputCard
                        if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled) }
                        if !audio.status.isEmpty { Text(audio.status).font(.footnote).foregroundStyle(.orange) }
                        if !result.isEmpty { outputCard }
                        if text.isEmpty { suggestions }
                    }.padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Color(uiColor:.systemGroupedBackground))
                .navigationTitle("译伴")
                .toolbar {
                    ToolbarItem(placement:.topBarTrailing) {
                        if focus { Button("收起") { focus = false } }
                        else if installer.installed { Label("本机翻译",systemImage:"iphone").font(.caption) }
                    }
                }
            }.tabItem { Label("翻译",systemImage:"character.bubble") }.tag(0)
            LibraryView(pair:pair) { entry in
                cancel()
                code = entry.pair.id
                text = entry.original
                result = entry.result
                page = 0
            }.tabItem { Label("随身本",systemImage:"book.closed") }.tag(1)
            SettingsView().tabItem { Label("离线设置",systemImage:"slider.horizontal.3") }.tag(2)
        }
        .onChange(of:page) { _, tab in if tab != 0 { focus = false; audio.stop(); if task != nil { cancel() } } }
        .onChange(of:phase) { _, state in if state == .background && task != nil { cancel(); note = "已暂停，请返回前台重试。" } }
        .onChange(of:photo) { _, item in if let item { scan(item) } }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in
            cancel(); note = "设备可用内存不足，已释放模型。请关闭其他应用后重试。"
            Task { await Translator.shared.unload() }
        }
        .sheet(item:$edit) { TermEditor(entry:$0) }
        .fullScreenCover(isPresented:$preview) {
            NavigationStack {
                ScrollView { Text(result).font(.system(size:38,weight:.medium)).padding(24).textSelection(.enabled) }
                    .toolbar {
                        ToolbarItem(placement:.topBarLeading) { Button("关闭") { preview = false } }
                        ToolbarItem(placement:.topBarTrailing) { Button("朗读") { audio.say(result,pair.to) } }
                    }
            }
        }
    }
    func languagePicker(_ source: Bool) -> some View {
        Menu {
            ForEach(Lang.allCases) { lang in
                Button(lang.name) { change(lang,source) }
            }
        } label: {
            HStack { Text(source ? pair.from.name : pair.to.name); Image(systemName:"chevron.down").font(.caption) }
                .font(.headline).foregroundStyle(.primary).frame(maxWidth:.infinity,minHeight:44)
        }
    }
    var inputCard: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(alignment:.top) {
                TextField("输入任意句子或生词…",text:Binding(get:{text},set:{ value in
                    cancel(); text = value
                }),axis:.vertical).lineLimit(4...10).font(.title3).focused($focus)
                if !text.isEmpty {
                    Button { cancel(); text = "" } label: { Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary) }.accessibilityLabel("清空")
                }
            }
            if let lang = suggestion {
                Button("检测到\(lang.name)，切换原文语言") { change(lang,true) }.font(.footnote)
            }
            HStack(spacing:16) {
                Button {
                    if audio.recording { audio.stop() }
                    else {
                        cancel(); focus = false
                        let before = text.clean
                        Task { await audio.listen(pair.from) { phrase in text = before.isEmpty ? phrase : before + " " + phrase } }
                    }
                } label: { Image(systemName:audio.recording ? "stop.circle.fill" : "mic.fill").foregroundStyle(audio.recording ? Color.red : Color.accentColor) }.accessibilityLabel(audio.recording ? "停止听写" : "离线听写")
                PhotosPicker(selection:$photo,matching:.images) { Image(systemName:"photo") }.accessibilityLabel("从照片识字")
                Button { audio.say(text,pair.from) } label: { Image(systemName:"speaker.wave.2") }.disabled(text.clean.isEmpty).accessibilityLabel("朗读原文")
                Spacer()
                Button { if task == nil { translate() } else { cancel() } } label: {
                    HStack { if task != nil { ProgressView().tint(.white) }; Text(task == nil ? "翻译" : "取消").bold() }.padding(.horizontal,10)
                }.buttonStyle(.borderedProminent).disabled(task == nil && text.clean.isEmpty)
            }.font(.title3).frame(minHeight:44)
        }.padding(18).background(.background,in:RoundedRectangle(cornerRadius:22))
    }
    var outputCard: some View {
        VStack(alignment:.leading,spacing:20) {
            Text(pair.to.name).font(.caption).opacity(0.8)
            Text(result).font(.title2).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
            HStack(spacing:18) {
                Button { audio.say(result,pair.to) } label: { Image(systemName:"speaker.wave.2.fill") }.accessibilityLabel("朗读译文")
                Button { UIPasteboard.general.string = result; note = "已复制。" + note } label: { Image(systemName:"doc.on.doc") }.accessibilityLabel("复制")
                Button { book.toggle(current) } label: { Image(systemName:favorite ? "star.fill" : "star") }.accessibilityLabel("收藏")
                Button { edit = current } label: { Image(systemName:"square.and.pencil") }.accessibilityLabel("修正并存入词库")
                Spacer()
                Button { preview = true } label: { Image(systemName:"arrow.up.left.and.arrow.down.right") }.accessibilityLabel("放大")
            }.font(.title3).frame(minHeight:44)
        }.padding(20).foregroundStyle(.white).tint(.white)
            .background(Color(red:0.05,green:0.30,blue:0.27),in:RoundedRectangle(cornerRadius:22))
    }
    var suggestions: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("试着问一句").font(.headline)
            ForEach(samples,id:\.self) { sentence in
                Button { cancel(); text = sentence; translate() } label: {
                    HStack { Text(sentence).multilineTextAlignment(.leading); Spacer(); Image(systemName:"text.bubble") }.padding(.vertical,8)
                }
                Divider()
            }
        }.padding(.horizontal,6)
    }
    var samples: [String] {
        switch pair.from {
        case .zh: return ["请带我们去马路对面的商场。","这个多少钱一公斤？可以刷卡吗？","请不要放辣椒，花生酱另外装。","能给我一张写明金额的收据吗？"]
        case .en: return ["Could I get a receipt, please?", "Is breakfast included in the room rate?", "Where can I buy a SIM card?"]
        case .idn: return ["Berapa harga mangga ini per kilo?", "Bisa bayar pakai kartu?", "Tolong antar saya ke bandara besok pagi."]
        }
    }
    func cancel() {
        generation = UUID()
        task?.cancel(); task = nil
        audio.stop(); audio.status = ""
        note = ""; result = ""
    }
    func reverse() {
        let last = result
        cancel()
        code = pair.reverse.id
        if !last.isEmpty { text = last }
    }
    func change(_ lang: Lang, _ source: Bool) {
        var next = pair
        if source { next.from = lang } else { next.to = lang }
        cancel()
        code = next.from == next.to ? pair.reverse.id : next.id
    }
    func translate() {
        cancel(); focus = false
        guard !text.clean.isEmpty else { return }
        guard installer.installed else { page = 2; return }
        let job = Job(pair:pair,text:text.clean,terms:book.words)
        let token = generation
        note = "正在本机翻译，首次加载会稍久…"
        task = Task { @MainActor in
            defer { if token == generation { task = nil } }
            do {
                let (output, message) = try await Engine.run(job)
                guard token == generation else { return }
                result = output; note = message
                if remember { book.remember(current) }
                if autoplay { audio.say(output,pair.to) }
            } catch { if token == generation { note = error.localizedDescription } }
        }
    }
    func scan(_ item: PhotosPickerItem) {
        cancel(); focus = false; photo = nil
        let token = generation
        let lang = pair.from
        note = "正在设备上识别文字…"
        task = Task { @MainActor in
            defer { if token == generation { task = nil } }
            do {
                guard let data = try await item.loadTransferable(type:Data.self) else { throw Problem("无法读取照片。") }
                let string = try await Task.detached { try Scan.read(data,lang:lang) }.value
                guard token == generation else { return }
                if !string.isEmpty { text = string; note = "请核对识别结果，再点翻译。" }
                else { note = "没有识别到文字，请换一张清晰照片。" }
            } catch { if token == generation { note = error.localizedDescription } }
        }
    }
}

import Foundation
import CryptoKit
import SwiftUI
import llama

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Weights {
    static let remote = URL(string: "https://huggingface.co/mradermacher/translategemma-4b-it-GGUF/resolve/d37868f759d2f817a43d28dd80cf9f982ffa62fd/translategemma-4b-it.Q4_K_M.gguf")!
    static let size: Int64 = 2489909760
    static let digest = "81200d03e843d2ec1ece6eeafe7d13cb6e5211e1fcd336ade55790b683a08330"
    static let dir = URL.applicationSupportDirectory.appending(path:"TranslationModel",directoryHint:.isDirectory)
    static let url = dir.appending(path:"translategemma.gguf")
    static var installed: Bool { (try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize) == Int(size) }

    static func install(_ local: URL?, update: @escaping @Sendable (Double) -> Void) async throws {
        let fm = FileManager.default
        var folder = dir
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        let staging = dir.appending(path:"verified.tmp")
        try? fm.removeItem(at:staging)
        defer { try? fm.removeItem(at: staging) }
        if let local {
            let scoped = local.startAccessingSecurityScopedResource()
            defer { if scoped { local.stopAccessingSecurityScopedResource() } }
            try fm.copyItem(at:local,to:staging)
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 90
            config.timeoutIntervalForResource = 7200
            let session = URLSession(configuration:config)
            defer { session.invalidateAndCancel() }
            let monitor = DownloadMonitor(update)
            let (temp, reply) = try await session.download(for: URLRequest(url:remote), delegate:monitor)
            guard (reply as? HTTPURLResponse)?.statusCode == 200 else { throw Problem("下载失败，可改用文件导入。") }
            try fm.moveItem(at:temp,to:staging)
        }
        update(1)
        let file = try FileHandle(forReadingFrom:staging)
        defer { try? file.close() }
        var hash = SHA256()
        var count: Int64 = 0
        while let data = try file.read(upToCount: 4*1024*1024), !data.isEmpty {
            try Task.checkCancellation()
            hash.update(data:data)
            count += Int64(data.count)
        }
        let actual = hash.finalize().map { String(format:"%02x",$0) }.joined()
        guard count == size, actual == digest else { throw Problem("文件版本或校验值不符，请选指定的 Q4_K_M 文件。") }
        try Task.checkCancellation()
        if fm.fileExists(atPath:url.path) { try fm.removeItem(at:url) }
        try fm.moveItem(at:staging,to:url)
    }
}

final class DownloadMonitor: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let update: @Sendable (Double) -> Void
    init(_ callback: @escaping @Sendable (Double) -> Void) { update = callback; super.init() }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        update(min(0.999,Double(totalBytesWritten)/Double(Weights.size)))
    }
}

@MainActor
final class Installer: ObservableObject {
    @Published var installed = Weights.installed
    @Published var fraction = 0.0
    @Published var message = ""
    @Published var work: Task<Void,Never>?
    func install(_ file: URL? = nil) {
        guard work == nil, !installed else { return }
        message = ""
        fraction = 0
        work = Task {
            defer { work = nil }
            do {
                try await Weights.install(file) { [weak self] amount in
                    Task { @MainActor in self?.fraction = amount }
                }
                installed = Weights.installed
                message = "校验通过，可以断网翻译。"
            } catch { message = Task.isCancelled ? "已取消" : error.localizedDescription }
        }
    }
    func remove() async {
        guard work == nil else { return }
        await Translator.shared.unload()
        do { try FileManager.default.removeItem(at: Weights.url); installed = false; message = "" }
        catch { message = error.localizedDescription }
    }
}

// One actor owns all C pointers. Work is serialized, including unload and cancellation.
actor Translator {
    static let shared = Translator()
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private init() { llama_backend_init() }
    func unload() {
        if let context { llama_free(context) }
        if let model { llama_model_free(model) }
        context = nil
        model = nil
    }
    private func load() throws {
        if context != nil { return }
        guard Weights.installed else { throw Problem("请先安装离线模型。") }
        var opts = llama_model_default_params()
        opts.use_mmap = true
        opts.n_gpu_layers = 99
        #if targetEnvironment(simulator)
        opts.n_gpu_layers = 0
        #endif
        guard let net = Weights.url.path.withCString({ llama_model_load_from_file($0, opts) }) else {
            throw Problem("模型加载失败，请关闭其他应用后重试。")
        }
        model = net
        var params = llama_context_default_params()
        params.n_ctx = 2048
        params.n_batch = 128
        params.n_ubatch = 128
        params.n_threads = 3
        params.n_threads_batch = 4
        guard let ctx = llama_init_from_model(net, params) else {
            unload()
            throw Problem("无法创建推理上下文，设备可能没有足够内存。")
        }
        context = ctx
    }
    func infer(_ prompt: String) throws -> String {
        try Task.checkCancellation()
        try load()
        guard let model, let ctx = context, let vocab = llama_model_get_vocab(model),
              let sampler = llama_sampler_init_greedy() else { throw Problem("无法启动翻译。") }
        defer { llama_sampler_free(sampler) }
        llama_memory_clear(llama_get_memory(ctx), true)
        var tokens = [llama_token](repeating:0,count:1536)
        let count = prompt.withCString { llama_tokenize(vocab,$0,Int32(prompt.utf8.count),&tokens,1536,true,true) }
        guard count > 0 else { throw Problem("单段内容太长，请分段翻译。") }
        for start in stride(from:0,to:Int(count),by:128) {
            try Task.checkCancellation()
            let n = Int32(min(128,Int(count)-start))
            let status = tokens.withUnsafeMutableBufferPointer { p in
                llama_decode(ctx,llama_batch_get_one(p.baseAddress!.advanced(by:start),n))
            }
            guard status == 0 else { throw Problem("输入处理失败，请缩短原文重试。") }
        }
        var output = [llama_token]()
        for _ in 0..<min(768,2048-Int(count)) {
            try Task.checkCancellation()
            var token = llama_sampler_sample(sampler,ctx,-1)
            if llama_vocab_is_eog(vocab, token) {
                var bytes = [CChar](repeating:0,count:32768)
                let n = llama_detokenize(vocab,output,Int32(output.count),&bytes,32768,true,false)
                guard n > 0 else { throw Problem("没有生成译文，请核对语言方向。") }
                return String(decoding:bytes.prefix(Int(n)).map { UInt8(bitPattern:$0) },as:UTF8.self).clean
            }
            output.append(token)
            let ok = withUnsafeMutablePointer(to:&token) { llama_decode(ctx,llama_batch_get_one($0,1)) }
            guard ok == 0 else { throw Problem("推理中断，请重试。") }
        }
        throw Problem("译文过长，已停止生成。请拆成短句重试。")
    }
}

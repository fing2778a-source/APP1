// swift-tools-version: 5.10
import PackageDescription
let package = Package(
    name: "YibanRuntime",
    platforms: [.iOS("18.0")],
    products: [.library(name:"LocalLlama", targets:["llama"])],
    targets: [
        .binaryTarget(name:"llama",
            url:"https://github.com/ggml-org/llama.cpp/releases/download/b13709/llama-b13709-xcframework.zip",
            checksum:"da62fb528d0291d7093b69b4e0a25684f53cc67ed810b09143d4af049c0c84aa")
    ]
)

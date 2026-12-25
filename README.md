# 译伴 · iPhone 离线翻译

这是 SwiftUI 原生工程源码。需要 Mac 和能支持手机当前 iOS 版本的 Xcode。目标系统为 iOS 18 或更新版本。云端构建结果见 GitHub Actions。工程尚未签名或上机验证。压缩包不含模型、签名、开发者证书或已安装的 App。

## 在 Mac 上安装到 iPhone

1. 解压整个目录，打开 Yiban.xcodeproj。首次加载时允许 Swift Package Manager 从 GitHub 获取固定版本的 llama.cpp XCFramework。不要单独移动工程文件。
2. 在 Xcode 的 Settings → Accounts 登录自己的 Apple 账户。选择项目和 Yiban target，在 Signing & Capabilities 中勾选自动签名，选自己的 Team。若标识符冲突，把 Bundle Identifier 改成个人唯一值。
3. 连接并信任 iPhone，按系统提示开启开发者模式。选择真机作为目标，按 ⌘R 安装。免费个人签名到期后需要重新签名。可在 Product → Scheme → Edit Scheme → Run 选择 Release 测速。
4. 在 App 的「离线设置」阅读 Gemma 使用条款。连接 Wi-Fi，在前台下载约 2.49 GB 的模型，或用「从文件导入」选择下面指定的同一文件。建议为下载、导入和临时文件预留 6 GB 存储。安装成功后可删除外部原始副本。App 卸载会移除本机数据。
5. 提示校验通过后，打开飞行模式并关闭 Wi-Fi，完全退出后再打开 App。输入从没翻译过的句子，验证不依赖网络。初次启动推理会加载模型。运行内存峰值和速度尚未测量，若系统内存不足可能强制退出。

## 日常使用

- 中文、印尼语和英语共六个方向。点击语言名称选择方向。切换箭头会把现有译文带入输入框，按清空后即可让对方回答。
- 麦克风使用系统设备端听写，不支持时不会回退到云端识别。先确认听写内容，再点翻译。可选自动朗读。语音支持依设备、语言和已下载声音而异。
- 照片按钮读取选中的图片并用 Vision 识字。离线时选择已保存在本机的照片。图片识别、混排文字和数字需要手动核对。
- 点译文的编辑图标，修正并保存整句，或将文本替换为要单独记住的生僻词和译法。也可以进「随身本」点加号，选择方向及是否反向保存。重复的同向原文会覆盖旧译法。
- 自定义整句直接匹配。句内按较长词优先进行占位替换。若模型破坏占位符，会用原文重译并列出建议术语。长文按段落与标点拆分，跨段语境可能丢失。生成式模型会有错译、漏译和虚构，尤其要核对价格、数量、专有名词与否定词。
- 翻译在本机完成，无 ChatGPT 接口。最近翻译默认不保留。手动收藏、词条和可选历史使用系统本地偏好存储，可能随设备备份。联网仅用于显式下载模型、打开外部链接或系统提取尚未下载的 iCloud 照片及文件。

## 验证

在 Mac 的终端进入此目录执行 `bash check.command`。脚本先编译并运行独立的词条、长文本、数字和持久化测试，再执行无签名的 iOS Release 构建。该步骤不安装 App，也不测模型输出。

上机请试六个方向，加入同一金额的不同写法、从未输入的句子和长文。例句可用「芒果每公斤 35,000 印尼盾，买两公斤可以便宜一点吗？」和「Saya tidak mau es, gulanya sedikit saja.」。检查「不要冰」等否定语义。试一次取消、切换后台、再翻译。可在 Xcode 的 Debug Navigator → Memory 观察冷启动和连续翻译峰值。请对照真实场景评估质量，不能仅以成功输出作为验收条件。

## 固定依赖与授权

- Google TranslateGemma 4B 原始模型 https://huggingface.co/google/translategemma-4b-it
- Gemma 条款 https://ai.google.dev/gemma/terms
- 第三方 mradermacher 量化的 Q4_K_M GGUF，2,489,909,760 字节。仅支持该文件。电脑下载后可通过 AirDrop 或「文件」传到 iPhone。下载链接 https://huggingface.co/mradermacher/translategemma-4b-it-GGUF/resolve/d37868f759d2f817a43d28dd80cf9f982ffa62fd/translategemma-4b-it.Q4_K_M.gguf
- 推理引擎 https://github.com/ggml-org/llama.cpp/releases/tag/b13709 ，MIT 许可见 Yiban/llama-LICENSE.txt。SwiftPM 校验值见 Runtime/Package.swift。模型校验值见 Yiban/Model.swift。

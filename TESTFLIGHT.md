# 译伴 · TestFlight 团队接入

本页给拥有有效 Apple Developer Program 会员资格、并愿意对该应用负责的开发者团队。测试者只需在 iPhone 上安装 [TestFlight](https://apps.apple.com/app/id899247664)，收到团队邀请后接受并安装。普通测试者不需要购买会员、提供 Apple 账户密码或上传签名文件。

## 发布负责人

1. 先审查源码、模型许可和数据处理，确认团队接受分发责任。建议将源码复制到团队自行控制的仓库，审核工作流版本，限制 main 分支写入。不要把签名材料交给项目作者或测试者。
2. 用团队账户在 Apple Developer 注册明确的 Bundle ID `com.yiban.offline.p72k`，在 App Store Connect 中创建对应的 iOS App 记录。若标识符已被占用，请同步修改工程两个构建配置和工作流中的 BUNDLE_ID。请核对应用名称、隐私说明、图标、导出合规与模型条款。
3. 在团队仓库设置中建立名为 `testflight` 的 GitHub Environment，限制可部署分支为 main，配置发布审批。将下表四项添加到该环境的 Secrets，禁止写入仓库、聊天、Issue、日志或普通变量。若团队不允许云端使用这些凭据，请改由团队在受控 Mac 上签名。
4. 在 Actions 中打开 Yiban TestFlight upload，选 main。第一项仅在同意签名并上传时勾选。若已具备匹配的证书和 App Store 描述文件，不勾选第二项。第二项会允许创建缺少的标识符、证书和描述文件，需团队负责人明确同意。工作流不会撤销证书。选择 Run workflow 后按团队政策审批。
5. 上传成功后，在 App Store Connect 的 TestFlight 栏等待处理，按实际情况填写合规问题、测试说明和联系信息。创建内部测试组，再建立外部测试组并添加构建。首个外部测试版本需经苹果审核。获批后使用电子邮件邀请指定测试者。工作流不自动提交审核、不建立公开链接、不自动邀请测试者，也不会上架 App Store。

| 环境 Secret | 内容 |
|---|---|
| APP_STORE_CONNECT_ISSUER_ID | 团队 App Store Connect API 的 Issuer ID |
| APP_STORE_CONNECT_KEY_IDENTIFIER | 对应的 Key ID |
| APP_STORE_CONNECT_PRIVATE_KEY | 团队 API 密钥的完整 P8 文本，需有上传及取得签名材料的相应权限 |
| CERTIFICATE_PRIVATE_KEY | 对应 Apple Distribution 证书的未加密 PEM 私钥，与 P8 不同。新建时按工具文档准备专用 RSA 私钥并由团队妥善保管 |

## 测试注意事项

模型约 2.49 GB，未内置。首次启动需用 Wi-Fi 下载，或从文件导入指定 GGUF。请在真机上验证下载、冷启动、飞行模式下中英印尼语双向翻译、术语、金额核对、语音和照片。设备的离线听写语言支持有差异。请记录机型、系统版本、首次推理时延和内存峰值。不要用用户真实的私密资料测试。

## 参考

- [Apple 外部测试流程](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/)
- [Codemagic CLI 签名资料与权限](https://docs.codemagic.io/yaml-code-signing/alternative-code-signing-methods/)
- [GitHub 环境保护规则](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)

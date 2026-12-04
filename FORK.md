# NewFile 0.3.0（中文 Fork）

- Office / iWork: 在设置中点击导入，选择由对应应用保存的真实空白文档。只支持单个 ZIP 格式文档文件（最大 2 MiB）；iWork 如为包，请先在原应用中转换为单个文件。扩展名和 ZIP 签名检查并非完整格式验证，请先在原应用打开模板。未导入时不会出现在 Finder 菜单。导入会保存文档字节，请勿使用含私人信息的模板。
- 设置导入/导出 JSON 包含模板字节；旧配置字段仍可读取，自定义名称保留。新的签名 Team ID 会改变 App Group，不能保证自动读取旧应用配置。
- 使用 XcodeGen 生成工程：

```sh
brew install xcodegen
xcodegen generate
open NewFile.xcodeproj
```

在 Xcode 为 App 和 Extension 配置你自己的签名团队及同一个 App Group，必要时使用自己团队下可用的 Bundle ID。构建参数 DEVELOPMENT_TEAM 必须相同。上游 Sparkle 更新入口已禁用，避免自动覆盖 Fork。未包含原厂 Office/iWork 模板，未在 macOS 上进行构建验证。

## 安装到外置 SSD

项目默认签名团队为 `9JH3YP75ZF`。在 Mac 上执行 `bash install.sh`，脚本会重新生成工程、编译 Release、核对主程序与扩展签名及 App Group、暂存复制、替换目标并注册扩展。旧版保存在安装目录下的隐藏备份目录中。不会删除原版的共享配置；不同 Team ID 的共享容器需要单独迁移。脚本未在实际 Mac 上运行。

## 0.3.1 创建后立即重命名（实验功能）

默认关闭。在设置中启用“创建后立即重命名”，并通过“设置辅助功能权限…”授权 NewFile Rename Helper。主程序及 Finder 扩展仍保持原沙盒；独立短时运行的辅助程序不启用 App Sandbox，必须由用户授予辅助功能权限。仅在 Finder 为前台、选中项可通过 AXURL 精确匹配新文件且请求未过期时发送 Return。未授权、无法确认路径或视图不暴露 AXURL 时，手动按 Return 即可。权限不随 JSON 配置导入。未在 macOS 实机编译或验证各 Finder 视图。

## 0.3.2 拷贝地址与扩展预设

Finder 选中文件右键、侧边栏、空白目录右键及 NewFile 工具栏均可拷贝地址（取决于 Finder 是否向扩展提供选中项目或目标 URL）。默认拷贝未经转义的 POSIX 完整地址；其他拷贝格式提供终端单引号转义、file URL、所在文件夹和项目名称。多选普通地址逐行输出，终端地址以空格分隔。中文类型名称由扩展名映射生成，未知类型使用扩展名回退。新增 39 种默认关闭的文本/源代码预设；不会更改已存在的名称、模板及启用状态。二进制新建仍需有效模板，不新增伪造空二进制文件。尚未在 macOS 实机编译验证。

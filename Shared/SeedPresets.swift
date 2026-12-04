import Foundation

enum SeedPresets {
    static let builtIns: [FileTypeEntry] = [
        FileTypeEntry(ext: "txt", baseName: "空白文本", displayName: "新建纯文本文稿", enabled: true, isBuiltIn: true),
        FileTypeEntry(ext: "md", baseName: "空白笔记", displayName: "新建 Markdown 文稿", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "env", baseName: "", displayName: "新建环境变量文件", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "json", baseName: "空白数据", displayName: "新建 JSON 文件", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "yml", baseName: "空白配置", displayName: "新建 YAML 文件", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "sh", baseName: "空白脚本", displayName: "新建 Shell 脚本", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "gitignore", baseName: "", displayName: "新建 Git 忽略文件", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "html", baseName: "空白网页", displayName: "新建 HTML 文稿", enabled: false, isBuiltIn: true),
        rtf,
        FileTypeEntry(ext: "docx", baseName: "空白 Microsoft 文档", displayName: "新建 Word 文档", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "xlsx", baseName: "空白 Microsoft 工作簿", displayName: "新建 Excel 工作簿", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "pptx", baseName: "空白 Microsoft 演示文稿", displayName: "新建 PowerPoint 演示文稿", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "pages", baseName: "空白 Apple 文稿", displayName: "新建 Pages 文稿", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "numbers", baseName: "空白 Apple 电子表格", displayName: "新建 Numbers 电子表格", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "key", baseName: "空白 Apple 讲演", displayName: "新建 Keynote 讲演", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "R", baseName: "空白脚本", displayName: "新建 R 脚本", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "py", baseName: "空白脚本", displayName: "新建 Python 脚本", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "swift", baseName: "空白源文件", displayName: "新建 Swift 源文件", enabled: false, isBuiltIn: true),
        FileTypeEntry(ext: "tex", baseName: "空白 LaTeX 文稿", displayName: "新建 LaTeX 文稿", enabled: false, isBuiltIn: true),
    ]
    static let rtf = FileTypeEntry(ext: "rtf", baseName: "空白文稿", displayName: "新建富文本文稿", template: "{\\rtf1}", enabled: false, isBuiltIn: true)
}

import Foundation

enum PathCopy {
    enum Format: Int, CaseIterable {
        case address, shell, fileURL, parent, name
        var menuTitle: String {
            switch self {
            case .address: return "拷贝完整地址"
            case .shell: return "拷贝终端地址"
            case .fileURL: return "拷贝文件 URL"
            case .parent: return "拷贝所在文件夹地址"
            case .name: return "拷贝项目名称"
            }
        }
    }

    static func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // A current window folder is already the containing directory. A
    // selected folder, however, is an item and its containing folder is its parent.
    enum Context {
        case selection, currentFolder
    }

    static func text(for urls: [URL], format: Format, context: Context = .selection) -> String {
        let values = urls.map { url -> String in
            switch format {
            case .address: return url.path
            case .shell: return shellQuoted(url.path)
            case .fileURL: return url.absoluteString
            case .parent:
                switch context {
                case .selection: return url.deletingLastPathComponent().path
                case .currentFolder: return url.path
                }
            case .name: return url.lastPathComponent
            }
        }
        if format == .shell { return values.joined(separator: " ") }
        if format == .parent {
            var seen = Set<String>()
            return values.filter { seen.insert($0).inserted }.joined(separator: "\n")
        }
        return values.joined(separator: "\n")
    }

    static func title(for types: [String]) -> String {
        if types.count == 1, let type = types.first {
            let separator = type.unicodeScalars.first?.isASCII == true ? " " : ""
            return "拷贝\(separator)\(type)地址"
        }
        return "拷贝 \(types.count) 个项目的地址"
    }

    static func knownType(filename: String, extension ext: String) -> String? {
        let name = filename.lowercased()
        switch name {
        case "dockerfile": return "Dockerfile"
        case "makefile": return "Makefile"
        case "license", "licence": return "许可证文件"
        case "readme": return "项目说明"
        case ".gitignore": return "Git 忽略文件"
        case ".gitattributes": return "Git 属性文件"
        case ".env": return "环境变量文件"
        default:
            if name.hasPrefix(".env.") { return "环境变量文件" }
            return extensionTypes[ext.lowercased()]
        }
    }

    private static let extensionTypes: [String: String] = {
        let groups: [(String, String)] = [
            ("纯文本文稿", "txt text log"),
            ("Markdown 文稿", "md markdown mdown"),
            ("富文本文稿", "rtf rtfd"),
            ("Word 文档", "doc docx docm dot dotx"),
            ("Excel 工作簿", "xls xlsx xlsm xlsb xltx"),
            ("PowerPoint 演示文稿", "ppt pptx pptm pps ppsx"),
            ("Pages 文稿", "pages"),
            ("Numbers 电子表格", "numbers"),
            ("Keynote 讲演", "key"),
            ("PDF 文稿", "pdf"),
            ("LaTeX 文稿", "tex"),
            ("BibTeX 文献库", "bib"),
            ("CSV 表格", "csv"),
            ("TSV 表格", "tsv"),
            ("R 脚本", "r"),
            ("R Markdown 文稿", "rmd"),
            ("R 项目", "rproj"),
            ("R 数据文件", "rdata rda rds"),
            ("Jupyter 笔记本", "ipynb"),
            ("Python 脚本", "py pyw"),
            ("Swift 源文件", "swift"),
            ("Swift Playground", "playground playgroundbook"),
            ("Xcode 项目", "xcodeproj"),
            ("Xcode 工作区", "xcworkspace"),
            ("应用程序", "app"),
            ("Windows 可执行文件", "exe"),
            ("Windows 安装软件包", "msi msix"),
            ("下载文件", "download crdownload part"),
            ("应用程序扩展", "appex"),
            ("Framework", "framework"),
            ("动态链接库", "dylib so dll"),
            ("Shell 脚本", "sh bash zsh fish"),
            ("PowerShell 脚本", "ps1"),
            ("AppleScript 脚本", "applescript scpt scptd"),
            ("JavaScript 文件", "js mjs cjs jsx"),
            ("TypeScript 文件", "ts tsx"),
            ("HTML 文稿", "html htm"),
            ("CSS 样式表", "css scss sass less"),
            ("Vue 组件", "vue"),
            ("Svelte 组件", "svelte"),
            ("JSON 文件", "json jsonc"),
            ("YAML 文件", "yml yaml"),
            ("XML 文稿", "xml"),
            ("TOML 文件", "toml"),
            ("INI 配置文件", "ini cfg conf"),
            ("属性列表", "plist"),
            ("环境变量文件", "env"),
            ("Git 忽略文件", "gitignore"),
            ("Git 属性文件", "gitattributes"),
            ("SQL 脚本", "sql"),
            ("数据库", "db sqlite sqlite3"),
            ("Stata 数据文件", "dta"),
            ("SPSS 数据文件", "sav zsav"),
            ("Parquet 数据文件", "parquet"),
            ("C 源文件", "c"),
            ("C++ 源文件", "cpp cc cxx"),
            ("头文件", "h hpp hxx"),
            ("Objective-C 源文件", "m mm"),
            ("Java 源文件", "java"),
            ("Kotlin 源文件", "kt kts"),
            ("Go 源文件", "go"),
            ("Rust 源文件", "rs"),
            ("Ruby 脚本", "rb"),
            ("Lua 脚本", "lua"),
            ("PHP 文件", "php"),
            ("Dart 源文件", "dart"),
            ("C# 源文件", "cs"),
            ("Julia 脚本", "jl"),
            ("MATLAB 数据文件", "mat"),
            ("Notebook 文稿", "nb"),
            ("SVG 图像", "svg"),
            ("PNG 图像", "png"),
            ("JPEG 图像", "jpg jpeg"),
            ("HEIF 图像", "heic heif"),
            ("GIF 图像", "gif"),
            ("WebP 图像", "webp"),
            ("TIFF 图像", "tif tiff"),
            ("Apple 图标文件", "icns"),
            ("Windows 图标文件", "ico"),
            ("文本剪辑", "textclipping"),
            ("图片剪辑", "pictureclipping"),
            ("声音剪辑", "soundclipping"),
            ("RAW 图像", "raw dng cr2 cr3 nef arw"),
            ("Photoshop 文档", "psd psb"),
            ("Illustrator 文档", "ai"),
            ("Figma 文件", "fig"),
            ("MP4 视频", "mp4 m4v"),
            ("QuickTime 影片", "mov"),
            ("视频文件", "mkv avi webm"),
            ("MP3 音频", "mp3"),
            ("AAC 音频", "aac m4a"),
            ("无损音频", "flac alac wav aiff aif"),
            ("字幕文件", "srt vtt ass"),
            ("ZIP 压缩文件", "zip"),
            ("压缩归档", "7z rar gz bz2 xz tar tgz"),
            ("磁盘映像", "dmg iso sparseimage sparsebundle"),
            ("安装软件包", "pkg mpkg"),
            ("iOS 应用安装包", "ipa"),
            ("Android 应用安装包", "apk aab"),
            ("字体文件", "ttf otf ttc woff woff2"),
            ("电子书", "epub mobi azw3"),
            ("日历文件", "ics"),
            ("联系人名片", "vcf"),
            ("网页归档", "webarchive"),
            ("快捷指令", "shortcut"),
            ("配置描述文件", "mobileconfig"),
            ("证书", "cer crt pem"),
            ("签名文件", "sig"),
            ("补丁文件", "patch diff"),
            ("链接文件", "webloc url"),
            ("OpenDocument 文稿", "odt"),
            ("OpenDocument 电子表格", "ods"),
            ("OpenDocument 演示文稿", "odp"),
            ("3D 模型", "obj stl usdz glb gltf"),
            ("Blender 项目", "blend"),
            ("锁定文件", "lock"),
        ]
        var map: [String: String] = [:]
        for (name, extensions) in groups {
            for ext in extensions.split(separator: " ") {
                map[String(ext)] = name
            }
        }
        return map
    }()
}

# ChatGPT 自动化

此仓库用于存放 ChatGPT 自动化所需的脚本和配置。

## 仓库结构

多个小型 App 可以共用此仓库。每个 App 在 `apps/` 下有自己的目录，用来存放源码、构建脚本和使用说明。配置 ChatGPT 自动化时，指定要处理的 App 目录。

需要独立发布或单独管理访问权限的 App 可以使用独立仓库。此仓库为公开仓库。

## 远眺（Gaze Away）

远眺是一款 macOS 菜单栏护眼应用。适用于 Apple 芯片的 Mac，需 macOS 13 或更新版本。

- [下载应用和源码 ZIP](apps/gaze%20away/远眺-macOS.zip?raw=true)
- [浏览 Swift 源码](apps/gaze%20away/源码)
- [查看使用说明](apps/gaze%20away/使用说明.txt)和[更新日志](apps/gaze%20away/CHANGELOG.md)

在装有 Xcode 命令行工具的 Mac 上，从仓库根目录构建：

```sh
bash 'apps/gaze away/源码/build.sh'
```

构建脚本会运行内置自检，并输出生成的 `远眺.app` 路径。

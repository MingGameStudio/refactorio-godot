# 目录整理收尾时发现的旧路径副本

迁移完成后，旧路径再次出现了 TitleScreen.tscn、背景模糊 Shader 及其 UID。收尾检查时发现标题副本仍引用已经迁移的根目录脚本；它与正式场景存在序列化和属性差异，Shader 内容相同但 UID 不同。

为避免覆盖当前开发内容，这些文件连同旧测试目录的 .gitignore 原样移到此处，没有合并或删除。它们由上级 legacy_2d/.gdignore 隔离，仅供人工比对或恢复，不是可运行入口。旧路径副本的来源未确认，可能与编辑器仍打开旧文件有关。

正式入口是 scenes/main/TitleScreen.tscn，正式 Shader 是 assets/materials/workshop/cyber_background_blur.gdshader。后续请编辑这些新路径下的文件。

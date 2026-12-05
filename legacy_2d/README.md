# 旧 2D 自动化与测试源码存档

当前开发入口为 `scenes/main/TitleScreen.tscn` → `scenes/main/HD2DVisualTest.tscn`。

本目录保留审核第 3 类中依赖旧 Main、Worker 和生产设施的 AutoWorker、独立演示场景及旧测试。`.gdignore` 将它们排除在 Godot 资源扫描与正常导出之外，避免加载已经删除的旧设施。

这些是源码参考，不是可直接运行的备份。原有 `res://Main.tscn` 等路径刻意保留，以便阅读原实现；其依赖已按本次清理范围删除。不要直接移除 `.gdignore`，也不要运行这里的测试。若需要恢复旧功能，应从清理前的 Git 版本恢复完整依赖，或先迁移到新 3D 接口。

原 `tests/README.md` 作为历史说明保存在本目录的 `tests` 子目录，不代表当前可用命令。

当前回归测试位于 `tests/test_*.gd`。独立可用的对话、立绘、网格工具及审核第 4 类资源未删除。

# 当前游戏与回归测试

启动 `scenes/main/TitleScreen.tscn`，选择开始游戏后进入 `scenes/main/HD2DVisualTest.tscn`。也可以直接运行后者开发车间。

正式场景已按职责移到 `scenes/main`、`scenes/characters`、`scenes/machines`、`scenes/logistics` 和 `scenes/environment`。它们保留了原有名称和节点名，不能因名称包含 Test 而删除。独立测试入口现在统一放在 `tests/`。

在项目根目录运行：

```text
godot --headless --path . --script tests/test_title_screen.gd
godot --headless --path . --script tests/test_title_welding_audio.gd
godot --headless --path . --script tests/test_hd2d_visual.gd
godot --headless --path . --script tests/test_hd2d_carry.gd
godot --headless --path . --script tests/test_xu_zhixia_interaction.gd
godot --headless --path . --script tests/test_smart_crate.gd
```

旧 2D 自动化和旧测试源码已移入 `legacy_2d`，由 `.gdignore` 隔离；它们不再是当前项目可运行的测试入口。

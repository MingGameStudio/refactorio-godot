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
godot --headless --path . --script tests/test_production_items.gd
godot --headless --path . --script tests/test_auto_step.gd
godot --headless --path . --script tests/test_workshop_grid.gd
```

旧 2D 自动化和旧测试源码已移入 `legacy_2d`，由 `.gdignore` 隔离；它们不再是当前项目可运行的测试入口。

物品模型截图检查：运行 `godot --path . --resolution 1440x900 --script tests/test_production_items.gd -- --capture`。
截图保存至 `tests/.runtime/production_items_*.png`，包含原游戏摄像机及相同俯视角的近景、传送起点和终点。

`test_auto_step.gd` 验证智能箱关闭/展开时的 WASD 自动登箱、箱顶站立与跑步、离边下降、
高度限制、头顶净空、取消/反向移动/支撑移除、阴影落点，以及普通机器不可攀登。
玩家 Inspector 的 **Auto Step-up** 分组提供 `max_step_height`（默认 1 米）、
`step_up_speed`（默认上升限速 12 米/秒）、`step_down_speed`（默认最大下降速度 3 米/秒）。
上箱沿短斜向路径同步前进与抬高，复用行走/跑步动画；`step_duration` 默认 0.22 秒，
`run_step_duration` 默认 0.16 秒，均可在 Inspector 调整。上升曲线前快后缓以避开箱沿；
降低上升限速会相应延长跨步时间。移动始终经过角色碰撞检测，不关闭箱体碰撞。
下降保留重力加速度并限制速度，箱体展开动画期间不启动新的攀登。

WorkshopGrid 的对齐依据、Inspector 参数、分层占用 API 和 G 调试说明见 [WORKSHOP_GRID.md](WORKSHOP_GRID.md)。

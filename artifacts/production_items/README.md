# 生产物品 3D 资源

通过 Blender MCP 制作，运行时使用 GLB 内嵌材质，无外部贴图。

- `assets/models/items/BatteryCell.glb`：12 边蓝色圆柱电芯，金属端子、深色端环；584 三角面，约 0.212 × 0.350 × 0.215 米（Godot X/Y/Z）。
- `assets/models/items/BatteryPack.glb`：倒角深灰矩形电池组、蓝色束带与指示灯；396 三角面，0.320 × 0.2205 × 0.245 米。
- `ProductionItems.blend`：仅包含两种物品的可编辑源场景，模型均位于原点。
- `build_models.py`：可用 Blender Python 重建资源；在项目中运行此文件，或通过 MCP 使用 `exec(compile(path.read_text(), str(path), 'exec'), {'__file__': str(path)})`。新建独立场景，不删除已有场景。
- `model_report.json`：尺寸、面数及底部原点记录。
- `in_game.png`、`closeup.png`：Godot 实际渲染截图。

Blender Z-up 导出为 Godot Y-up，使用单位缩放，底部中心原点；电芯直立、电池组平放，蓝色指示灯朝 Godot +Z（镜头方向）。
传送带板条顶面 Y=0.5575，模型底部 Y=0.5625，预留 0.005 间距。端点按模型宽度内收，避免悬出带面。
控制台会自然遮挡输出起点的一部分，电池组向右移动后可见。

运行时仅替换 Conveyor3D 的可视节点与 SmartCrateWelder3D 的路径坐标。
插入、移除、计时、订单归属、生产配方、装箱及整箱拾取逻辑保持原样。
旧 Source.png / BatterySet.png 保留供历史场景使用。

验证：test_production_items.gd、test_smart_crate.gd、test_hd2d_carry.gd 均为 0 failures。

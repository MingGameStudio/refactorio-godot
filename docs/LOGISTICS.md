# HD-2D supply and carrying

- `RawMaterialCrate3D.tscn` inherits `SmartCrate.tscn`, which inherits `CarryableItem3D.tscn` and uses `IndustrialCrate.glb` at 38% scale, with its own matching collision shape. Root transforms remain unit scale; adjust the Visual child and matching CollisionShape3D together for a different item. Payload (`item_kind`, `cell_count`, `order_id`) stays on the same object when carried.
- `RawMaterialDelivery3D.tscn` has an editable SpawnPoint and a visual floor pad. The HD-2D scene connects XuZhixia3D.order_accepted to supply_order. The order resource computes quantity * cells_per_pack (default 2). A per-session ledger keyed by stable order_id prevents a second supply, even if a crate is picked up or deleted. A new order must have a new ID. No save persistence is introduced here.
- `Player3DTest/CarryAnchor` is the configurable hand attachment (position and Y rotation), interpreted in the upright billboard's camera-yaw space. X and yaw mirror with facing. Model scale belongs to the item scene, not the player physics root. Frame-synchronized small vertical motion follows the holding pose. All geometry keeps normal depth testing.
- The existing player E handler routes to the nearest eligible item. Picking up checks single-slot capacity, modal lock, proximity, line of sight, and space for the held collision shape. Pickup reparents the same object to CarryAnchor. Its world collision/interaction area is disabled; the player-owned CarriedCollision proxy now prevents carried geometry entering walls. Turning into a wall is rejected until there is space.
- Other objects inherit CarryableItem3D, replace Visual/CollisionShape3D, and configure display_name/item_kind. No raw-material-specific branching exists in the player's carrying functions. `release_carried_item(destination, world_transform)` is reused by crate placement and order delivery.
- `WorkerCarryFrames.tres` contains numeric-sorted hold_idle (6 frames), hold_walk (11) and hold_run (7), using AtlasTexture crops aligned with the normal character. The supplied walk folder is actually named `WokerHoldWalk`; it is referenced without renaming existing assets. Carry animations are merged into a private SpriteFrames copy after normal collision sizing, keeping shared resources and the old 2D controller untouched.
- Test: `--headless --path . --script res://scenes/tests/test_hd2d_carry.gd`. For previews, omit headless and append `-- --capture`; images go to `tests/.runtime/`.

# SmartCrate 生产流程

当前 HD-2D 车间使用 `SmartCrate.tscn`，沿用 IndustrialCrate 模型、CarryableItem3D 拾取/释放及 HoldIdle / HoldWalk / HoldRun。旧 `RawMaterialCrate3D.tscn` 保留为兼容入口。

接单生成 6 电芯的箱子；携带至点焊机左侧传送带末端按 E 放置，自动逐个上料。机器每次收齐 2 电芯后，玩家在正面按 E 点焊。右侧预放的空箱自动收取 3 个电池组；拾取满箱到徐知夏处按 E 交付，奖励计入玩家 `credits`，订单 HUD 显示到账。订单 ID、物料类型、满箱数量都必须匹配，不能重复结算。

`configure(kind, capacity, count)` 配置空箱，`add_material` / `take_material` 返回实际转移数量，`is_empty` / `is_full` 查询库存状态。负数及错误物料不会转移，容量缩小不会删除现有物料。

入口/出口只增加放置标记，没有新增上料机或装箱机。SmartCrate 根据绑定标记决定传输方向，拾取时解除绑定。空箱放到另一端会采用该端的物料类型和容量，因此耗空的原料箱也可作为成品箱使用。现有 3D 传送带模型原无输送逻辑，`Conveyor3D` 为其补充单物料占用与移动；堵塞时原料留在箱子、货物留在带上、待输出成品留在点焊机中。旧 2D 生产线已移除；相关自动化和测试参考源码位于 `legacy_2d`，不参与当前游戏。

验证：`godot --headless --path . --script tests/test_smart_crate.gd`，覆盖真实 E 交互的整单流程、容量边界、堵塞/恢复、取放暂停、箱子换端复用、错误交付和重复奖励。现有 `test_hd2d_carry.gd`、`test_xu_zhixia_interaction.gd`、`test_hd2d_visual.gd` 保留回归覆盖。

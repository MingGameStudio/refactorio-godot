# WorkshopGrid：独立 XZ 逻辑网格

入口：`HD2DVisualTest/WorkshopGrid`，实例化 `scenes/environment/WorkshopGrid.tscn`。
网格不创建物理碰撞、不使用 GridMap，也不自动移动、注册或吸附设备、平台、人物及箱子。
已有生产、任务、拾取和 Auto Step-up 不读取此网格。旧 2D GridOccupancy/GridCollision 保持原样。

## 地板实测与对齐依据

- 当前地板：`Apartment/Floor_1700_ContinuousSlab`，世界变换为单位矩阵。
- 世界 AABB：最小点 `(-5.3, -0.2, -13.5)`，尺寸 `(21.8, 0.2, 13.6)`。顶面 Y=0。
- 材质：`assets/materials/workshop/WorkshopFloor.tres`，由原场景脚本赋给地板。
- Shader：`workshop_floor_tiles.gdshader`，使用 `floor(world_position.xz / tile_size)`。
  `tile_size=0.85`，`grout_width=0.026`（格内归一化宽度，不是额外格距）。
  纹理 UV、模型原点和箱子大小均不决定格距。砖缝中心位于 X/Z 的 0.85 整数倍处。
- 地板不是矩形：左后方有凹角。导入模型顶面轮廓的 XZ 点为
  `(-5.3, 0.1), (16.5, 0.1), (16.5, -13.5), (-1.300257, -13.5), (-1.300257, -7.300052), (-5.3, -7.300052)`。
  坐标来自运行时导入网格顶点，不以旧建模脚本中的近似值替代。

网格覆盖整个连续地板（含相邻房间），默认：

| Inspector 参数 | 值 | 含义 |
| --- | --- | --- |
| grid_origin | (-5.95, 0, -13.6) | 逻辑 (0,0) 格子的最小 XZ 角，世界坐标 |
| cell_size | 0.85 | 每格边长，米 |
| grid_size | (27,17) | X 方向 27 格、Z 方向 17 格 |
| floor_outline | 实测六边形 | 可选世界 XZ 地板覆盖范围 |
| debug_key | G | 调试视图开关 |
| debug_visible | false | 默认不显示调试内容 |

网格外边界为 X=[-5.95,17)、Z=[-13.6,0.85)，贴着完整砖格向外包围地板。
逻辑格 (x,z) 对应 Shader 地砖索引 (x-7,z-16)。边缘残砖不会通过挪动原点强行补齐。
这些参数在运行前可通过 Inspector 配置；运行中调用 `configure()`，有占用数据时会拒绝重配。
配置不会自动修改地板材质。改变格距或原点后，需自行保持与 Shader 的世界坐标砖缝一致。

## 当前场景的网格对齐摆放

以下是场景文件中的静态摆放，不是运行时自动吸附，也尚未注册到占用表：

| 对象 | 世界 XZ | 逻辑格 |
| --- | --- | --- |
| 输入放箱点 | (2.975, -4.675) | (10,10) |
| 输出放箱点及初始成品箱 | (6.375, -4.675) | (14,10) |
| 原料投递平台及生成箱 | (2.125, -2.125) | (9,13) |

点焊机根节点从 (4.5,0,-4.8) 向右平移到 (4.675,0,-4.8)，不改变模型、朝向或 Z。
放箱点局部坐标改为 (±1.7,0,0.125)，以四格间距落在砖中心；相对原点位仅向内 0.02 米、向前 0.08 米。
投递平台尺寸为 0.85×0.85 米，黄色边条随平台内收；SpawnPoint 保持高于平台的原有 Y=0.022。
初始成品箱继承 OutputDock，生成原料箱继承 SpawnPoint，后续放箱沿用原 CrateDock 的变换。
输入侧取箱时需为右手持箱留出机身净空；生产回归测试使用箱子外侧的接近位置，不绕过碰撞保护。

## 数据与 API

坐标采用 `Vector2i(x,z)`，第二个分量在 Godot 中写作 `cell.y`。
世界 Y 不参与格子归属。转换不夹紧边界，负方向使用 floor；转换结果可能越界，调用方需检查。
最小边界包含、最大边界不包含；砖缝处处理浮点误差（十万分之一格，默认约 8.5 微米）。

| API | 说明 |
| --- | --- |
| world_to_cell(world_position) | 世界点到逻辑格 |
| cell_to_world(cell, height_offset=0) | 逻辑格到世界中心；第二参数是米，不是层号 |
| get_cell_center(cell, height_offset=0) | 同上 |
| get_cell_rect(cell) | 世界 XZ 矩形边界 |
| contains_cell / contains_world | 逻辑矩形范围检查；不等同于实际地板覆盖检查 |
| get_cell_type / set_cell_type | 查询、修改类型 |
| can_occupy(cell, layer=0) | 完整 FLOOR 且该层空闲 |
| occupy(cell, owner_id, layer=0) | 保留指定层；不覆盖已有占用者 |
| release(cell, owner_id, layer=0) | 必须匹配占用者才能释放 |
| is_occupied(cell, layer=-1) | 默认查询整列；指定非负层号则查询单层 |
| get_occupant / get_column | 单层占用者 / 整列的独立字典副本 |
| clear_occupancy | 显式清空占用 |
| rebuild_cell_types | 根据地板轮廓重建类型；有占用时拒绝 |
| configure(origin, size, extent) | 无占用时验证并更改参数、重建类型 |

类型：VOID（无地板或越界）、FLOOR（完整地砖）、EDGE（部分覆盖）、BLOCKED（调用方显式标记）。
轮廓与格子矩形做多边形相交计算，支持凹角及边缘残砖；未提供轮廓时全部为 FLOOR。
**FLOOR 只表示地板几何覆盖，不代表机器下面可行走或可放箱。**
目前没有将墙体、机器、平台和箱子映射到占用表；后续放置系统需显式注册它们。

占用表是稀疏字典：`Vector2i -> {非负层号: StringName 占用者 ID}`。
同一格的多层可独立保留和释放。层号允许间隔，不在基础网格中推断箱高、承重或重力。
未来堆叠系统可用箱子实际高度累加得到 height_offset，并负责支撑连续性、跨格占用和实体生命周期。
`cell_changed(cell)`、`grid_rebuilt` 信号可供后续系统订阅。

## 调试与验证

运行工坊后按 **G**：青色完整格、金色边缘格、灰色无地板格、红色封锁格/外边界、粉色占用格。
每格显示 (x,z)，占用格额外显示层号；鼠标指向地面时显示世界 XZ、格子坐标、类型和分层占用者，
并用白框标出当前格。鼠标检测是与 Y=grid_origin.y 平面求交，不会拾取或影响实体。
调试几何保留深度检测，设备会自然遮挡其下方网格；网格线抬高 0.012 米避免与地板闪烁。
关闭时停止逐帧调试更新；坐标标签与线框仅在首次开启或数据变化时生成。

`godot --headless --path . --script tests/test_workshop_grid.gd`

截图验证：
`godot --path . --resolution 1440x1000 --script tests/test_workshop_grid.gd -- --capture`
输出 `tests/.runtime/workshop_grid.png`。

测试覆盖地板模型/材质对齐、所有格中心往返、负坐标、半开边界、凹角与残砖、
多层独立占用、占用者校验、配置保护、G 开关，以及网格不创建碰撞或改变现有物体变换。

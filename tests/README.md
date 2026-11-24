# AutoWorker 角色底座

## 独立自动化观察场景

打开项目根目录的 **WorkerAutomationTest.tscn，按 F6**。场景继承 Main.tscn，完整复用机器、传送带、原料箱、进出料口、碰撞、导航及唯一一个 AutoWorker。测试专用 WorkerAutomationTest.gd 先执行 Main 的初始化，再直接解锁并开启该工人的自动模式，不需要操作玩家或点击任何任务按钮。

运行后三条产线共用进出料口；每次拿走入口原料箱都会生成独立的新箱，单个工人持续上料、点焊、装箱及发货。同优先级上料轮流选择机器。每箱原料仍含十电芯，每五个电池组成品装一箱。测试场景不触发首单对话，不写入全局剧情/解锁标记。正式 Main 保持单条产线、既有补给和剧情条件，默认启动场景仍为 Intro。

    godot --headless --path . --script tests/test_worker_automation_scene.gd

测试按正常生产时间等待三条线各自完成装箱及至少三次发货，并检查补箱后的物品归属、停止自动模式安全收尾、正式 Main 的剧情解锁条件。

## 第五阶段：单工人自主工作

`AutoWorkerScheduler.gd` 是独立观察组件，优先级集中在 PRIORITY：shipping > welding > loading；每 0.4 秒由 Timer 检查一次，不逐帧扫描。启用不会立即派发或修改库存。调度器只调用已有 start_*_task，所有物料、加工、装箱和订单变更仍在既有接口内执行。task_finished 只记录结果，下一次 Timer 才重新选择，不在信号里递归派发。

```gdscript
worker.enable_auto_work() # 返回 bool，未解锁时 false
worker.disable_auto_work() # 不派新任务，允许正在执行的任务安全完成
worker.disable_auto_work(true) # 明确要求立即取消；机器已接受的入料不能回滚
worker.is_auto_work_enabled()
```

正常游戏在既有首单徐知夏对话 **结束后** 解锁并开启自动模式（不增加剧情文本/UI）。FIRST_ORDER_STORY_KEY 只表示剧情已开始，不等于已解锁；另以 AUTO_WORK_UNLOCKED_KEY 保存当前运行会话的解锁状态，车间重建后可恢复。此前进车间自动上料默认已关闭，避免第一单尚未完成就抢走玩家原料。`unlock_auto_work()` 供剧情或测试夹具设置资格，不自动生成原料或派发任务；独立 Debug 手动任务仍可使用，已有 auto_feed_once 显式兼容开关也受解锁门禁限制。

任务不可抢占：运行任务期间不扫描派发；关闭自动模式保留携带物及任务，默认等它完成。手里已有箱子时只考虑这只箱子的上料/发货恢复，不会去点焊或捡另一箱。剧情对话激活期间不派新任务，场景暂停时 Timer 和任务都暂停。

发货会先检查成品来源/数量、领取路线和出口路线；点焊检查既有 can_begin_operation 和交互点可达；上料检查真实原料箱、机器未在入料、接近点和送达路线。上料机现有规则没有库存上限，本阶段不改规则，而采用库存为零才补一箱的保守调度策略。机器满存量、缺料、忙碌、待输出、无箱或路线不可达时不启动失败任务；低频等待即可。调度器自身不复制或补给箱子。

Main F6 的首单会耗尽场景唯一原料箱。为保证解锁后实际有工作可做，首单对话结束时由 Main 提供一次实物原料补给：用新 Box 替换已消耗且无人持有的隐藏 Box，放回原料入口，保持玩家与工人的节点路径不变。不会增加机器库存，也不会复制可见/持有中的箱子或覆盖尚在入料的物料。会话标记确保只补一次，工人完成下一批后无原料就停留 Idle。重新回调或后续普通对话不会再补箱。

执行失败按任务+资源标识保存相关状态快照（物料归属/可见性/位置、机器离散状态、出口位置、占用格）。同一状态不会再次启动同一失败任务，开关自动模式也不清除记录；其他可执行任务仍可选择。相关状态/布局变化后允许重试。没有失败冷却到期就无限重试的逻辑。`Scheduler.last_wait_reason`、worker.last_task_reason 可诊断等待/失败；外部修复未登记进占用表的临时物理障碍后，可显式调用 `worker.get_node("Scheduler").clear_failures()` 允许重试。不会自动发现任意外部物理体的变化。

    godot --headless --path . --script tests/test_auto_worker_scheduler.gd
    godot --headless --path . --script tests/test_auto_worker_autonomous.gd

scheduler 覆盖剧情门禁、P1/P2/P3、无资源/存量充足/待输出/不可达时不派任务、不抢占、关闭后安全完成、立即取消保留箱子、持箱阻塞等待、失败状态记忆及布局恢复、手动任务兼容、目标移除和玩家抢先取箱发货。autonomous 使用正常速度与真实生产计时，只启用模式，不逐次调用任务；用初始箱和首单对话结束后的实物补给验证两批共14个任务、两次发货及耗尽后 Idle。

    godot --headless --path . --script tests/test_worker_unlock_supply.gd

此回归直接加载 Main，玩家通过原有取箱/点焊/发货接口完成第一批（不加速机器），耗尽初始原料后结束既有对话，验证一次性新箱补给及工人自主完成下一批的7个任务；最终仍为 Idle，无重复补给或库存直接增加。

## 第四阶段：点焊启动与成品发货

三个公共入口统一返回是否接受任务，并通过 task_finished(task_type, success, reason) 报告结果：

```gdscript
var worker = $AutoWorker
worker.task_finished.connect(func(kind, success, reason): print(kind, success, reason))
worker.start_loading_task() # 默认 Box / SourceMachine，也可传入 box, source
# 待上一个任务完成之后分别调用：
worker.start_welding_task() # 默认第一台点焊机，也可传入 machine
worker.start_shipping_task() # 默认已持有/可领取的成品箱，也可传入 box
```

调度器可直接使用这三个接口、is_busy()、current_task、cancel_task()、last_task_success/last_task_reason。任务类型为 loading/welding/shipping。忙时新请求返回 false，last_start_error="busy"，不改变当前任务、不冒充当前任务结束；其他不可执行请求产生一次失败结果并释放任务锁。原 start_feeding、is_feeding、cancel_feeding 和 feeding_completed/feeding_failed 仍兼容。任务接口本身只执行一次；第五阶段调度器是否继续派发由自动模式决定。

AutoWorkerProduction.gd 只执行两个有限任务，不决定优先级。点焊机新增 InteractionPoint（机器上方空地，局部 32,-32）。工人检查材料/运行/待输出状态，寻路到该点，抵达后再次检查并调用 try_begin_operation；玩家 E 也调用此入口。它保留既有 68 像素交互距离和 begin_operation 配方。成功启动任务立即结束，工人可以离开，机器自行完成 3 秒加工、消耗 2 电芯、输出 1 电池组，音效/粒子不改。output_blocked 指既有 output_pending 未能排出；没有待输出成品时仍遵守原机器允许启动的规则，不额外改变下游拥塞策略。

发货仅接受 Main.packed_boxes 注册、PackedBox 脚本且含 battery_count=5 的 battery_crate。沿用 PackedBox.pickup_approaches/can_pickup_from 邻格和遮挡检查、拾取音效及持箱动画。取箱时立即隐藏原箱以排除玩家重复领取。走到既有 WorkshopWalls/OutletApproach，朝右并短暂停顿后调用 Main.ship_carried_box(actor)。玩家的 _ship_carried_box() 仍是同一公共入口的包装；箱子注册撤销、携带清除、节点移除、score、ShipmentSound、HUD 和首单徐知夏剧情都在同一个成功提交中完成，没有工人专用计分或剧情。机器/出口不可达、失效、玩家抢先操作或搬运被取消时失败停止；已领取箱子的引用/归属和可视持箱状态保留，清除障碍后可再次 start_shipping_task() 恢复。

**调试：打开 debug/AutoWorkerTasks.tscn，按 F6。** 顶部 A 自动上料、B 自动点焊、C 自动发货可分别提交任务。无材料/无成品会显示失败原因。独立测试场景关闭进场自动上料，不自动启动任何按钮。点击“完整流程（一次）”时，使用新开场景的一个原料箱：上料10电芯，等待真实生产线供料，执行5次点焊启动，等待5个电池组真实进入装箱台，领取并发货，最后停止。所有机器时间、Tick、配方和产量保持原值，既不直接生成成品也不手动推进机器。“取消当前任务”终止测试流程；若箱子已被机器接受则该次入料继续，不能回滚。需要再次完整演示时重新运行场景。

    godot --headless --path . --script tests/test_auto_worker_tasks.gd
    godot --headless --path . --script tests/test_auto_worker_pipeline.gd

tasks 单元测试覆盖三任务互斥、缺料/运行中/待输出/交互格阻塞/节点移除/玩家先启动、四组不能装箱、玩家先取箱、持箱取消与恢复、出口不可达和提交前被占用、重复发货、HUD/音效/首单剧情。单元测试通过实际机器接口建立物料夹具；pipeline 测试不加速、不造料、不手动 Tick/advance_operation，检查真实五次3秒加工、十电芯消耗、一箱发货与原有剧情。玩家回归包含 test_machine_feeding、test_e_interaction、test_welding_automatic、test_shipping、test_first_order_dialogue、test_packing；玩家上料夹具明确关闭 Auto Feed Once，避免与默认自动取箱发生竞争。

## 第三阶段：单次自动上料

AutoWorkerFeeding.gd 是 AutoWorker/FeedingTask 子节点，只协调一次取箱、送到上料位、提交给机器、等待机器完成。不做任务选择，不补箱，不循环。AutoWorker 提供真实原料箱的 can_pickup/pickup_box/release_box 协议，沿用玩家的距离、遮挡与 InletBox.can_pickup_from 规则。取箱时立即隐藏原箱并记录 carried_box_node，玩家不能重复拾取。只接受 raw_material，成品箱不能上料。

动作节奏：拿起箱子后保持原朝向和 Hold Idle 0.45 秒，再移动/转身；到上料位转向输入带后持箱停 0.35 秒，才交给机器。FeedingTask 的 pickup_pause_seconds、turn_pause_seconds 可在 Inspector 调整。暂停使用物理帧计时，随场景暂停一起停止；等待期间仍可取消任务，保留手中箱子，不提前增加库存。机器原有入料动画时长不变。

```gdscript
var worker = $AutoWorker
worker.feeding_completed.connect(func(): print("本次上料完成"))
worker.feeding_failed.connect(func(reason): print("上料失败：", reason))
var accepted = worker.start_feeding($Box, $BuildingLayer/SourceMachine)
# worker.is_feeding() 查询整个任务（包含等待机器入料）。
# worker.cancel_feeding() 取消尚未提交给机器的任务。
```

调用一次后工人自行完成；重复调用返回 false，不覆盖执行中的任务。到位后自动转向 input_position，再调用现有 SourceMachine.accept_box，库存仍由机器在入料动画完成后增加 BOX_CAPACITY=10；不会绕过距离/朝向检查、不会提早或重复增加库存。正常生产可能随即消耗库存，因此运行中的容量不一定停在 10。原料口与上料站位在初始布局都是 (32,288)，正常流程取箱后原地转身即可。

Auto Feed Once 是保留的兼容入口，当前默认关闭且必须已解锁才能执行；正常游戏改由第五阶段剧情解锁后的自动模式调度。Feed Box Path 和 Feed Source Path 默认指向当前原料箱和上料机。独立调试场景由各自调试脚本触发单次任务，避免重复提交或与巡行争抢控制。

打开 **debug/AutoWorkerFeeding.tscn 按 F6**，自动完成一次上料，Output 显示 completed once。选择 FeedingDemo 节点勾选 Demonstrate Carry Walk，会仅在该调试场景把原箱移到 (544,352)，展示持箱绕过设备排返回上料机。正常 Main 不附加调试脚本，不移动原箱。既有点焊/生产仍保持原行为，没有新增自动点焊、发货或调度逻辑。

失败可通过 feeding_failed 或 FeedingTask.last_error 查看：箱子已被玩家拿走、错误物料、机器忙、目标不可达、碰撞卡住、导航被外部命令中断、节点被移除都会停止任务。取箱前失败保留地面箱；取箱后失败/取消保留工人持箱及原节点引用，可再次 start_feeding 同一箱子恢复。交给机器后 cancel_feeding 返回 false，不能撤销机器已经接受的箱子；等待机器完成。移动阶段最多 30 秒，入料等待最多 FEED_SECONDS+2 秒，不无限等待。

    godot --headless --path . --script tests/test_auto_worker_feeding.gd

覆盖原料口完整流程、远处箱子的 hold_walk、一次库存结算、重复提交、玩家先取箱、取消/重试保管箱子、搬运途中上料格封堵及恢复、不可达原料口、忙机器、成品拒绝、可选进场自动执行。配合 test_auto_worker、test_auto_worker_navigation、test_machine_feeding、test_inlet_pickup、test_e_interaction、test_free_movement、test_shipping 回归验证。

## 第二阶段：目标移动

工人复用 Main._find_worker_path 和 AStarGrid2D。项目没有 NavigationRegion2D，新增 NavigationAgent2D 需要额外维护导航网格；当前直接共用 GridOccupancy / GridCollision，四邻接格心路线与机器、传送带、边界碰撞一致。实际移动仍为 CharacterBody2D.move_and_slide，默认速度 160，脚底半径 8×1.2=9.6。目标另做完整脚底形状碰撞检查，不接受过于贴近墙壁或机器边缘的位置。

接口使用世界坐标：

```gdscript
var worker = $AutoWorker
var source = $BuildingLayer/SourceMachine
if not worker.move_to(source.delivery_position()):
    print(worker.last_move_error)
# 后续物理帧自动移动，不要每帧重复提交 move_to。
if worker.has_reached_destination():
    pass # 第三阶段在此验证朝向、箱子、距离，再执行上料。
# worker.stop_moving() 清除目标；worker.is_moving() 查询是否有移动指令。
```

move_to 返回接受/拒绝，拒绝时停止旧路线；is_moving 接受路线后立即为 true。has_reached_destination 只表示成功到达，取消/失败都是 false。提供 destination_reached、movement_failed(reason) 信号和 last_move_error；错误为 navigation_unavailable、blocked_destination、unreachable_destination 或 stuck。近于 0.5 像素的有效目标直接完成，不闪现 Walk；路线行走中布局变化会重新寻路，0.8 秒没有朝下一路点取得进展则停止。动画只在状态改变或未播放时调用 play，支持 hold_idle/hold_walk。

编辑器打开 **debug/AutoWorkerNavigation.tscn 按 F6**：工人依次到 A 原料口 (32,288)、B 点焊机下方 (416,352)、C 装箱台上方 (608,224)，每站停 0.75 秒，最后停止。目标来自现有 Box.pickup_approach、点焊机及装箱机节点，坐标不硬编码。B/C 路段绕过整排设备。场景有 A/B/C 标签，Output 记录到达或失败。可同时操作玩家 WASD/Shift/E/Q，并打开 Debug > Visible Collision Shapes。调试脚本 enabled 默认 false，仅此独立场景启用，非 debug 构建不运行；正常 Main/Game 不巡行。

    godot --headless --path . --script tests/test_auto_worker_navigation.gd

测试覆盖三点到达、每帧脚底不重叠设施/边界、速度上限、动画、到达无抖动、近目标、取消、零速度超时、动态障碍重规划、封闭目标、墙边目标、未登记障碍超时、失败后恢复和上料接近点。机器中心、墙外、被围空格不可达。未登记到占用表的临时物理障碍会阻挡并触发超时，不会自动绕行。调试所选相邻侧若被用户新建设施堵住会失败，不另选其他侧。保留第一阶段工人互不阻挡的设置，没有工人间避让。

source.delivery_position() 提供上料站位（初始布局为 (32,288)）。移动接口本身不调用 accept_box，不操作实际箱子；第三阶段的 FeedingTask 在移动完成后负责验证并提交上料。动态创建的其他工人需同样注入 pathfinder = _find_worker_path，并在导航同步之后连接 occupancy.changed 到其 repath。

## 第一阶段资源复用

`AutoWorker.tscn` 继承玩家 `Worker.tscn` 的节点、SpriteFrames、贴图和脚底碰撞形状，根脚本替换为独立的 `AutoWorker.gd`，不运行玩家输入/交互代码。只读共享资源，不修改原动画或碰撞形状；使用实例独立的 ShaderMaterial 复用 `dash_start_ghost.gdshader` 实现黑白外观。玩家场景、脚本和机器逻辑均不改动。Main 中的实例位于 (480, 160)，默认静止。

保留 `set_move_direction(Vector2)` 直接方向接口（会取消目标导航，长度限制为 1），`stop()` 是 stop_moving 的兼容别名；`move_speed` 为独立速度，`position/global_position` 为独立位置。`set_carrying_box(bool)` 只切换搬箱外观，不转移实际物品，真实取箱由 pickup_box 负责。根据实际位移自动选择 idle/walk/hold_idle/hold_walk，受阻时回到 Idle。碰撞 mask 为设施层 1，layer 为 0，不给玩家和现有生产查询增加障碍。

    godot --headless --path . --script tests/test_auto_worker.gd

覆盖资源复用与材质隔离、玩家按键仍有效、工人忽略按键、两个工人状态独立、四种动画切换、朝向和墙壁碰撞。Godot 中打开 Main.tscn 按 F6，确认黑白工人静止且玩家 WASD/Shift/E/Q 行为正常。可临时添加调用上述接口的控制脚本来验证 Walk 和搬箱外观；停止调用方向接口不会自动停止，需调用 stop()。

# 生产订单 HUD

UI/OrderHUD 是 CanvasLayer 下独立的 Control 场景，按 viewport 大小等比缩放，固定左上角。OrderHUD.tscn 的图标、箭头、文字和五个绿色填充块均为独立节点；所有 Control 都使用 MOUSE_FILTER_IGNORE。TextureRect 使用 LINEAR 过滤、KEEP_ASPECT_CENTERED，AtlasTexture 开启 filter_clip，避免采样相邻元素。旧 ScoreLabel 仅隐藏保留兼容查询；操作说明移到屏幕底部，交互提示放在订单面板下方。

OrderHUD.png 为 1640×842 RGBA。依据 alpha 内容分离 AtlasTexture 区域（x,y,w,h）：面板 (7,15,1030,667)，电池组 (1304,77,197,201)，箱子 (1259,304,292,249)，出货口 (1210,596,242,161)，箭头 (1491,617,123,112)，空进度条 (54,722,469,112)，绿色块 (579,722,106,113)。图集原有标题字样由 TitleCover 遮盖，再由 Title Label 动态绘制；其余文本也全部使用 Label。

OrderHUD.gd 是只读展示，不维护独立计数：交付读取 score，装箱读取 PackingMachine.battery_count；packed_boxes 中存在成品箱时（包括已拾取的隐藏节点），展示装箱完成 5/5。订单完成后保持 1/1 和 5/5。每个生产 Tick 后、成功发货时及正常画面更新时刷新。target_boxes、delivered_baseline 为未来多箱订单预留展示参数，不改变现有订单判定。

    godot --headless --path . --script tests/test_order_hud.gd
    godot --path . --rendering-method gl_compatibility --resolution 1152x648 --script tests/test_order_hud.gd -- --preview

覆盖开始 0/1、0/5，实际进料 1/5、3/5、5/5，点焊不增加装箱进度，拾箱仍 0/1，成功 E 交付变 1/1，首单对话仍触发；检查全部控件鼠标穿透、相机独立、800×600/1920×1080 窗口适配和多箱目标配置。预览为 tests/order-hud-initial.png、order-hud-1.png、order-hud-3.png、order-hud-packed.png、order-hud-delivered.png。

# 首单完成剧情

Main._ship_carried_box 在移除成品箱、增加得分、播放发货音效并更新 HUD 后调用 _try_first_order_dialogue。SceneTree 根节点的 refactorio_first_order_story_started 标记在启动对话前写入，保证同一游戏运行流程只播放一次（包括重新实例化车间）；重新启动游戏重置。未成功交付和仅装箱不会触发。

六句文本复用 DialogueUI 的 name/job_title/text 字典。主角句显示“主角”，徐知夏立绘在整段剧情持续播放。复用 active_changed 输入锁，禁止移动、点焊、拾取、放下和发货，结束后恢复；保持现有开场方式，不暂停场景树，不生成工人或新订单。

FemaleAssistantHappy.tres 按目录文件名顺序引用 FemaleHappy/0002.png～0073.png，共 72 帧、720×1080，与 Idle 画布尺寸相同。沿用 Idle 的 SpriteFrames 资源方式，18 FPS、不循环。DialogueUI.start_dialogue(lines, opening_frames) 的可选第二参数指定单次开场动画；第一句立即显示第一帧，经过 4 秒独立切到循环 Idle，切句不重置计时。统一沿用原 TextureRect 布局、缩放和透明边缘 shader。快速结束对话会清除开场动画，普通对话仍默认播放 Idle。

    godot --headless --path . --script tests/test_first_order_dialogue.gd
    godot --path . --rendering-method gl_compatibility --resolution 1152x648 --script tests/test_first_order_dialogue.gd -- --preview

验证交付后触发、首帧和六句文本、独立切换 Idle、不重播、快速推进、控制锁定/恢复、后续订单正常计分、同流程场景重建不重播，以及动画切换几何不变。预览保存 tests/first-order-happy-preview.png。

# 发货机装箱

Main/BuildingLayer/SinkMachine 使用 PackingMachine.gd。电池组沿现有传送带进入发货格，到达后调用 accept_battery，battery_count 每个只加一，PackingProgress 显示 0/5～5/5。满五个后由 try_pack 请求在右侧 (10, 4) 输出格创建一个 PackedBox；成功才扣除五个。输出格必须有传送带，且没有散件、可见箱子或人物；堵塞时保留 5/5，后续电池组等待，不重复计数。每次生产 Tick 重试，解除堵塞后仅生成一箱。

成品箱复用 BoxFront.png、Worker 的持箱动画、拾取音效和 E/鼠标拾取；PackedBox.gd 提供从可达邻格拾取带面箱子的接口。Main 统一查找原料箱和成品箱。按 Q 放到面前相邻空地（或未占用的装箱输出带），复用同一箱子节点，箱内五个电池组及类型元数据不变。对话锁定、格子占用或出界时拒绝放下。成品箱不会自动随传送带移动；右侧出货口接入 E 发货，见下文。SourceMachine 拒绝 battery_crate，避免把成品箱重新变成原料。

**仅将装箱机生成的成品箱交到右侧出货口时加 1 分。** 电池组进入机器、装箱、拾取及普通地面放下均不计分。携带成品箱站在出货口内侧 (11, 4) 格、面向右侧按 E，显示“E 发货（+1）”。校验 packed_boxes 注册、PackedBox 脚本、battery_crate 类型及五个电池组内容；原料箱或未注册箱子拒绝发货并保留在手中。成功后先清除持箱和注册状态，再从场景移除箱子，更新 ScoreLabel 并播放 ShipmentSound；重复按键不会重复计分。

    godot --headless --path . --script tests/test_packing.gd
    godot --path . --rendering-method gl_compatibility --resolution 1152x648 --script tests/test_packing.gd -- --preview

覆盖五个装一箱、输出堵塞连续重试、后续原料等待、解堵后单次输出、点击/E 拾取、Q 放下再拾取、禁止重复放下、禁止成品投料和分数不重复增加。预览 tests/packing-preview.png 展示已输出一箱、下一批 5/5 堵塞等待的状态。

# 模块化车间墙壁

Main.tscn 实例化 WorkshopWalls.tscn；编辑器与运行时均由 WorkshopWalls.gd 按网格生成三面墙，下方不生成墙壁。Inspector 可设置 Grid Size、Cell Size、Inlet Row、Outlet Row；Main 启动时使用实际地板尺寸及现有输入带、终点机所在行覆盖配置。

墙体位于 768×512 地板外缘，不占用建造网格。直墙按一格墙厚等比缩放后重复，末段通过 Sprite2D.region_rect 裁切。门宽三格，货口高两格，右口水平镜像；所有 Sprite 保持宽高比。相机按墙体与货口实际外缘计算最紧取景，在完整显示车间的前提下等比放大，底部贴齐窗口；HUD 叠在场景上，不额外留白，宽高比不一致时保留必要的侧边或顶部空隙。

ExitApproach、InletApproach、OutletApproach 提供出入口定位。现有流程只有 Intro → Main，没有返回仓库并保留工厂状态的逻辑，所以顶部出口不触发场景切换。入料箱位于地图外 (-1, 4) 格，脚底坐标 (-32, 288)，通过 InletBox.gd 提供特殊拾取接口：人物在内侧 (0, 4) 格按 E 取料，或点击箱子寻路到内侧格中心后拾取。仅该入口箱子允许跨地图边界拾取，仍检查内侧设施遮挡、距离、对话锁和持箱状态；地图外不能走入、铺带或拆除。箱子移回地图内时恢复普通地面拾取规则。不自动补货；出货口支持成品箱 E 发货。上料机容量、点焊缓存及传送带逻辑保持原状。人物继续使用 GridCollision 的四边边界（下方只有不可见地图边界，没有墙壁 Sprite）。

    godot --headless --path . --script tests/test_inlet_pickup.gd

验证地图外点击寻路拾取、内侧 E 拾取与投料、隔行/远距离/对话/设施遮挡拒绝，以及人物仍不能走出地图。

    godot --headless --path . --script tests/test_workshop_walls.gd
    godot --path . --rendering-method gl_compatibility --resolution 1152x768 --script tests/test_workshop_walls.gd -- --preview

检查多种网格大小、等比缩放、末段裁切、无下墙、无地板侵占、货口行对齐和重复重建。预览保存到 tests/workshop-walls-preview.png。手动 F6 运行 Main.tscn，调整窗口宽高，检查三面墙完整可见；WASD/Shift 靠墙、E 拾箱投料和点焊继续使用原有交互。

# Intro 仓库场景

徐知夏配音使用 DialogueUI/Voice 独立 AudioStreamPlayer，每句通过 voice: AudioStream 显式关联资源。开场为 Intro00；成功分支为 Intro01、Intro02、主角静音、Intro06；未整理分支为 Intro03、主角静音、Intro04、Intro05、主角静音、Intro06。
换句先停止上一句，关闭、隐藏或移除 UI 也停止语音；语音播完仍等待点击/空格，不自动推进。不操作背景音乐或 SFX 播放器，音量可在 DialogueUI.tscn 的 Voice 节点调整。

    godot --headless --path . --script tests/test_dialogue_voice.gd

配合 test_intro_branches.gd 验证实际分支的音频引用、播放状态、主角静音及 Main 切换。手动试听：F5 分别走成功和未整理分支，快速换句检查无重叠，停留一句直到语音结束确认 UI 不自动推进。

剧情状态：INTRO → WALKING → BRANCH_DIALOGUE → TASK_STARTED。放回箱子成功后立即进入成功分支（4 句）；未放回时进入右端 WorkshopEntrance 区域则进入未整理分支（6 句），包括仍拿着箱子的情况。两个分支只选一次，对话期间锁定移动和拾放、停止跟随并朝向玩家。分支结束进入 TASK_STARTED，自动加载 Main.tscn。

手动测试（每种情况重新 F5）：
- 成功：结束开场，靠近散落箱子按 E 拾取，到上方中间托盘缺口按 E 放回，立即出现“看来我的眼光不错……”；推进全部 4 句后进入 Main。
- 未整理：结束开场，不放回箱子，沿通道走到最右端，出现“厂长先生，刚才地上那个箱子，你就这么放过它了？”；推进全部 6 句后进入 Main。
- 拿起未放回：拾取后直接向右走到通道末端，应同样进入未整理分支。

    godot --headless --path . --script tests/test_intro_branches.gd

自动检查三个场景、逐句原文、状态转换、互斥、防按键重复、对话锁定和 Main 实际加载。

徐知夏在开场结束后启用跟随，默认与玩家保持约 52 像素距离；走近时减速，玩家靠得过近时退让。沿用 FemaleAssistant 节点、FemaleAssistantWalk.tres、FemaleCharacterIdle 图片及 GridDepth 排序，Walk/Idle 尺寸和脚底基准一致。只有左右素材，竖直走动保留最近的水平朝向。
DialogueUI.active_changed 会让她停下并面向玩家；对话结束后按 follow_enabled 剧情状态恢复。可在 FemaleAssistant 的 Inspector 调整 Follow Distance、Minimum Distance 和 Move Speed。使用简单直线跟随和脚底碰撞扫掠，遇托盘阻挡时停步，不自动绕路。

    godot --headless --path . --script tests/test_assistant_follow.gd

手动验证：F5 结束开场后，按 D 前进、停下、左右转向并走近徐知夏，观察跟随间距、朝向和 Walk/Idle；再拾取并放回地面箱子，确认交互保持正常。

F5 启动项目或打开 Intro.tscn 后按 F6，自动播放新厂长与徐知夏的两句开场对话。期间通过 Worker 现有输入锁禁止移动，不暂停场景树。鼠标左键完整点击或 Space 推进；结束后显示“按 WASD 向右移动，前往生产车间。”并进入 WALKING，等待整理箱子或到达右端触发分支。
走近散落箱子会显示 E 拾取箱子，按 E 沿用 Worker 的 48 像素距离、遮挡检查、持箱动画与音效；拾取后移除地面箱子碰撞，手持图片换为 assets/Boxes/BoxFront.png，保持原手持宽度并等比缩放。场景沿用现有资源，参考图中的灯光、大门和管线因无对应素材省略。
FloorLayer、DecorationLayer、Walkway、Cargo、FemaleAssistant、Worker 均为可编辑场景节点。上下各五组托盘，上排中间为五箱托盘，另有一个斜放单箱；货箱底部和房间边缘有碰撞。Camera2D 等比容纳完整 768×432 构图。

    godot --headless --path . --script tests/test_intro.gd

拿着散落箱子，从通道走近上方中间托盘的右侧缺口（48 像素内）后，提示变为“E 放回箱子”。按 E 清除持箱状态，将五箱托盘替换成 Boxes6.png，并保持托盘宽度、底部位置和碰撞不变；禁止远距离、从背面、对话锁定期间或按键重复触发放回。完成后不能重复放入。

图形模式加 -- --preview 保存 tests/intro-preview.png。

# 剧情对话框

F6 运行 Main.tscn，按 **T** 播放徐知夏的两句测试对话；旧的 Game.tscn 可单独 F6 运行，完成原有开场后再按 T。
空格每次按下前进一句，长按不会连跳；最后一句结束后隐藏并恢复操作。Main 的 Dialogue Test Enabled 可关闭临时入口。
DialogueUI.tscn 使用 CanvasLayer 110，复用 DialogUI.png 和 FemaleEnter 的最后一帧，无新增美术。
姓名、职位、正文、提示均为独立控件；以背景原始尺寸等比缩放并贴底，立绘在背景后方独立显示。

TutorialManager 接入示例（Main 已连接输入锁信号）：

```gdscript
var dialogue = main.get_node("DialogueUI")
if dialogue.start_dialogue([
    {"name": "徐知夏", "job_title": "厂长助理", "text": "下一步教学内容"},
]):
    await dialogue.dialogue_finished
```

每句可另传 portrait: Texture2D；缺省使用徐知夏立绘。空队列、格式错误或播放中再次调用返回 false。
在其他关卡复用时连接 active_changed(active) 到该关卡的玩家输入锁；UI 不依赖 Main，也不修改 SceneTree.paused。
锁定时清除待执行移动/拾取/投料、建造手势，并禁止启动新的点焊；已启动的机器自行加工，关闭后恢复接受新操作。
现有 Game/OpeningPortrait 的旧开场暂停逻辑保留，与新对话框分离。

    godot --headless --path . --script tests/test_dialogue.gd

加 -- --preview 可在图形模式保存 tests/dialogue-preview.png。测试覆盖多句切换、防长按、信号、输入屏蔽/恢复、加工取消和窗口缩放。

# 开场立绘

使用 F6 运行 Game.tscn：玩家保持初始位置，女性助理从画面左侧外走到玩家左侧，随后播放 FemaleEnter 目录中的 54 张 PNG。项目 F5 默认运行新的 Intro 走廊开场。
助理使用 FemaleCharacterWalk 的 6 帧循环，到达玩家旁边后切换为 FemaleCharacterIdle/FemaleCharacterIdle.png 静态待机。Idle 按 Walk 站稳帧的实际人物高度和脚底基准对齐，补偿两套图片不同的透明留白；Game 节点可调整 Assistant Speed、Assistant Height 和 Walk Fps。入场期间冻结游戏并屏蔽点击，到达后沿用立绘点击关闭流程。关闭后助理留在场景中并保持 Idle。
OpeningPortrait.tscn 的 Frames Per Second 默认 12，可在 Inspector 调整。
入场动画只播放一次，随后自动循环 FemaleIdle 的 49 帧待机动画；播放中或结束后点击鼠标均可关闭。
开场立绘与对话框共用 FemaleAssistantIdle.tres，默认 12 FPS，可在该资源中调整 Speed。
对话框显示时循环待机，切换句子不重启动画，关闭后停止推进；显式传入 portrait 的其他人物仍显示其静态立绘。
开场期间暂停关卡，完整吞掉关闭用的鼠标按下/释放，再恢复游戏。
Main.tscn 仍是独立关卡，直接运行它可跳过开场，现有关卡测试不受影响。

    godot --headless --path . --script tests/test_opening_portrait.gd

检查帧序列、入场转待机、待机循环、暂停/恢复、点击跳过和建造手势隔离。

# 转弯传送带回归检查

在项目根目录运行（把 godot 替换为本机 Godot 可执行文件路径）：

    godot --headless --path . --script tests/test_corners.gd

检查八种有向 90° 转弯、入口/出口位置、货物跨格连续性、相向传送带、
顺时针旋转，以及修改/删除上游后的可视节点刷新。失败时返回退出码 1。

渲染八种弯道并保存 tests/corners-preview.png：

    godot --path . --rendering-method gl_compatibility --resolution 900x600 --script tests/test_corners.gd -- --preview

游戏内：左键拖动铺设 L 形路径，松开后自动生成弯道；单击控制人物移动，不放置或旋转传送带，
右键删除。多个上游汇入时，优先保留正后方的直线输入，否则选择一个侧向输入；
当前尚未实现专门的合流建筑。

实现使用原始 BeltRing.png：遮罩固定在圆心朝向格子内部的象限，
仅旋转纹理采样；逆时针转弯镜像箭头。径向映射让环的中心线和宽度匹配直线带。

## 人物移动

Dash 起步时额外保留切换前的 Idle/Walk/持箱动画当前帧：灰色残影不透明度 0.3，原地停留 0.06 秒后用 0.16 秒淡出。保留原来的朝向、缩放和视觉中心，位于真人后方；与沿途 Dash 姿势残影、起步扬尘独立。Inspector 的 Dash Start Ghost Opacity / Hold / Fade 可调整效果。

    godot --headless --path . --script tests/test_dash_start_ghost.gd

检查起步仅生成一次、保留切换前动画帧/方向/变换、灰度材质、停留淡出、对话锁定和中断后清理。手动验证：移动中点按 Shift，起点应短暂留下灰色 Walk 姿势，沿途仍为原来的 Dash 残影。

Dash 开始时在脚底生成一次 DashDustEffect.tscn：Dust0 主尘团加三个 Dust1/Dust2 次级尘团，沿冲刺方向的反向扩散并略微上飘。主尘团以素材基础缩放的 0.9 倍开始，放大到 1.15 倍，透明度从 0.85 在 0.28 秒内降到零；次级尘团略随机散开，所有 Tween 结束后删除整个特效。场景内可调整基础尺寸，脚本的 Duration、Drift Distance 可调整时长和飘散距离。特效为世界节点，不跟随玩家；跨行时仍保持在真人后方，暂停时也可完成清理。

    godot --headless --path . --script tests/test_dash_dust.gd

检查成功触发一次、无方向/对话/冷却不触发、八方向反向扩散、放大淡出、世界位置固定、层级和暂停后清理。手动验证：结束对话后向八方向 Dash，观察起步脚下的一次爆尘；持续按 Shift 不应连续扬尘。

冲刺残影：每 0.05 秒复制当前 Dash 帧到世界父节点下的独立 Sprite2D，保留世界变换、朝向与视觉中心；初始透明度 0.55，以 Tween 在 0.22 秒内淡出并删除。Inspector 可调整 Afterimage Interval、Afterimage Opacity、Afterimage Fade Duration。残影始终在真人后面，不包含碰撞/交互组件。冲刺结束、对话中断或本次冲刺发生碰撞后停发，已有残影继续清理（包括场景暂停时），不修改冲刺本身的碰撞或滑墙行为。

    godot --headless --path . --script tests/test_dash_afterimage.gd

检查八方向、带缩放/偏移父节点下的世界变换、0.05 秒生成间隔、淡出与删除、跨行遮挡排序、碰撞/对话/正常结束停发，以及工人删除和暂停后的清理。手动验证：在 Intro 对话结束后向八方向冲刺，再冲向墙壁；应看到固定在沿途、逐渐淡出的残影，真人始终清晰且不被残影盖住。

按住 WASD 移动时新按下 Shift，沿开始时的归一化方向以 3 倍速度冲刺 0.2 秒，同时显示 WorkerDash.png；途中松手或换方向不会改变冲刺方向。结束后冷却 0.35 秒，冷却期间正常移动；长按不重复，期间再次按下不续时。Inspector 的 Dash Speed Multiplier、Dash Duration、Dash Cooldown 可调整这三个参数，位移和姿势共用持续时间。沿用 move_and_slide 碰撞；冲刺取消旧寻路，期间忽略新的寻路请求，结束后可重新点击寻路。结束后恢复当前 Idle/Walk、持箱或操作动画；对话、暂停或禁用节点立即终止冲刺并进入冷却，恢复后不续冲。
Dash 按身体比例等比缩放，默认使用 Walk 节点缩放的 0.9 倍（Inspector 的 Dash Sprite Scale Multiplier 可调整），前倾后的显示高度约为 Walk 的 82%。同步下移 Sprite 中心以保持脚底基准，结束后恢复原缩放和位置；左右翻转沿用原逻辑。

    godot --headless --path . --script tests/test_dash.gd
    godot --headless --path . --script tests/test_dash_motion.gd

检查 Shift 绑定、移动触发、时长、动画优先级、长按防重复、尺寸/脚底/朝向、持箱恢复、对话与暂停锁定；真实物理帧检查八方向各 96 像素位移、锁方向、墙体碰撞、寻路优先级和结束后冷却。手动验证：分别向左右移动并点按 Shift，途中松手应保持冲刺至结束再回 Idle；冲向机器不能穿过，持箱时箱子应保持可见。

Worker.tscn 可在场景编辑器中调整初始位置，Worker.gd 的 move_speed 可在 Inspector 中调整。
人物使用 WorkerWalk.png 的四帧行走动画，静止时切换至 WorkerIdle.png。
WASD 控制八方向连续移动，斜向等速，松手可停在任意位置；按 WASD 会取消原先点击路线及待执行拾取/投料。
鼠标点击仍使用 AStarGrid2D，从当前任意位置寻路到目标格中心。
两种控制均通过 CharacterBody2D 的 MOTION_MODE_FLOATING 和 move_and_slide() 移动，沿障碍边缘滑动。
人物脚底圆形碰撞体在 Worker.tscn 配置。设施为物理层 1，人物为层 2、检测层 1；碰撞体不接管鼠标点击。
GridCollision.gd 从统一占用表同步设施碰撞和地图边界，机器、输入带、普通传送带不可通行，油污及警戒线等装饰不阻挡。
新增或移动设施时禁止与人物脚底碰撞体重叠（包括人物跨格边缘的情况）。

    godot --headless --path . --script tests/test_worker.gd

检查点击与拖拽分流、地图外释放、移动、转向和到达后切换 Idle、静止时不重置动画进度。
添加 -- --preview 可在有图形渲染的运行中输出 tests/worker-preview.png。
## 箱子拾取

Main 场景的 Box 节点是可点击箱子，可以在编辑器中调整位置。
单击箱子后，人物走到箱子左右较近的一侧，距离 32 像素时拾取；
途中点击其他地面会取消拾取。拖动箱子不会触发拾取或铺设。
拾取后地面箱子隐藏，人物手边显示箱子，使用 hold_idle / hold_walk。
WASD 走到箱子附近（48 像素内且未被设施隔开）时显示 E 拾取箱子，可直接按 E 拾取。
持箱走到 S1 输入带左侧格、距离输入带中心不超过 72 像素时显示 E 投料；按 E 自动朝右并投放，无需对齐格心。
从其他方向或远处按 E 不投放，也不自动寻路。鼠标点击拾取和投料仍保留；空手靠近点焊机仍用 E 操作。
WorkerHoldIdle.png 为单帧姿势，WorkerHoldWalk.png 为四帧动画。
搬箱后点击上料台输入带，工人寻路到输入带左侧并朝右投放，箱子进入机器后增加 10 点容量。
test_worker.gd 同时检查拾取距离、取消拾取、持箱动画和左右朝向。

## 点焊机

点焊改为单次按 E 启动，机器自己的 _physics_process 推进 3 秒加工。复用 cells、processing、output_pending、elapsed，不增加状态机。原料不足时按键不预约启动；每批准备好后需要重新按 E，绝不连续自动加工。松开 E、离开或进入对话不取消已启动的机器，也不占用玩家的交互状态，玩家可以继续 WASD、寻路、拾箱、放下或操作其他设备。

    godot --headless --path . --script tests/test_welding_automatic.gd

Main.tscn 中的 WeldingMachine 位于 (6, 4)，替换原有一格传送带。
机器显示高度与其他机器一致，为 1.95 格，逻辑占用一格。左侧接收朝右输送的电芯，缓存最多两个。
工人空手靠近机器（距格心不超过 68 像素），仅在原料足够且空闲时显示“E 点焊”；按一次即开始。加工期间显示“点焊中 x.x / 3 秒”和现有进度条、火花及脉冲音效，不显示 E 提示。
3 秒完成后只消耗两个电芯，停止普通火花和脉冲音效，播放完成火花和完成音效，生成一个待输出电池组。
右侧必须有传送带且出口无物品才能输出；否则成品留在机器内，禁止再次开工。

- 编辑器：移动或复制 WeldingMachine.tscn 实例，放在 BuildingLayer 下并对齐 64 像素网格。
- 游戏中：鼠标指向空格按 B 放置；指向点焊机按 M，再点击空格移动，Esc 取消。W 用于人物移动。
- 右键拆除空机器；有原料、成品或正在加工时不允许拆除，以免丢失物品。移动会取消加工，但库存随机器保留。
- WeldingMachine.gd 管理加工和库存，WeldingInteraction.gd 单独管理玩家距离、提示和按键。未来 AI 可调用 begin_operation；后续由机器自动计时，勿额外推进时间。

    godot --headless --path . --script tests/test_welding.gd

测试覆盖输入方向和种类、满载阻塞、E 重复按键、三秒自动加工、松键及离开不中断、出口堵塞、库存保护、移动/拆除以及整条生产线的原料守恒（10 电芯 → 5 电池组件）。
test_machine_feeding.gd 临时把点焊机位置恢复为传送带，只验证原有上料台产出十个电芯的功能。

## 自由移动与碰撞回归

    godot --headless --path . --script tests/test_free_movement.gd

检查八方向等速、任意坐标停留、设施阻挡、沿边滑动、地图边界、点击/手动切换、动态增删/移动碰撞体、禁止在人身上建造及搬箱动画。
人物相关测试使用 physics_steps.gd 等待真实物理帧，以验证 move_and_slide，而非用一次大 delta 跳到终点。

    godot --headless --path . --script tests/test_e_interaction.gd

检查 E 就近拾取、隔墙拒绝、任意坐标左侧投放、自动朝右、重复按键不重复上料，以及 E 点焊兼容。

## 点焊火花

WeldingMachine.tscn 的 SparkOrigin 对齐焊接窗口中心，其下 WeldingSparks 和 CompletionSparks 是固定的 GPUParticles2D 节点。
普通火花每次 8 粒，大小 6–9 像素，寿命约 0.224–0.28 秒；完成火花 18 粒，大小 6–10.5 像素，寿命约 0.28–0.4 秒。
内置 6×6 白色 GradientTexture2D 和 ParticleProcessMaterial 生成白→黄→橙红→透明的小方块；无外部粒子图片。
Inspector 可调整两个发射器的 amount、lifetime、速度、尺寸和颜色梯度，以及机器的 spark_interval（默认 0.30 秒）。
火花直接由 begin_operation、advance_operation 的真实加工状态触发，不使用独立输入检测或加工 Timer；取消后不再触发，但已发射粒子自然消失。
机器 Sprite 本身有烘焙火花；动态粒子提高飞散速度并延长明亮阶段，使普通爆发覆盖约 30–75 像素半径，完成爆发可达约 112 像素，不增加光晕。

    godot --headless --path . --script tests/test_welding_sparks.gd

可选 GPU 渲染预览（保存普通/完成两张 PNG）：

    godot --path . --rendering-method gl_compatibility --resolution 1152x768 --script tests/test_welding_sparks.gd -- --preview

## 操作音效

五个 WAV 通过场景内固定 AudioStreamPlayer 播放，统一送入 SFX 总线；背景音乐仍使用 Master。
Worker/PickupSound 与 Main/BuildingLayer/SourceMachine/InsertSound 在成功拾箱、投料时播放（-6 dB）。
WeldingMachine/PulseSound（-10 dB）与普通火花共用触发函数，CompleteSound（-6 dB）仅在加工完成时播放。
Main/ShipmentSound（-10 dB）在 score 增加的结算分支播放，进入发货格时不播放。
所有节点的 Volume dB、Pitch Scale 和 Bus 可在 Inspector 调整；Max Polyphony 为 1，防止重复脉冲叠加。

    godot --headless --path . --script tests/test_sfx.gd

检查失败操作静音、成功操作播放、重复调用不重播、火花间隔/取消/完成/下一轮加工，以及发货进入与实际结算的区别。
手动试听：拾箱投料、点按 E 启动点焊后松开并离开、完成下一轮加工、等待产品结算；确认音效与事件同步、相对背景音乐音量适中。

## 出货计分验证

    godot --headless --path . --script tests/test_shipping.gd

检查电池组/电芯不计分、原料箱拒绝且不丢失、未注册同类型箱子拒绝、正确成品箱只加一分、同帧 UI 更新、节点移除和释放、重复/长按/对话/错误位置拒绝。加 -- --preview 可保存 tests/shipping-preview.png。
## 三条产线的工人自动化测试

在 Godot 中打开 `WorkerAutomationTest.tscn`，按 F6。上、中、下三条线分别位于第 1、4、7 行（从 0 开始），共用原有进料口和出货口。一个工人按发货、点焊、上料的优先级服务三条线。

测试场景中，玩家或工人取走入口原料箱后会补充独立的新箱；已拾取的箱子仍归拾取者所有。正常 Main 不启用补给，也不增加产线。机器配方和生产时间保持原样。

    godot --headless --path . --script tests/test_worker_automation_scene.gd

测试按正常时间等待三条线各自产生成品箱并完成至少三次发货，随后关闭自动模式，检查当前任务安全完成及正式 Main 的剧情解锁条件。运行可能需要数分钟。

    godot --headless --path . --script tests/test_three_line_interaction.gd

另行验证玩家逐条投料、每次取箱后的补给、玩家与工人不能重复领取，以及已消耗箱子的清理。

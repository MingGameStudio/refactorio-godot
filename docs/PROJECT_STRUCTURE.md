# 项目目录与开发入口

本次仅整理目录和资源引用，不改变游戏逻辑、场景节点名、NodePath、信号连接、订单数据或美术表现。完整移动清单见 [FILE_MOVES.md](FILE_MOVES.md)，测试命令见 [TESTING.md](TESTING.md)。

## 目录职责

```text
refactorio-godot/
├── project.godot                 # 项目设置与启动场景
├── default_bus_layout.tres       # Godot 按约定加载的默认音频总线
├── icon.svg                     # 项目图标，保持根目录约定
├── assets/                      # 保持现有美术与音频分类
│   ├── Animations/              # 人物帧图、SpriteFrames（含历史立绘）
│   ├── models/                  # 当前 3D 模型及制作源文件
│   ├── audio/                   # 音效、音乐和历史配音
│   ├── UI/                      # 标题、订单界面、任务标记素材
│   ├── materials/workshop/      # 车间材料和对应 Shader
│   └── shaders/                 # 保留的独立 UI / 2D Shader
├── scenes/
│   ├── main/                    # TitleScreen、HD2DVisualTest 正式入口
│   ├── machines/                # 点焊机基础场景和 SmartCrate 生产配置
│   ├── logistics/               # 箱子、搬运底座、放置点、物料投递点
│   ├── characters/              # 当前玩家和徐知夏
│   ├── environment/             # 霓虹招牌、环境灯光、踢脚线
│   └── ui/
│       ├── task_order/          # 订单界面、HUD、BatteryOrder 配置资源
│       └── *.tscn               # 保留的独立对话与立绘组件
├── scripts/
│   ├── main/                    # 标题、标题音频、车间装配逻辑
│   ├── machines/                # 点焊状态与加工流程
│   ├── logistics/               # SmartCrate、输送、放置与供料
│   ├── characters/              # 玩家运动/持物、NPC 接单和结算
│   ├── environment/             # 霓虹招牌控制
│   ├── ui/                      # 订单 UI、资源数据类、对话与立绘
│   └── grid/                    # WorkshopGrid 3D 逻辑网格与调试视图；保留旧 2D 工具
├── tests/                       # 六个当前自动化测试入口
│   └── .runtime/                # 本地截图/日志，Git 忽略，Godot 不扫描
├── docs/                        # 目录、测试、物流、订单 UI、素材来源和审核
├── tools/blender/               # Blender 资源生成工具
├── artifacts/                   # 模型制作产物与历史版本，未删除
├── references/                  # 美术参考，未删除
└── legacy_2d/                   # 隔离的旧 2D 参考源码，不是运行入口
    ├── .gdignore
    ├── debug/                   # 历史自动化演示
    ├── tests/                   # 历史 2D 测试及原说明
    └── recovery/                # 四份 Main.tscn*.tmp 恢复备份
```

assets 还保留原有 Backgrounds、Videos、Worker 等分类；未重新命名动画帧目录或图片。空的编辑器辅助目录不是本次删除对象。

## 正式运行与依赖

`project.godot` → `scenes/main/TitleScreen.tscn` → `scenes/main/HD2DVisualTest.tscn`。

- 标题通过 `scripts/main/TitleScreen.gd` 的 GAME_SCENE 常量切场景。
- 车间实例化 characters 下的 Player3DTest、XuZhixia3D，以及 machines 下的 SmartCrateWelder3D。
- SmartCrateWelder3D 继承同目录 SpotWelder3DTest，引用 logistics 场景和 Conveyor3D 脚本。传送带目前是设备场景内的节点，没有为目录整理额外拆出独立场景。
- RawMaterialDelivery3D 接收接单信号，实例化 SmartCrate。箱子继承 CarryableItem3D，复用玩家持物逻辑。
- NPC 使用 `scenes/ui/task_order/BatteryOrder.tres`，资源脚本为 `scripts/ui/TaskOrderData.gd`；界面和 HUD 仍放在订单场景目录。
- XuZhixia3D 继承玩家脚本和场景的关系不变。所有节点名、相对 NodePath、信号连接保持原样。
- RawMaterialCrate3D 是保留的兼容场景，仍被搬运测试使用。

文件名含 Test 的 HD2DVisualTest、Player3DTest 和 SpotWelder3DTest 当前都是正式依赖。本次用目录明确职责，避免同时改名扩大迁移范围。

## AI 辅助开发约定

1. 从本说明和 project.godot 确认实际入口，再阅读对应模块；不要以文件名中的 Test 判定是否废弃。
2. 场景放 scenes/模块，运行逻辑放 scripts/模块，测试放 tests；模块级目录足够时不增加层级。
3. 移动脚本和 Shader 时一并移动原 .uid，保留场景/资源的 UID；移动导入型资源时检查 .import 的源路径和设置。不要手动修改 .godot 缓存来代替源码引用更新。
4. 同时检索 ext_resource、extends、load/preload、切场常量、导出 PackedScene、测试路径和文档。仅搜索场景引用不足以证明资源未使用。
5. 本地截图进入 tests/.runtime；其中 .gdignore 随项目保留，其他输出不提交。
6. 不运行或重新启用 legacy_2d 作为当前功能；如需迁移自动工人，先阅读存档说明并重新对接新系统，不能简单移除 .gdignore。
7. 跨模块整理后执行 TESTING.md 中全部六组测试。

## 历史遗留与暂不处理内容

- 上一次清理删除的旧 Main、Worker、设施和专用素材保持删除状态，本次没有恢复它们。Git 工作区中这些既有删除不属于本次新删除。
- legacy_2d 的旧 AutoWorker、演示和测试代码原样保留；旧 res:// 路径是历史快照，有缺失依赖，不能直接运行。本次仅更新存档 README 中当前入口的导航。
- 四份 Main 场景临时备份移入 legacy_2d/recovery，内容未改，恢复价值尚未确认。
- DialogueUI、OpeningPortrait 及其动画资源是保留组件，当前主流程未引用；它们仍保持资源引用完整，没有作为废弃内容删除。
- scripts/grid 中的旧 2D 占用、碰撞和深度工具保持原样；新增的 WorkshopGrid 是独立 3D 逻辑网格，见 [WORKSHOP_GRID.md](WORKSHOP_GRID.md)。旧灰度 Shader 和配音资源也保留。
- assets/Box.png、WorkerSprites/WorkerWalk0、WorkerInteract/WorkerWork 动画、FinishedTask/OngoingTask 图标，以及 .blend1 和制作版本的用途仍待确认；本次未删除。
- RESOURCE_AUDIT.md 保存历史审核与清理记录，其中历史旧路径不代表当前目录；请以本文件和 FILE_MOVES.md 为当前导航。
- ORDER_UI.md 部分文字来自早期 UI 开发阶段，功能现状以 LOGISTICS.md 及当前测试为准；本次不借目录整理改写功能规格。

## 整理后验证（2026-12-05）

- 对照整理前 533 份脚本、场景、资源、UID、导入设置和恢复备份，内容差异仅为预期的路径替换；存档源码和恢复备份保持原内容。
- 当前有效资源的 res:// 引用检查：0 个缺失；排除已明确隔离的历史存档和本地运行输出。
- Godot 4.7.2 编辑器导入完成，退出码 0。同步本地已打开文件记录后，没有旧路径的资源加载错误。
- 六组测试全部通过、退出码均为 0：标题启动与切场景、标题音频、移动与碰撞、搬运、NPC 接单交互、SmartCrate 完整订单/生产/物流。
- git diff --check 通过。
- 已知限制：本机编辑器仍输出此前存在的 Safe save failed 提示；标题音频测试退出时仍输出 2 个 ObjectDB 实例和 1 个资源未释放提示。测试断言通过，这些既有提示未在本次目录整理中修复。

## 收尾状态

已清理迁移后空置的 scenes/items、scenes/props、scenes/tests（含 materials）和 debug 目录。再次出现于旧路径的标题场景、背景 Shader 及 UID 原样保存在 legacy_2d/recovery/post_move_copies，没有覆盖正式版本；说明见该目录 README。tests/.runtime 的输出被 Git 忽略，而 .gdignore 保持可提交。97 个原迁移文件均存在于目标路径。

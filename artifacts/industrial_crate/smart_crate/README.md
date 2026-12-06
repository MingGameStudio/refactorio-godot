# IndustrialCrate 伸缩接口版本

正式资源：`assets/models/items/IndustrialCrate.glb` 和同名 `.blend`。默认关闭，不包含动画轨道。Godot 的模型缩放、碰撞体、交互、生产与订单脚本均未修改。

## 检查文件

- `IndustrialCrate_Closed.glb`：关闭状态，独立部件完整保留。
- `IndustrialCrate_Expanded.glb`：展开状态，只有部件的平移不同，没有动画。
- `IndustrialCrate_Review.blend`：包含 Closed / Expanded 两个预览场景，可在 Blender 场景选择器切换。灯光、相机与地面仅存在于检查文件中，不在正式 GLB 中。
- `SmartCrate_Closed_Preview.png`、`SmartCrate_Expanded_Preview.png`：实际模型渲染。
- `model_report.json`：包围盒、原材质色值、行程、备份 SHA-256 和校验信息。
- `backups/original`：制作前的原始 `.blend`、`.blend1`、`.glb` 及导入设置，按字节备份。备份目录被 `.gdignore` 隔离，避免原 GLB 的 UID 与正式资源冲突。

## 模型层级

```text
IndustrialCrate                 原点保持底面中心，单位缩放
├── Body                        原箱体外表、警示条纹；仅内部挖空容纳接口
├── LidAssembly                 箱盖、密封垫和全部黑色固定带的整体升降根节点
│   └── LidAndStraps
├── TelescopicHousing
│   ├── LowerSleeve             下层深灰外壳，前后及两侧封闭
│   └── UpperSleeve             上层深灰外壳，仅 X 左右两侧开口，附青色灯条
└── TransferPlatform            内部底盘、两条边框和十根低面数滚筒
```

沿 Blender Z / Godot Y 轴平移。所有根节点在关闭状态的局部平移均为零，箱盖无需旋转，始终水平。

| 部件 | 展开局部位移（Blender Z / Godot Y） |
| --- | ---: |
| LidAssembly | 0.70 |
| TelescopicHousing/UpperSleeve | 0.70 |
| TelescopicHousing/LowerSleeve | 0.28 |
| TransferPlatform | 0.70 |

这些数值仅记录静态姿态，未接入任何游戏动画。GLB 导出了部件的姿态元数据，后续可按这些独立节点控制。

## 尺寸与传输接口

原箱关闭包围盒为 1.24 × 0.982 × 0.852（宽 × 深 × 高，未缩放模型单位）。改造后关闭包围盒相同；展开高度为 1.552。原箱体、箱盖和固定带的外表顶点与原材质保留，新增不透明外壳完全套入箱体内部；只移除原先不可见的箱体顶面并补充内壁和内底。

按当前 SmartCrate 模型 Scale=0.6、箱底在地面计算，展开后的滚筒顶面位于世界高度 0.5575，和现有点焊机实际传送带板面顶端一致。现有物料 Sprite 的中心高度 0.76 是显示轨迹，不是机械台面的高度。本阶段不改该轨迹或箱子放置点。

平台横向范围在外壳内，每侧留有内缩空间，不伸出侧口。青色灯条采用自发光 PBR 材质；运行时是否有光晕取决于 Godot 的渲染环境，而非材质透明度。外壳使用不透明材质，不使用透明遮罩。

生成脚本：`tools/blender/build_smart_crate.py`。它读取原始备份，在独立 Blender 后台进程中建模、校验、导出及渲染；不会修改运行中的 Blender 场景。重建会覆盖本目录生成产物及正式模型，不覆盖原始备份。

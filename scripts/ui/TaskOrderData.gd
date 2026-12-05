extends Resource
## Editable content only; acceptance state belongs to the NPC/game session.
@export var order_id: String = "001"
@export var heading: String = "新订单"
@export var title: String = "电池组"
@export_multiline var description_template: String = "生产 {quantity} 组电池"
# Per-order requirements are configured in the .tres resource.
@export var quantity: int = 1
@export var cells_per_pack: int = 2
@export var reward: int = 100
@export var icon: Texture2D
@export var reward_label: String = "任务奖励"
@export var accept_label: String = "接受订单"
@export var cancel_label: String = "取消"

func description() -> String:
	return description_template.format({"quantity": quantity})

func required_cell_count() -> int:
	return maxi(0, quantity) * maxi(0, cells_per_pack)

extends Node
class_name 物体表_类

var 物体映射表: Dictionary = {}
@export var 容许新物体为null: bool = true
@export var 启动调试功能:bool=false

signal 物体数变化了(新物体: Node, 物体id: int)

func 加入物体(新物体: Node = null, 加入物体的id: int = 1):
	if 新物体 == null and 容许新物体为null == false:
		return
	物体映射表[加入物体的id] = weakref(新物体)
	##不要在这里连 tree_exited：它的语义是"离开场景树"，换父节点（remove_child+add_child）也会触发，
	##会把还活着的实体从表里删掉，导致属性同步/远程调用/删除全部按 ID 找不到。
	##清理交给"懒清理"：查找物体 / 获取所有ID 里发现 weakref 失效就地移除。
	物体数变化时(新物体, 加入物体的id)

func 查找物体(id: int):
	if 物体映射表.has(id):
		var 物体数据 = 物体映射表[id]
		var 实体 = 物体数据.get_ref() if 物体数据 is WeakRef else 物体数据
		if is_instance_valid(实体):
			return 实体
		else:
			移除空数据(id)
			return null
	return null

func 移除物体(物体id: int):
	if 物体映射表.has(物体id):
		物体映射表.erase(物体id)

## 显式清理：需要"立刻从表里摘掉"时调用（正常销毁交给懒清理即可）
func 当物体销毁(物体id: int):
	if 物体映射表.has(物体id):
		物体映射表.erase(物体id)

func 移除空数据(物体id: int):
	if not 物体映射表.has(物体id):
		return null
	var 数据 = 物体映射表[物体id]
	var 物体: Node = null
	if 数据 is WeakRef:
		物体 = 数据.get_ref()
	else:
		物体 = 数据
	if 物体 == null:
		移除物体(物体id)
		return null
	return 物体

func 物体数变化时(新物体, 物体id):
	物体数变化了.emit(新物体, 物体id)

## 只返回"还活着"的 id；顺手把失效条目清掉（懒清理）
func 获取所有ID() -> Array:
	var 有效: Array = []
	for id in 物体映射表.keys():
		var 数据 = 物体映射表[id]
		var 物体 = 数据.get_ref() if 数据 is WeakRef else 数据
		if 物体 == null or not is_instance_valid(物体):
			物体映射表.erase(id)
			continue
		有效.append(id)
	return 有效

func 获取所有物体的场景路径映射() -> Dictionary:
	var 映射: Dictionary = {}
	for id in 物体映射表.keys():
		var 数据 = 物体映射表[id]
		var 物体: Node = null
		if 数据 is WeakRef:
			物体 = 数据.get_ref()
		else:
			物体 = 数据
		if 物体 == null or not is_instance_valid(物体):
			continue
		if not 物体.has_meta("scene_path"): # ★ 必须改成 scene_path
			continue
		var pid = 物体.get_meta("pid", -1)
		映射[id] = {
			"路径": 物体.get_meta("scene_path"), # ★ 必须改成 scene_path
			"pid": pid,
			"父节点路径": 获取物体父节点路径(物体),
			"名称": str(物体.name),##服务端已经改好名了，调用方直接拿，客户端照抄
		}
	return 映射
func 获取物体父节点路径(物体: Node) -> NodePath:
	if 物体 == null or not is_instance_valid(物体):
		return NodePath("")
	var 父物体 = 物体.get_parent()
	if 父物体 == null:
		return NodePath("")
	return 父物体.get_path()

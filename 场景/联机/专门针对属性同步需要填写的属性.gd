extends Node
class_name 属性同步的依赖

@export var 属性配置: Node
@export var 查找深度: int = -1
@export var debug:bool=false


# CXT 缓存（按实体ID隔离，防止不同实体间串味）
var 写入缓存: Dictionary = {}
## 伪节点解析失败的告警清单（每个属性只报一次，避免每帧刷屏）
var 已警告伪节点: Dictionary = {}

func _ready() -> void:
	if 属性配置 == null:
		属性配置 = 属性字典

# ============ 自身 → CXT → 报错 ============
func _设置属性(物体: Node, 属性路径: String, 值, 维度: String = "2d") -> bool:
	
	# 1. 先尝试作为实体自身属性
	if 属性路径 in 物体:
		_写入(物体, 属性路径, 值, 属性配置.获取类型(属性路径, 维度))
		return true
	
	# 2. 实体自身没有，解析为组件路径
	if "." not in 属性路径:
		push_warning("[属性依赖] 找不到实体属性: " + 属性路径)
		return false
	
	var 分段 = 属性路径.split(".")
	var 组件类名 = 分段[0]
	var 属性名 = 分段[-1]
	
	var 组件节点 = _查找组件节点(物体, 组件类名)
	if debug==true:
		if 组件节点 == null:
			push_warning("[属性依赖] 找不到组件: " + 组件类名 + " (属性路径: " + 属性路径 + ")")
			return false
		if not (属性名 in 组件节点):
			push_warning("[属性依赖] 组件 " + 组件类名 + " 上找不到属性: " + 属性名)
			return true
		return false
	# 3. 组件节点上找属性
	_写入(组件节点, 属性名, 值, 属性配置.获取类型(属性路径, 维度))
	return true

# 统一写入（复杂类型做深拷贝）
## 类型按"完整属性路径"查，不能用短名——字典的键是 组件类名.属性名
func _写入(目标节点: Node, 属性名: String, 值, 实际类型: String = ""):
	if 目标节点==null:return
	if 实际类型 == 需要同步的属性.类型_伪节点:
		目标节点.set(属性名, _解析伪节点(目标节点, 属性名, 值))
		return
	if 实际类型 in ["Array", "Dictionary"]:
		目标节点.set(属性名, 值.duplicate(true))
	else:
		目标节点.set(属性名, 值)

## 伪节点：把收到的**标识**换回节点。
## 解析不到就置空（这是联机两端时序对不上时的正常情况，只警告一次，不刷屏）。
## 使用这个引用的地方要自己加 is_instance_valid() 判断——错误在引擎那边报更准。
func _解析伪节点(归属节点: Node, 属性名: String, 标识) -> Node:
	var 是空:bool = 标识 == null or (标识 is String and (标识 as String).is_empty())
	if 是空:
		if not 已警告伪节点.has(属性名):
			已警告伪节点[属性名] = true
			push_warning("[属性依赖] 「" + 属性名 + "」收到空引用，已置空")
		return null
	var 流ID:int = int(归属节点.get_meta("lid", -1))
	var 目标:Node = 双端物体查找逻辑.解析标识(流ID, 标识)
	if 目标 == null:
		if not 已警告伪节点.has(属性名):
			已警告伪节点[属性名] = true
			push_warning("[属性依赖] 「" + 属性名 + "」的目标解析不到（标识=" + str(标识) + "），已置空")
	return 目标

# CXT 查找 + 缓存
func _查找组件节点(物体: Node, 组件类名: String) -> Node:
	var 缓存Key = str(物体.get_instance_id()) + "_" + 组件类名
	
	if 写入缓存.has(缓存Key):
		var 缓存节点 = 写入缓存[缓存Key].get_ref()
		if is_instance_valid(缓存节点):
			return 缓存节点
		else:
			写入缓存.erase(缓存Key)
	
	var 节点 = 实体功能.查找器.FIND(物体,组件类名, 查找深度,false)
	if 节点 != null:
		写入缓存[缓存Key] = weakref(节点)
	return 节点

func 进行属性设置同步(物体: Node, 数据: Dictionary):
	if 物体 == null or 属性配置 == null:
		return
	##维度跟着实体走，和采集端同一套推导规则
	var 维度:String = "3d" if 物体 is Node3D else "2d"
	for 属性路径 in 数据.keys():
		if 属性配置.获取类型(属性路径, 维度) == "":
			continue##不在白名单里，忽略
		var 值 = 数据[属性路径]
		_设置属性(物体, 属性路径, 值, 维度)

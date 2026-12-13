extends Node
class_name 同步属性

@export var 同步方式: int = 2
@export var 初始化同步: bool = true
@export var 次每秒: int = 30
@export var 属性配置: Node = null
@export var 同步多少秒: float = 0.5
@export var 查找深度: int = -1
@export var 是否仅查找脚本名: bool = false

var 上次值: Dictionary = {}
var 父节点: Node
var 维度: String = "2d"##按实体类型推：Node3D=3d，其余都是2d
var 物体ID: int = -1
## 寻址标识：有 id 时是 int，没有 id 时是节点路径字符串（本地手动挂载也能用）
var 物体标识: Variant = ""
var 所在流ID: int = -1
var 初始化: bool = false
var 计时器: float = 0.0
var 调试:bool=false
var 节点缓存: Dictionary = {}
var 已警告组件: Dictionary = {}##排查用：同一个组件名只警告一次，避免每帧刷屏

func _ready():
	await get_tree().create_timer(0.02).timeout
	if 属性同步调用器 and 属性同步调用器.服务还是客户 == 2: return
	
	父节点 = get_parent()
	维度 = "3d" if 父节点 is Node3D else "2d"
	_解析寻址()
	if 有寻址标识():
		_保存当前值()
		
	if 属性配置 == null:
		属性配置 = 属性字典
	if 初始化同步:
		申请进行同步()
	初始化 = true

## 寻址：有 id 用 id（两端路径不同也不影响），没 id 用节点路径（引擎内置函数手动挂载的也能跑）
func _解析寻址() -> void:
	if 父节点 == null:
		return
	物体标识 = 双端物体查找逻辑.获取标识(父节点)
	if 父节点.has_meta("id"):
		物体ID = int(父节点.get_meta("id"))
		所在流ID = int(父节点.get_meta("lid", -1))
	if 所在流ID == -1:
		## 没有 lid 的物件（静态物 / 本地手动挂载）向上找最近的 数据流_子
		所在流ID = 实体功能.数据流管理.获取节点所属流ID(父节点, true)
	if 所在流ID == -1:
		push_warning("[属性同步] " + str(父节点.name) + " 找不到所属数据流，属性同步不会生效")

## 物体标识可能是 int（有 id）也可能是 String（路径），不能直接跟 "" 比，否则 int != String 会报错
func 有寻址标识() -> bool:
	if 物体标识 is int:
		return true
	if 物体标识 is String:
		return not (物体标识 as String).is_empty()
	return false

func _process(delta):
	if 属性同步调用器 == null or 属性同步调用器.服务还是客户 != 1 or not 初始化:
		return
	match 同步方式:
		1:
			计时器 += delta
			if 次每秒 > 0 and 计时器 >= 1.0 / 次每秒:
				计时器 = 0.0
				自动触发()
		2:
			变化时同步()
		3:
			计时器 += delta
			if 计时器 >= 同步多少秒:
				计时器 = 0.0
				自动触发()

func _保存当前值():
	if 属性配置 == null: return
	for 属性名 in 属性配置.获取属性名列表(维度):
		上次值[属性名] = _获取属性值(属性名)

func _获取属性值(属性路径: String):
	var 实体 = self.get_parent()
	if 属性路径 in 实体:
		return 实体.get(属性路径)
	
	var 分段 = 属性路径.split(".")
	var 组件类名 = 分段[0]
	var 属性名 = 分段[-1]
	var 组件节点 = _查找组件节点(组件类名)
	
	if 组件节点==null: return null
	return 组件节点.get(属性名)

## 采集时按类型决定发什么：
## 「Node」类型是**伪节点**——不能发对象（跨端地址没意义），要发节点标识；
## 空对象原样发 null（接收端会警告并置空）。
## 其余类型（Vector2/float/bool/Array…）都是引擎基础类型，直接发。
func _取同步值(属性名: String):
	var 值 = _获取属性值(属性名)
	if 属性配置.获取类型(属性名, 维度) == 需要同步的属性.类型_伪节点 and 值 is Object and 值 != null:
		return 双端物体查找逻辑.获取标识(值)
	return 值

func _查找组件节点(组件类名: String) -> Node:
	if 节点缓存.has(组件类名):
		var 缓存节点 = 节点缓存[组件类名].get_ref()
		if is_instance_valid(缓存节点): return 缓存节点
		else: 节点缓存.erase(组件类名)
	
	var 实体 = self.get_parent()
	var 节点 = 属性同步调用器.查找器.FIND(实体,组件类名, 查找深度, 是否仅查找脚本名)
	if 节点 != null:
		节点缓存[组件类名] = weakref(节点)
	elif not 已警告组件.has(组件类名):
		已警告组件[组件类名] = true
		push_warning("[属性同步] " + str(实体.name) + " 上找不到组件 '" + 组件类名 + "'（按 class_name 找；属性字典 里的键要和 class_name 一致，比如 移动组件_2D 而不是 移动组件）")
	return 节点

func _值是否变化(属性名: String, 当前值):
	var 上次 = 上次值.get(属性名)
	return 当前值 != 上次

func 自动触发():
	var 数据 = 取全量数据()
	if 数据.is_empty(): return
	属性同步调用器.属性同步(所在流ID, 物体标识, 数据)

## 只构造全量数据、不发送；供"新玩家加入时的初始快照"复用
func 取全量数据() -> Dictionary:
	if 属性配置 == null or not 有寻址标识():
		return {}
	var 数据:Dictionary = {}
	for 属性名 in 属性配置.获取属性名列表(维度):
		数据[属性名] = _取同步值(属性名)
	return 数据

func 变化时同步():
	if not 初始化: return
	var 变化 = {}
	for 属性名 in 属性配置.获取属性名列表(维度):
		var 当前值 = _取同步值(属性名)
		if _值是否变化(属性名, 当前值):
			变化[属性名] = 当前值
			上次值[属性名] = 当前值
	if 变化.size() > 0:
		属性同步调用器.属性同步(所在流ID, 物体标识, 变化)

func 申请进行同步():
	if 属性同步调用器 == null or 属性同步调用器.服务还是客户 != 1 \
		or 父节点 == null or not 有寻址标识() \
		or 属性配置 == null:
		return
	match 同步方式:
		1, 3: 自动触发()
		2: 变化时同步()

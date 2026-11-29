extends Node
class_name 玩家_子
@export var 是玩家吗:bool=true
@export var 玩家节点:Node=null ##null=父节点
var debug:bool=false

func _ready() -> void:
	if 是玩家吗==false:
		return
	实体功能.生成时.connect(_逻辑判断)##实体转换完会发这个信号，那时 pid 一定已经写好
	_逻辑判断()
	#实体功能.场景同步器.场景同步完毕.connect(_逻辑判断)

func _逻辑判断(_物体 = null, _流ID = 0, _当前ID = 0):##收下信号那3个参数；直接调用时走默认值
	if 玩家节点!=null and 玩家当前角色.玩家角色.has(玩家节点)==true:
		if debug==true:print("玩家表",玩家当前角色.玩家角色)
		return
	
	if 玩家节点==null:
		#借 autoload 的树计时：本节点可能已被动态物移出场景树，自己的 get_tree() 会是 null
		await 实体功能.get_tree().create_timer(0.1).timeout##等待类型设置
		玩家节点=self.get_parent()
	if 玩家节点==null:
		return
	
	if ENT联机创建器.ENET!=null:##保证enet存在,否则无法进行网络相关.
		#注意：房主没登录时 A3=-1，它自己的角色 pid 也是 -1，靠这个相等认领
		#所以房主不能注册账号，否则 A3 变化会让他丢角色
		if not 玩家节点.has_meta("pid"):
			if debug==true:print("pid 还没写，等生成时再判：", 玩家节点.name)
			return##等动态物写完pid、ID分配发 生成时 时再判一次，这里不硬等
		if ENT基础数据.A3_账号ID != 玩家节点.get_meta("pid"):
			if debug==true:print(ENT基础数据.A3_账号ID,"==",玩家节点.get_meta("pid"))
			return
	
	if 玩家当前角色.玩家角色.has(玩家节点)==false:
		玩家当前角色.玩家角色.insert(0,玩家节点)
	
	if debug==true:print("玩家表-------------->",玩家当前角色.玩家角色,"属于端:",ENT联机创建器.网络ID)

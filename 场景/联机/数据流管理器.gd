extends Node
class_name 数据流管理器_类##与其说是数据流倒不如说是房间 

# ★ 核心复用：用物体表来存数据流节点！
var 数据流表: 物体表_类 = null 
var 数据流计数值: int = 0 
var 当前客户端流ID: int = -1 

func _ready():
	# 自动在内部创建一个物体表实例
	数据流表 = 物体表_类.new()
	数据流表.name = "数据流映射表"
	add_child(数据流表)
	# 房间层自己监听连接层的事件，连接层不需要知道房间的存在
	ENT联机创建器.有人退.connect(标记玩家离线)

func 服务端创建数据流() -> int:
	数据流计数值 += 1
	var 新流ID = 数据流计数值
	_实例化数据流节点(新流ID)
	return 新流ID

func 客户端创建数据流(服务端分配的流ID: int):
	if 数据流表.查找物体(服务端分配的流ID) != null:
		return
	_实例化数据流节点(服务端分配的流ID)
	当前客户端流ID = 服务端分配的流ID 

func _实例化数据流节点(流ID: int):
	var 新流节点 = 数据流_子.new()
	新流节点.name = "数据流_" + str(流ID)
	新流节点.流ID = 流ID
	
	get_tree().current_scene.add_child(新流节点)
	
	# ★ 存入物体表；销毁后靠"懒清理"（查找时发现 weakref 失效就地移除），不挂 tree_exited
	数据流表.加入物体(新流节点, 流ID)
	print("[数据流管理器] 创建成功: ", 新流节点.name)

func 获取数据流(流ID: int) -> 数据流_子:
	return 数据流表.查找物体(流ID) as 数据流_子

## 从节点向上找它所属的数据流（房间）。这是"节点属于哪个房间"的唯一实现。
## 是否包含自身：ID分配 / 动态物 这类"自己是实体、父母才是流"的场景传 false；
## 生成时按目标节点推断流则传 true。
func 找所属流(节点: Node, 是否包含自身: bool = true) -> 数据流_子:
	if 节点 == null:
		return null
	var 临时:Node = 节点 if 是否包含自身 else 节点.get_parent()
	while 临时 != null:
		var 流:数据流_子 = 临时 as 数据流_子
		if 流 != null:
			return 流
		临时 = 临时.get_parent()
	return null

## 同一个东西的 int 版本：找不到返回 -1
func 获取节点所属流ID(节点: Node, 是否包含自身: bool = true) -> int:
	var 流:数据流_子 = 找所属流(节点, 是否包含自身)
	if 流 == null:
		return -1
	return 流.流ID

func 销毁数据流(流ID: int):
	var 流节点 = 获取数据流(流ID)
	if 流节点 != null:
		流节点.queue_free() # 物体表会自动监听到销毁并清理数据

# ============ 房间级 RPC 的唯一入口 ============
@rpc("any_peer","reliable")
func rpc_登记房间玩家(流ID:int, 账号ID:int):
	var 流 = 获取数据流(流ID)##用数据流表按ID定位，不依赖节点路径
	if 流 == null: return
	var 请求者:int = multiplayer.get_remote_sender_id()
	流.加入此数据流(请求者, 账号ID)
	#名单一变，等玩家的动态物会被唤醒，但它们还要过 ID分配队列，等一拍再补发映射
	await get_tree().create_timer(0.1).timeout
	实体功能.场景同步器.发送场景映射给客户端(请求者, 流ID)
	##结构同步完再补状态：只发给这个新玩家，不然他看到的全是默认值
	属性同步调用器.发送全量属性给(请求者, 流ID)

func 标记玩家离线(网络ID:int):
	for 流ID in 数据流表.获取所有ID():
		var 流 = 获取数据流(流ID)
		if 流 != null:
			流.标记离线(网络ID)

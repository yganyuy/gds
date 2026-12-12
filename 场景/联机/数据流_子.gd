extends Node
class_name 数据流_子

## 房间名单有变动时发，动态物靠它等待"第N个玩家"进房间
signal 玩家名单变化(账号ID:int, 网络ID:int)

var 流ID: int = -1
var 物体表: 物体表_类 = null # ★ 变量名必须是"物体表"
var 物理空间: Node = null 
## 房间维度：0=2D物理空间，1=3D物理空间，-1=不挂物理空间（纯逻辑房间）
var 维度: int = -1
var 内部物体ID计数: int = 0 # 仅服务端/单机使用
var 在当前房间内的玩家:Dictionary={} # 账号ID -> 这次连接的编号（ENET 随机分配的）；值为 0 表示离线
var debug:bool=true

func _ready():
	# 1. 创建物体表
	物体表 = 物体表_类.new()
	物体表.name = "物体表"
	add_child(物体表)
	# 2. 物理空间不在这里自动挂：服务端由创建方调 挂载物理空间(维度)，客户端由 场景同步 按服务端给的维度补挂
	#挂载物理空间()
	登记自己进房间()

func 登记自己进房间():
	实体功能.类型判断()##必须自己判一次，建流这会儿角色可能还是 0
	var 角色:int = 实体功能.服务还是客户
	if 角色 == 1:
		加入此数据流(multiplayer.get_unique_id(), ENT基础数据.A3_账号ID)##房主，占第0行
	elif 角色 == 2:
		实体功能.数据流管理.rpc_id(1, "rpc_登记房间玩家", 流ID, ENT基础数据.A3_账号ID)


func 挂载物理空间(新维度:int = 0):##维度：0=挂PhysicsSpace2D，1=挂PhysicsSpace3D，-1=不挂（这个房间没有物理世界）
	if 物理空间 != null:
		if 维度 == 新维度: return##同维度就不重复挂
		##换维度：先把旧空间拆掉（此时流里通常还没实体，拆是安全的）
		remove_child(物理空间)
		物理空间.queue_free()
		物理空间 = null
	维度 = 新维度
	if 维度 < 0: return##-1：这个房间不要物理空间，实体直接落到 current_scene
	print("wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww->",维度)
	if 维度 == 0:
		物理空间 = PhysicsSpace2D.new()
		物理空间.name = "物理空间2D"
	else:
		物理空间 = PhysicsSpace3D.new()
		物理空间.name = "物理空间3D"
	add_child(物理空间)
	
func 加入此数据流(网络ID:int,访问者账号ID:int):
	在当前房间内的玩家[访问者账号ID]=网络ID##同账号重复加入会直接覆盖，等于顶号
	玩家名单变化.emit(访问者账号ID, 网络ID)
	if debug==true:
		print("当前这个数据流:",流ID,"//在当前房间内的玩家:",在当前房间内的玩家)

func 标记离线(网络ID:int):
	#断线不删条目，只把这个网络ID对应的账号标成 0
	for 账号ID in 在当前房间内的玩家.keys():
		if int(在当前房间内的玩家[账号ID]) == 网络ID:
			在当前房间内的玩家[账号ID] = 0
			if debug==true:
				print("数据流:",流ID,"//账号",账号ID,"已离线")
			return

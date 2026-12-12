extends Node
class_name 联机创建器#在全局变量中的名称叫做 ENT联机创建器

@export var 目标端口号: int = 7788
#@export var 目标服务器IPv4地址: String = "127.0.0.1"

var 服务器是否开放: bool = false
var 客户端是否开放: bool = false
var ENET: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
var 网络ID:int=0

var 需要访问的表格: Table2D = Table2D.new()
var debug:bool=true

signal 连接断了
signal 连接不上
signal 连上了(peer_id: int)
signal 有人退(peer_id: int)
signal 有人进来(peer_id: int)
signal 创建了房间
signal 登录失败_信号(error:int) 
signal 创建账号失败_信号(error:int)

func _ready():
	# 初始化时只读一次表；这里不保存，写入磁盘以后再说
	var 成功:bool = 需要访问的表格.load_from_json("res://场景/联机/ent.json")
#region debug
	if debug==true:
		print("new 载入玩家表：",成功," 错误：",需要访问的表格.get_last_error())
		print("new 行数：",需要访问的表格.get_row_count()," 列名：",需要访问的表格.get_column_names()," 表名：",需要访问的表格.get_table_name())
#endregion
	ENT基础数据.B2_在线客户 = 需要访问的表格


func 开放服务器():
	
	var cuo_wu =ENET.create_server(目标端口号)##设置为服务端
	if cuo_wu != OK:
		print("创建失败[",cuo_wu,"]")
		if cuo_wu==20:
			目标端口号=randi_range(1024, 65535)#随机端口号然后重试
			print("你这个端口号已经被占用了,我帮你重新修改了端口号",目标端口号,"\n","正在重试创建")
			开放服务器()
		elif cuo_wu==22:
			print("你这个房间已经创建好了没办法接着创建房间 ")
		return
	
	# 设置为服务端
	multiplayer.multiplayer_peer = ENET
	# 监听
	multiplayer.peer_connected.connect(有客户端加入访问)
	multiplayer.peer_disconnected.connect(有客户端退出访问)
	服务器创建完毕()

func 加入服务器():
	var cuo_wu = ENET.create_client(ENT基础数据.A4_目标服务器IPv4地址, ENT基础数据.A5_目标服务器端口号)## 设置为客户端
	if cuo_wu != OK:
		加入服务器失败(cuo_wu)
		关闭服务器()
		print("让我关闭一下当前已经创建的服务器,也有可能是你的端口号和目标的端口号不一样")
		return
	
	multiplayer.multiplayer_peer = ENET
	# 监听
	multiplayer.connected_to_server.connect(加入服务器成功)
	multiplayer.connection_failed.connect(连接失败)
	multiplayer.server_disconnected.connect(与服务器断开连接)

func 关闭服务器():
	if ENET != null:
		ENET.close()
		ENET = ENetMultiplayerPeer.new()
	multiplayer.multiplayer_peer = null
	服务器是否开放 = false
	客户端是否开放 = false
	print("网络已关闭,如果想加入某人房间的话记得保证端口号还有IP地址相同")

func 加入服务器失败(cuo_wu):
	print("加入房间失败，错误码：", cuo_wu)
	连接不上.emit()

func 服务器创建完毕():
	print("房主id",multiplayer.get_unique_id())
	网络ID=multiplayer.get_unique_id()
	服务器是否开放 = true
	创建了房间.emit()
	print("创建了房间，端口：", 目标端口号)

func 与服务器断开连接():
	连接断了.emit()
	print("连接断了")

func 连接失败():
	连接不上.emit()
	print("连接失败")

func 加入服务器成功():
	客户端是否开放=true
	连上了.emit(multiplayer.get_unique_id())
	
	网络ID=multiplayer.get_unique_id()
	
	print("客户id",multiplayer.get_unique_id())
	print("连上了")

func 有客户端退出访问(peer_id: int):
	#关心这件事的人自己连 有人退 信号，这里只负责发事件
	#退出 = 离线：找出「访问者连接ID」等于这个连接的那一行，只把这一行的这一列清空
	var 目标行名:String = ""
	for 行名 in 需要访问的表格.get_row_names():
		if 需要访问的表格.get_value(行名,"访问者连接ID") == str(peer_id):
			目标行名 = 行名
			break
	if 目标行名 != "":
		需要访问的表格.set_value(目标行名,"访问者连接ID","")
	有人退.emit(peer_id)
	print("有人退了，ID：", peer_id)

func 有客户端加入访问(peer_id: int):
	#行由 创建账户 / 登录账户 负责新增，加入这里不建行
	有人进来.emit(peer_id)
	print("有人进来了，ID：", peer_id)

func 创建账户(账户名称:String,账户密码:String):##前提是自身已经加入到这个服务器之后
	if  客户端是否开放==true:
		rpc_id(1,"rpc_创建账户",账户名称,账户密码)##客户端只发申请，真正建行的是服务端
	elif 服务器是否开放==true:
		执行创建账户(账户名称,账户密码,str(multiplayer.get_unique_id()))

func 执行创建账户(账户名称:String,账户密码:String,访问者连接ID:String):
	if 账户名称=="": return
	if 需要访问的表格.get_value(账户名称,"账户的ID")!="":
		print("账户已存在：",账户名称)
		创建账号失败(-1)##-1指的是账户已存在；房主自己注册时走本地
		return
	##列顺序必须和 ent.json 的 headers 一致：访问者连接ID / 账户的ID / 昵称 / 账户密码
	需要访问的表格.add_row(账户名称,[访问者连接ID,str(ENT基础数据.B1_账号计数器),账户名称,账户密码])
	print("创建账户成功：",账户名称," 账户ID=",ENT基础数据.B1_账号计数器," 连接ID=",访问者连接ID)
	var 目标peer:int = int(访问者连接ID)
	if 目标peer == 1:
		接收服务端的账号ID返回(ENT基础数据.B1_账号计数器)##房主自己注册，直接本地执行
	else:
		rpc_id(目标peer,"接收服务端的账号ID返回",ENT基础数据.B1_账号计数器)##发给指定客户端，不是广播
	ENT基础数据.B1_账号计数器+=1

@rpc("authority","reliable")
func 接收服务端的账号ID返回(账号ID:int)->void:
	print(self.网络ID,"已经收到ID回调",账号ID)
	ENT基础数据.A3_账号ID=账号ID


func 登录账户(账户名称:String,账户密码:String):##这个访问账户的IP就是玩家加入时的peerid由enetapi分配
	if not 客户端是否开放: return
	rpc_id(1,"rpc_登录账户",账户名称,账户密码)

@rpc("authority","reliable")
func 登录失败(error:int=-1):##-1查找不到这个用户。服务端 rpc 到客户端，由客户端转成信号
	登录失败_信号.emit(error)

@rpc("authority","reliable")
func 创建账号失败(error:int=-1):##-1账户已存在。同上
	创建账号失败_信号.emit(error)

@rpc("any_peer","reliable")
func rpc_登录账户(账户名称:String,账户密码:String):
	if not 服务器是否开放: return
	var 请求者:int = multiplayer.get_remote_sender_id()##以服务端看到的发送者为准，客户端传的只作兼容保留
	var 访问者连接ID:String = str(请求者)
	var 记录密码:String = 需要访问的表格.get_value(账户名称,"账户密码")
	if 记录密码=="" or 记录密码!=账户密码:
		print("登录失败：账户不存在或密码错误 -> ",账户名称)
		rpc_id(请求者,"登录失败",-1)##-1 通知客户端：查不到这个用户
		return
	#Table2D 没有 set_value，改一列必须整行重写，所以先把旧值读出来再删
	var 账户ID:String = 需要访问的表格.get_value(账户名称,"账户的ID")
	var 昵称:String = 需要访问的表格.get_value(账户名称,"昵称")
	需要访问的表格.remove_row(账户名称)
	需要访问的表格.add_row(账户名称,[访问者连接ID,账户ID,昵称,记录密码])
	print("登录成功：",账户名称," 连接ID=",访问者连接ID)
	rpc_id(请求者,"接收服务端的账号ID返回",int(账户ID))##登录成功也要回传，否则客户端不知道自己是哪个账号

@rpc("any_peer","reliable")
func rpc_创建账户(账户名称:String,账户密码:String):
	if not 服务器是否开放: return
	var 请求者:int = multiplayer.get_remote_sender_id()
	if 请求者 <= 0: return
	if 需要访问的表格.get_value(账户名称,"账户的ID")!="":
		rpc_id(请求者,"创建账号失败",-1)
		return
	执行创建账户(账户名称,账户密码,str(请求者))

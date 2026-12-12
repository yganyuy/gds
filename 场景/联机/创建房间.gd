extends TextureButton

@export var control: Control = null
@export var 默认地图场景: PackedScene = null 
@export var 数据流id:int=1
signal 成功创建房间时()
signal 加入房间时()
func _ready():
	if control==null:
		control=$".."
	实体功能.类型判断()
	button_down.connect(被点击)
	if self.name=="加入房间":##两个按钮共用本脚本，账号相关信号只在加入房间上接一次
		ENT联机创建器.登录失败_信号.connect(登录失败)
		ENT联机创建器.创建账号失败_信号.connect(创建账号失败)
func 被点击():
	if self.name=="创建房间":
		点击创建服务器()
	if self.name=="加入房间":
		点击加入服务器()
func 点击创建服务器() -> void:
	
	ENT联机创建器.开放服务器()
	while  ENT联机创建器.服务器是否开放==false:
		await get_tree().create_timer(0.1).timeout
	
	var 新流ID = 实体功能.数据流管理.服务端创建数据流() # ★ 修改
	var 当前流 = 实体功能.数据流管理.获取数据流(新流ID) # ★ 修改
	当前流.挂载物理空间(0)##维度：0=2D，1=3D，-1=不挂。这个临时脚本用 3D 地图，以后按 默认地图场景 推断
	
	if 默认地图场景 != null and 当前流 != null:
		实体功能.生成物体(默认地图场景, 当前流.物理空间, false) 
		print("★ [服务端] 房主创建了房间并生成了地图，房间号: ", 新流ID)
	else:
		push_warning("★ [服务端] 没有指定默认地图，房间将为空")
	
	成功创建房间时.emit()
	await get_tree().create_timer(0.2).timeout
	if control != null: control.visible = false
func 点击加入服务器() -> void:
	var 条件 =ENT基础数据.A1_账号名称=="" or ENT基础数据.A2_账号密码==""
	if 条件:
		print("账号和密码不能是空的!")
		return
	
	ENT联机创建器.加入服务器()
	while  ENT联机创建器.客户端是否开放==false:
		await get_tree().create_timer(0.3).timeout
	
	实体功能.类型判断()
	
	#先登录（账号不存在会自动走注册），等账号ID回来之后再同步场景
	点击登录账户()
	while  ENT基础数据.A3_账号ID <= 0:
		await get_tree().create_timer(0.1).timeout
	
	加入房间时.emit()
	if 实体功能.服务还是客户 == 2:
		print("★ [客户端] 正在请求加入房间: ", 数据流id)
		实体功能.场景同步器.请求场景同步(数据流id, ENT联机创建器.网络ID)
		#在线名单由服务端在 rpc_请求场景映射 里登记，客户端不用管
	
	await get_tree().create_timer(0.2).timeout
	if control != null: control.visible = false
func 登录失败(_error:int=-1):
	点击创建账户()
	print("登录失败回调来自：", self.name, " 实例", get_instance_id())
	print("这个账户好像不存在或者是密码错误，正在为您分配创建账户")
func 创建账号失败(_error:int=-1):
	print("名称重名")
func 点击创建账户():
	ENT联机创建器.创建账户(ENT基础数据.A1_账号名称,ENT基础数据.A2_账号密码)
func 点击登录账户():
	ENT联机创建器.登录账户(ENT基础数据.A1_账号名称,ENT基础数据.A2_账号密码)
func 保存账户名单():
	var t:String="user://账号清单.json"
	ENT基础数据.B2_在线客户.save_to_json(t)
	print("保存成功",t,ENT基础数据.B2_在线客户)
func 读取账号名单():
	var t:String="user://账号清单.json"
	ENT基础数据.B2_在线客户.load_from_json(t)
	print("读取成功",t,ENT基础数据.B2_在线客户)

extends Label
func _process(delta: float) -> void:
	self.text=ENT基础数据.A1_账号名称+"\n"+ENT基础数据.A2_账号密码+"\n"+str(ENT基础数据.A3_账号ID)+"\n"+str(ENT联机创建器.网络ID)
	

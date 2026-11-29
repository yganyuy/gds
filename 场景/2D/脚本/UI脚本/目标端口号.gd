extends LineEdit


func _ready() -> void:
	text=str(ENT基础数据.A5_目标服务器端口号)
	text_changed.connect(修改目标服务器端口号)#请记住左边是信号名右边是函数 


func 修改目标服务器端口号(newname):
	ENT基础数据.A5_目标服务器端口号=newname
	print("修改目标服务器端口号",ENT基础数据.A5_目标服务器端口号)

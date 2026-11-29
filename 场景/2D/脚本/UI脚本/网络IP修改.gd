extends LineEdit

func _ready() -> void:
	text=ENT基础数据.A4_目标服务器IPv4地址
	text_changed.connect(修改目标服务器IPv4地址)

func _on_text_changed(new_text: String) -> void:##当文字被更改时 
	ENT联机创建器.目标服务器IPv4地址=new_text
	text=ENT联机创建器.目标服务器IPv4地址


func 修改目标服务器IPv4地址(newname):
	ENT基础数据.A4_目标服务器IPv4地址=newname
	print("修改目标服务器IPv4地址",ENT基础数据.A4_目标服务器IPv4地址)

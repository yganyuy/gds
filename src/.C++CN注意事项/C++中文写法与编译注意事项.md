# C++ 中文写法与编译注意事项

> **生成时间**：2026-11-29
> **适用**：`src/` 下的全部 GDExtension 源码（godot-cpp）
> **结论来源**：全部为实测验证（Godot 4.8-dev6 + MSVC + SCons），不是推测
> **一句话**：**编译器要被告知是 UTF-8，字符串要显式 `String::utf8`，方法名要显式 `StringName`。**

---

## 一、文件编码

- 本项目所有文本文件统一 **UTF-8（不带 BOM）**。
- **不要**用 GBK/ANSI 保存任何 `.cpp` / `.h` / `.gd` / `.md` / `.bat`。
- 带 BOM 会有问题：GDScript 和 `cmd` 解析都可能出错。

---

## 二、编译侧：必须加 `/utf-8`

### 症状

MSVC 默认按**系统代码页（中文 Windows = GBK/936）**读源码。你的文件是 UTF-8，于是：

- 中文注释被当 GBK 解释 → 警告 `C4819`
- 中文字符串字面量变成乱码
- 严重时报错，表现为"**这编译器死活不让用 UTF-8**"

**问题不在文件，在编译器不知道文件是 UTF-8。**

### 正确做法

`SConstruct` 里加：

```python
# 让编译器按 UTF-8 读源码
# /utf-8 = /source-charset:utf-8 + /execution-charset:utf-8
if env["platform"] == "windows":
    env.Append(CCFLAGS=["/utf-8"])
```

- `/utf-8` 同时管**读入**和**字面量输出**两侧，一个参数够。
- **只对 Windows/MSVC 加**。Android 用 Clang，默认就是 UTF-8，加了反而可能报未知参数。
- **不需要改任何别的构建脚本**：`SConstruct` 用 `os.walk("src")` 递归收集 `.cpp`/`.h`，新建子目录自动纳入编译。

### 改完必须全量重编

改 `CCFLAGS` 会让 SCons 判定所有文件失效，会重编 `godot-cpp` 和全部源码（几十秒到几分钟）。

```
python -m SCons platform=windows target=template_debug
```

出安卓包时跑 `编译.bat`（含 arm64 两段）。**Android 那两段没有 `/utf-8`，也不需要。**

---

## 三、写法侧：两个必修的坑

### 坑 1：中文**方法名**不能直接写进 `D_METHOD`

**错误写法**（编译能过，但运行时找不到方法）：

```cpp
ClassDB::bind_method(D_METHOD("打印中文"), &中文调试::打印中文);
```

症状：

```
SCRIPT ERROR: Invalid call. Nonexistent function '打印中文' in base '中文调试'.
```

方法列表里实际注册成的是 `æå°ä¸æ`（UTF-8 字节被按 Latin-1 逐个展开）。

**原因**：`StringName` 没有 `const char*` 构造，`"打印中文"` 会先隐式转成 `String(const char*)`，而那个构造是**按 Latin-1 逐字节加宽**的。

**正确写法**：

```cpp
ClassDB::bind_method(StringName(String::utf8("打印中文")), &中文调试::打印中文);
ClassDB::bind_method(StringName(String::utf8("取中文")), &中文调试::取中文);
```

### 坑 2：中文**字符串字面量**必须 `String::utf8`

同一个函数里对照实测：

```
[A 显式utf8] c++支持中文!!!           ← 正确
[B 裸字面量] c++æ¯æä¸æ!!!             ← 乱码
```

**规则**：只要是要交给 Godot 的中文（`print`、`String`、返回值、错误信息），一律：

```cpp
UtilityFunctions::print(String::utf8("c++支持中文!!!"));   // ✅
UtilityFunctions::print("c++支持中文!!!");                 // ❌ 乱码

return String::utf8("中文返回值");                          // ✅
```

> 这条不只影响 `print`。凡是 `const char*` 进 Godot 的地方（节点名、属性名、信号名、错误信息）都有同样的 Latin-1 陷阱。

### 不需要特殊处理的：类名

中文类名**可以直接写**，不用任何转换：

```cpp
class 中文调试 : public RefCounted {
    GDCLASS(中文调试, RefCounted)
    ...
};
```

```cpp
GDREGISTER_CLASS(中文调试);
```

实测：GDScript 里 `中文调试.new()` 正常，`get_class()` 返回 `中文调试`。
（类名走的是 `GDCLASS` 宏那条路径，已经按 UTF-8 处理；只有 `D_METHOD` 和字符串字面量走 `String(const char*)`。）

---

## 四、标准模板（照抄即可）

**头文件：**

```cpp
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class 我的类 : public RefCounted {
    GDCLASS(我的类, RefCounted)

protected:
    static void _bind_methods();

public:
    我的类();
    ~我的类();

    void 打印中文();
    String 取中文();
};

}
```

**源文件：**

```cpp
#include "我的类.h"
#include <godot_cpp/variant/utility_functions.hpp>

using namespace godot;

void 我的类::_bind_methods() {
    // 中文方法名 → 必须 StringName(String::utf8(...))
    ClassDB::bind_method(StringName(String::utf8("打印中文")), &我的类::打印中文);
    ClassDB::bind_method(StringName(String::utf8("取中文")),   &我的类::取中文);
}

我的类::我的类() {}
我的类::~我的类() {}

void 我的类::打印中文() {
    // 中文字符串 → 必须 String::utf8(...)
    UtilityFunctions::print(String::utf8("c++支持中文!!!"));
}

String 我的类::取中文() {
    return String::utf8("C++ 中文类名编译正常，字符串也没乱码");
}
```

**注册：**

```cpp
// register_types.cpp
#include "我的类/我的类.h"
...
GDREGISTER_CLASS(我的类);
```

---

## 五、验证方法与现成范例

仓库里有一个可直接运行的最小验证：

| 文件 | 作用 |
|---|---|
| `src/中文调试/中文调试.h / .cpp` | 中文类名 + 中文方法名 + 中文字符串 |
| `场景/2D/debug/中文调试测试.gd` | GDScript 侧调用 |
| `场景/2D/debug/中文调试测试.tscn` | 编辑器里 F6 直接跑 |

**期望输出：**

```
c++支持中文!!!
从 C++ 取回：C++ 中文类名编译正常，字符串也没乱码
```

**命令行验证（不开编辑器）：**

```powershell
& "D:\游戏开发\GODOT\Godot_v4.8-dev6_win64.exe" --headless --path "<项目根>" `
  --quit-after 5 --log-file "$env:TEMP\test.log" `
  "res://场景/2D/debug/中文调试测试.tscn"
Get-Content "$env:TEMP\test.log" -Encoding UTF8 | Select-Object -Last 5
```

---

## 六、检查清单

新建或修改 C++ 类之前，逐条过一遍：

- [ ] 文件保存为 **UTF-8 无 BOM**
- [ ] `SConstruct` 里有 `if env["platform"] == "windows": env.Append(CCFLAGS=["/utf-8"])`
- [ ] 每个中文方法名 → `ClassDB::bind_method(StringName(String::utf8("名")), &类::名)`
- [ ] 每个中文字符串 → `String::utf8("内容")`
- [ ] **每个 `ADD_PROPERTY` 的 setter/getter 都先 `bind_method` 过**（见 8.1，漏了属性直接消失）
- [ ] 中文文件名（`中文调试.cpp`）可以，`#include "中文调试.h"` 也正常
- [ ] 改完重编：跑 `编译.bat`（Windows + Android 三段）
- [ ] **重启 Godot 编辑器**（ClassDB 会缓存 DLL 里的类登记，不重启看不到新类）

---

## 七、相关历史坑（同一类问题，已修）

| 位置 | 现象 | 原因 | 处理 |
|---|---|---|---|
| `src/table_2d/table_2d_godot.cpp` | 中文列名变 `è®¿é®è´¦æ·ip` | `String(x.c_str())` 按 Latin-1 展开 | 全部改成 `String::utf8(x.c_str())` |
| `src/table_2d/table_json.cpp` | `JSON Error: expected comma or bracket` | 解析数组时逗号后没跳空白 | `parse_arr` 循环开头补 `skip_ws()` |

**共同点：都是"UTF-8 字节被当成 Latin-1"或"按字节处理时漏掉边界"。**
写 C++ 侧字符串时，永远先问一句：**这个 `const char*` 进 Godot 时，是按 UTF-8 解释的吗？**

---

## 八、GDExtension 注册与 API 坑（2026-12-06 新增）

这一节全是**编译能过、运行时才炸**的坑，比编码问题更难查。

### 8.1 【必踩】`ADD_PROPERTY` 不会替你注册方法

**症状**：编译通过，但编辑器里这个类**只有一个属性**（通常是最后那个只读属性），
日志里一串：

```
ERROR: Setter method '类名::设置XXX()' not found for property '类名::XXX'.
```

**原因**：`ADD_PROPERTY` 只是**声明**"这个属性用哪两个函数读写"，它**不会**把函数注册进 ClassDB。
setter/getter 名字对不上任何已绑定的方法时，Godot 会丢掉整个属性（不报编译错）。

**正确顺序**：

```cpp
// 1. 先把方法绑上
ClassDB::bind_method(StringName(String::utf8("设置监测的节点")), &监测动画触发组件::设置监测的节点);
ClassDB::bind_method(StringName(String::utf8("获取监测的节点")), &监测动画触发组件::获取监测的节点);
// 2. 再声明属性
ADD_PROPERTY(PropertyInfo(Variant::OBJECT, String::utf8("监测的节点"), PROPERTY_HINT_NONE, String::utf8("Node")),
              String::utf8("设置监测的节点"), String::utf8("获取监测的节点"));
```

**只读属性**（没有 setter）：setter 名留空 `""`，这样检查器里不可编辑。

```cpp
ADD_PROPERTY(PropertyInfo(Variant::BOOL, String::utf8("正在播放")),
              "", String::utf8("获取正在播放"));   // 空 setter = 只读
```

> **检查习惯**：每加一个 `ADD_PROPERTY`，就问自己一句"这两个方法名，我先 `bind_method` 了吗？"

### 8.2 vararg 方法的签名是写死的

想接收"任意数量参数"的信号，必须用 `bind_vararg_method`，且签名**只能是**：

```cpp
void 信号触发(const Variant **p_参数表, GDExtensionInt p_参数个数, GDExtensionCallError &r_错误);

ClassDB::bind_vararg_method(METHOD_FLAGS_DEFAULT,
                            StringName(String::utf8("信号触发")),
                            &类::信号触发);
```

**不能用** `int` 或 `Callable::CallError`：

```
error C2039: "CallError": 不是 "godot::Callable" 的成员
```

错误码用 `GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS`（宏前缀是 `GDEXTENSION_`，不是 `CALL_ERROR_`）。

### 8.3 `Animation` 的循环是枚举，不是 bool

```cpp
// ❌ Godot 3 写法，4.x 没有这个成员
动画->set_loop(true);

// ✅ Godot 4
动画->set_loop_mode(循环 ? Animation::LOOP_LINEAR : Animation::LOOP_NONE);
```

> 副作用：`Animation` 是共享资源，改 `loop_mode` 会影响**所有**用同一动画的对象。
> 需要"同一动画有人循环有人不循环"时，得 `duplicate()` 一份再改。

### 8.4 信号回调里怎么知道"是哪个信号触发的"

信号参数数量不固定（0 个、1 个、3 个都有），但可以**把辨识信息 bind 到参数末尾**：

```cpp
Callable 回调(this, StringName(String::utf8("信号触发")));
回调 = 回调.bind(行名);          // 行名永远排在参数列表最后
监测的节点->connect(信号名, 回调);
```

回调里只取最后一个参数，前面的全部忽略：

```cpp
String 行名 = p_参数表[p_参数个数 - 1]->operator String();
```

**这样 0 参、1 参、N 参的信号都能接，不用为每种信号写一个函数。**

### 8.5 用"探针脚本"验证注册结果（强烈推荐）

编译通过 ≠ 注册成功。写完新类，跑一次探针，直接看 ClassDB 里到底有什么：

```gdscript
extends SceneTree

func _initialize() -> void:
	var 类名:String = "你的类名"
	print("=== 属性 ===")
	for 属性 in ClassDB.class_get_property_list(类名, true):
		print("  ", 属性["name"], "  类型=", 属性["type"], "  用法=", 属性["usage"])
	print("=== 方法 ===")
	for 方法 in ClassDB.class_get_method_list(类名, true):
		print("  ", 方法["name"])
	print("=== 信号 ===")
	for 信号 in ClassDB.class_get_signal_list(类名, true):
		print("  ", 信号["name"])
	quit()
```

```powershell
& "D:\游戏开发\GODOT\Godot_v4.8-dev6_win64.exe" --headless --path "<项目根>" `
  --script "res://探针.gd" --log-file "$env:TEMP\probe.log"
Get-Content "$env:TEMP\probe.log" -Encoding UTF8
```

**用法速查**：`usage` 里 **6 = 可存可编辑**，**4 = 只读（无 setter）**。
属性列表比预期少 → 十有八九是 8.1 那个坑。

### 8.6 编译命令

**统一用项目自带的 `编译.bat`**（Windows + Android debug + release 三段）：

```bat
编译.bat
```

只编 Windows 时再用：

```
python -m SCons platform=windows target=template_debug
```

编完 **必须重启 Godot 编辑器**（ClassDB 缓存 DLL 里的类登记）。

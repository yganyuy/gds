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
- [ ] 中文文件名（`中文调试.cpp`）可以，`#include "中文调试.h"` 也正常
- [ ] 改完重编：`python -m SCons platform=windows target=template_debug`
- [ ] **重启 Godot 编辑器**（ClassDB 会缓存 DLL 里的类登记，不重启看不到新类）

---

## 七、相关历史坑（同一类问题，已修）

| 位置 | 现象 | 原因 | 处理 |
|---|---|---|---|
| `src/table_2d/table_2d_godot.cpp` | 中文列名变 `è®¿é®è´¦æ·ip` | `String(x.c_str())` 按 Latin-1 展开 | 全部改成 `String::utf8(x.c_str())` |
| `src/table_2d/table_json.cpp` | `JSON Error: expected comma or bracket` | 解析数组时逗号后没跳空白 | `parse_arr` 循环开头补 `skip_ws()` |

**共同点：都是"UTF-8 字节被当成 Latin-1"或"按字节处理时漏掉边界"。**
写 C++ 侧字符串时，永远先问一句：**这个 `const char*` 进 Godot 时，是按 UTF-8 解释的吗？**

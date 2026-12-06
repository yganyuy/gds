#pragma once

#include <godot_cpp/classes/animation.hpp>
#include <godot_cpp/classes/animation_player.hpp>
#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include "table_2d/table_2d_godot.h"

namespace godot {

// 监测动画触发组件（继承 Node）
// 作用：监测某个节点的信号，按「动画表（Table2D / JSON）」里的配置自动播放动画。
// 好处：一个组件管一整张表，不用为每个动画单独写代码；表还能保存和导出。
class 监测动画触发组件 : public Node {
    GDCLASS(监测动画触发组件, Node)

private:
    // ===== A 系列参数 =====
    Node *监测的节点 = nullptr;               // A1
    AnimationPlayer *引用的动画播放器 = nullptr; // A2
    String 配置文件路径;                       // A3
    Ref<Table2D> 动画表;                       // A4

    bool 正在播放 = false;                     // A5
    int 预播放行数 = -1;                       // A6：-1 = 当前没有要播放的
    bool 启用播放 = true;                      // A7
    bool 启用自动绑定 = true;                  // A8：true = 初始化时自动绑信号

    // ===== 运行时状态 =====
    Dictionary 已绑定信号;   // 信号名 -> true，防止重复连接
    double 当前权重 = 0.0;   // 当前正在播放的动画权重，用来做"大压小"
    String 当前动画名;

protected:
    static void _bind_methods();

public:
    监测动画触发组件();
    ~监测动画触发组件();

    void _ready() override;

    // ===== 属性 =====
    void 设置监测的节点(Node *p_节点);
    Node *获取监测的节点() const;

    void 设置引用的动画播放器(AnimationPlayer *p_播放器);
    AnimationPlayer *获取引用的动画播放器() const;

    void 设置配置文件路径(const String &p_路径);
    String 获取配置文件路径() const;

    void 设置动画表(const Ref<Table2D> &p_表);
    Ref<Table2D> 获取动画表() const;

    bool 获取正在播放() const;

    void 设置预播放行数(int p_行数);
    int 获取预播放行数() const;

    void 设置启用播放(bool p_启用);
    bool 获取启用播放() const;

    void 设置启用自动绑定(bool p_启用);
    bool 获取启用自动绑定() const;

    // ===== 对外函数（手写蓝图里的四个）=====
    bool 预处理信号绑定();
    bool 再次信号绑定();
    bool 开始播放();
    void 结束播放();

    // ===== 内部回调 =====
    // 信号触发：vararg，能吃下任意数量参数。
    // 最后一个参数是绑定进来的「行名」（见 再次信号绑定）。
    // 签名必须是 (const Variant **, GDExtensionInt, GDExtensionCallError &)，
    // 这是 godot-cpp 的 create_vararg_method_bind 唯一接受的形状。
    void 信号触发(const Variant **p_参数表, GDExtensionInt p_参数个数, GDExtensionCallError &r_错误);
    void 动画播放完毕(const StringName &p_动画名);

private:
    bool 加载并校验动画表();
    String 取行名(int p_序号);
    String 取值(const String &p_行名, const char *p_列名);
    static bool 转布尔(const String &p_文本);
};

} // namespace godot

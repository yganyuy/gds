#include "监测动画触发组件.h"

#include <godot_cpp/variant/utility_functions.hpp>

using namespace godot;

// ===== 表格列名（和 JSON 里的列名必须完全一致）=====
static const char *列_权重 = "权重";
static const char *列_信号名 = "监听的信号名";
static const char *列_动画名 = "调用的动画名";
static const char *列_淡入时间 = "淡入时间";
static const char *列_播放倍速 = "播放倍速";
static const char *列_倒放 = "倒放";
static const char *列_循环播放 = "循环播放";

// ============================================================
// 构造 / 登记
// ============================================================

监测动画触发组件::监测动画触发组件() {}
监测动画触发组件::~监测动画触发组件() {}

void 监测动画触发组件::_bind_methods() {
    // 注意：中文方法名/属性名必须走 String::utf8，
    // 否则会被当成 Latin-1 展开，注册成乱码（详见 src/.C++CN注意事项）。
    ClassDB::bind_method(StringName(String::utf8("预处理信号绑定")), &监测动画触发组件::预处理信号绑定);
    ClassDB::bind_method(StringName(String::utf8("再次信号绑定")), &监测动画触发组件::再次信号绑定);
    ClassDB::bind_method(StringName(String::utf8("开始播放")), &监测动画触发组件::开始播放);
    ClassDB::bind_method(StringName(String::utf8("结束播放")), &监测动画触发组件::结束播放);
    // 信号回调：用 vararg 绑定，才能接收"任意数量参数 + 末尾行名"
    ClassDB::bind_vararg_method(METHOD_FLAGS_DEFAULT, StringName(String::utf8("信号触发")), &监测动画触发组件::信号触发);
    ClassDB::bind_method(StringName(String::utf8("动画播放完毕")), &监测动画触发组件::动画播放完毕);

    // 关键：ADD_PROPERTY 里的 setter/getter 名字必须**先 bind_method 过**，
    // 否则注册时会报 "Setter method ... not found"，属性直接不生效（只剩能对上名字的那些活着）。
    ClassDB::bind_method(StringName(String::utf8("设置监测的节点")), &监测动画触发组件::设置监测的节点);
    ClassDB::bind_method(StringName(String::utf8("获取监测的节点")), &监测动画触发组件::获取监测的节点);
    ClassDB::bind_method(StringName(String::utf8("设置引用的动画播放器")), &监测动画触发组件::设置引用的动画播放器);
    ClassDB::bind_method(StringName(String::utf8("获取引用的动画播放器")), &监测动画触发组件::获取引用的动画播放器);
    ClassDB::bind_method(StringName(String::utf8("设置配置文件路径")), &监测动画触发组件::设置配置文件路径);
    ClassDB::bind_method(StringName(String::utf8("获取配置文件路径")), &监测动画触发组件::获取配置文件路径);
    ClassDB::bind_method(StringName(String::utf8("设置动画表")), &监测动画触发组件::设置动画表);
    ClassDB::bind_method(StringName(String::utf8("获取动画表")), &监测动画触发组件::获取动画表);
    ClassDB::bind_method(StringName(String::utf8("设置预播放行数")), &监测动画触发组件::设置预播放行数);
    ClassDB::bind_method(StringName(String::utf8("获取预播放行数")), &监测动画触发组件::获取预播放行数);
    ClassDB::bind_method(StringName(String::utf8("设置启用播放")), &监测动画触发组件::设置启用播放);
    ClassDB::bind_method(StringName(String::utf8("获取启用播放")), &监测动画触发组件::获取启用播放);
    ClassDB::bind_method(StringName(String::utf8("设置启用自动绑定")), &监测动画触发组件::设置启用自动绑定);
    ClassDB::bind_method(StringName(String::utf8("获取启用自动绑定")), &监测动画触发组件::获取启用自动绑定);
    ClassDB::bind_method(StringName(String::utf8("获取正在播放")), &监测动画触发组件::获取正在播放);

    // 节点类属性必须用 PROPERTY_HINT_NODE_TYPE（=34），hint_string 写目标类名。
    // 用 PROPERTY_HINT_NONE 的话编辑器会把它当成"资源"来画槽位（图标是个 .p 的占位），
    // 拖节点进去根本接不上 —— 这是 Godot 4.2+ 才有的节点类型提示。
    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, String::utf8("监测的节点"), PROPERTY_HINT_NODE_TYPE, String::utf8("Node")),
                  String::utf8("设置监测的节点"), String::utf8("获取监测的节点"));
    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, String::utf8("引用的动画播放器"), PROPERTY_HINT_NODE_TYPE, String::utf8("AnimationPlayer")),
                  String::utf8("设置引用的动画播放器"), String::utf8("获取引用的动画播放器"));
    ADD_PROPERTY(PropertyInfo(Variant::STRING, String::utf8("配置文件路径")),
                  String::utf8("设置配置文件路径"), String::utf8("获取配置文件路径"));
    // Table2D 是 RefCounted，既不是 Node 也不是 Resource —— 编辑器里没有对应的槽位控件，
    // 硬画出来就是一个误导人的资源框。所以只保留 STORAGE（可从代码读写），不在检查器里显示；
    // 实际使用走 配置文件路径 自动加载即可。
    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, String::utf8("动画表"), PROPERTY_HINT_NONE, String::utf8(""), PROPERTY_USAGE_STORAGE),
                  String::utf8("设置动画表"), String::utf8("获取动画表"));

    ADD_PROPERTY(PropertyInfo(Variant::INT, String::utf8("预播放行数")),
                  String::utf8("设置预播放行数"), String::utf8("获取预播放行数"));
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, String::utf8("启用播放")),
                  String::utf8("设置启用播放"), String::utf8("获取启用播放"));
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, String::utf8("启用自动绑定")),
                  String::utf8("设置启用自动绑定"), String::utf8("获取启用自动绑定"));

    // 只读状态：不提供 setter（属性名留空，检查器里不可编辑）
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, String::utf8("正在播放"), PROPERTY_HINT_NONE, "", PROPERTY_USAGE_DEFAULT & ~PROPERTY_USAGE_STORAGE),
                  "", String::utf8("获取正在播放"));

    ADD_SIGNAL(MethodInfo(String::utf8("播放结束")));
}

// ============================================================
// 属性读写
// ============================================================

void 监测动画触发组件::设置监测的节点(Node *p_节点) { 监测的节点 = p_节点; }
Node *监测动画触发组件::获取监测的节点() const { return 监测的节点; }

void 监测动画触发组件::设置引用的动画播放器(AnimationPlayer *p_播放器) { 引用的动画播放器 = p_播放器; }
AnimationPlayer *监测动画触发组件::获取引用的动画播放器() const { return 引用的动画播放器; }

void 监测动画触发组件::设置配置文件路径(const String &p_路径) { 配置文件路径 = p_路径; }
String 监测动画触发组件::获取配置文件路径() const { return 配置文件路径; }

void 监测动画触发组件::设置动画表(const Ref<Table2D> &p_表) { 动画表 = p_表; }
Ref<Table2D> 监测动画触发组件::获取动画表() const { return 动画表; }

bool 监测动画触发组件::获取正在播放() const { return 正在播放; }

void 监测动画触发组件::设置预播放行数(int p_行数) { 预播放行数 = p_行数; }
int 监测动画触发组件::获取预播放行数() const { return 预播放行数; }

void 监测动画触发组件::设置启用播放(bool p_启用) { 启用播放 = p_启用; }
bool 监测动画触发组件::获取启用播放() const { return 启用播放; }

void 监测动画触发组件::设置启用自动绑定(bool p_启用) { 启用自动绑定 = p_启用; }
bool 监测动画触发组件::获取启用自动绑定() const { return 启用自动绑定; }

// ============================================================
// 生命周期
// ============================================================

void 监测动画触发组件::_ready() {
    // A8 = false 时，初始化不自动绑定，需要外部手动调 预处理信号绑定 / 再次信号绑定
    if (!启用自动绑定) {
        return;
    }
    if (!预处理信号绑定()) {
        return;
    }
    再次信号绑定();
}

// ============================================================
// 预处理：加载表 + 校验
// ============================================================

bool 监测动画触发组件::预处理信号绑定() {
    if (监测的节点 == nullptr) {
        UtilityFunctions::push_error(String::utf8("[动画触发] 监测的节点 是空的"));
        return false;
    }
    if (引用的动画播放器 == nullptr) {
        UtilityFunctions::push_error(String::utf8("[动画触发] 引用的动画播放器 是空的"));
        return false;
    }
    return 加载并校验动画表();
}

bool 监测动画触发组件::加载并校验动画表() {
    // 没手动塞表的话，就按配置文件路径自己读
    if (动画表.is_null()) {
        if (配置文件路径.is_empty()) {
            UtilityFunctions::push_error(String::utf8("[动画触发] 动画表为空，且没有给 配置文件路径"));
            return false;
        }
        动画表.instantiate();
    }

    if (!配置文件路径.is_empty()) {
        if (!动画表->load_from_json(配置文件路径)) {
            UtilityFunctions::push_error(String::utf8("[动画触发] 读取配置失败：") + 动画表->get_last_error());
            return false;
        }
    }

    if (动画表->get_row_count() <= 0) {
        UtilityFunctions::push_error(String::utf8("[动画触发] 动画表是空的"));
        return false;
    }

    // 校验必需列
    PackedStringArray 所有列 = 动画表->get_column_names();
    const char *必需列[] = { 列_权重, 列_信号名, 列_动画名, 列_淡入时间, 列_播放倍速, 列_倒放, 列_循环播放 };
    for (int i = 0; i < 7; i++) {
        String 列名 = String::utf8(必需列[i]);
        if (!动画表->has_column(列名)) {
            UtilityFunctions::push_error(String::utf8("[动画触发] 缺少列：") + 列名);
            return false;
        }
    }

    // 自判断：必需列里不能有空值
    PackedStringArray 所有行 = 动画表->get_row_names();
    for (int 行 = 0; 行 < 所有行.size(); 行++) {
        for (int 列 = 0; 列 < 7; 列++) {
            String 值 = 动画表->get_value(所有行[行], String::utf8(必需列[列]));
            if (值.is_empty()) {
                UtilityFunctions::push_error(String::utf8("[动画触发] 行「") + 所有行[行] +
                                             String::utf8("」的列「") + String::utf8(必需列[列]) +
                                             String::utf8("」是空值"));
                return false;
            }
        }
    }
    return true;
}

// ============================================================
// 再次信号绑定：按表的行，把信号接到本组件的 信号触发
// ============================================================

bool 监测动画触发组件::再次信号绑定() {
    if (监测的节点 == nullptr || 动画表.is_null()) {
        return false;
    }

    // 动画播放器播完 → 复位状态
    Callable 播完回调(this, StringName(String::utf8("动画播放完毕")));
    if (!引用的动画播放器->is_connected(StringName("animation_finished"), 播完回调)) {
        引用的动画播放器->connect(StringName("animation_finished"), 播完回调);
    }

    PackedStringArray 所有行 = 动画表->get_row_names();
    int 绑定数量 = 0;
    for (int i = 0; i < 所有行.size(); i++) {
        String 行名 = 所有行[i];
        String 信号名 = 动画表->get_value(行名, String::utf8(列_信号名));
        if (信号名.is_empty()) {
            continue;
        }
        if (已绑定信号.has(信号名)) {
            continue;
        }
        if (!监测的节点->has_signal(信号名)) {
            UtilityFunctions::push_warning(String::utf8("[动画触发] 监测的节点上没有信号：") + 信号名);
            continue;
        }
        // 关键：把行名 bind 到回调末尾。
        // 信号自己的参数排前面，行名永远在最后一个 —— vararg 用不着知道前面是什么。
        Callable 回调(this, StringName(String::utf8("信号触发")));
        回调 = 回调.bind(行名);
        监测的节点->connect(信号名, 回调);
        已绑定信号[信号名] = true;
        绑定数量++;
    }
    return 绑定数量 > 0;
}

// ============================================================
// 信号触发（vararg）
// ============================================================

void 监测动画触发组件::信号触发(const Variant **p_参数表, GDExtensionInt p_参数个数, GDExtensionCallError &r_错误) {
    if (p_参数个数 < 1) {
        r_错误.error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        r_错误.argument = 0;
        r_错误.expected = 1;
        return;
    }
    // 最后一个参数是我们 bind 进去的行名，前面的信号参数一律忽略
    String 行名 = p_参数表[p_参数个数 - 1]->operator String();

    // 由行名反查序号，写入 A6，再走统一播放流程
    PackedStringArray 所有行 = 动画表->get_row_names();
    for (int i = 0; i < 所有行.size(); i++) {
        if (所有行[i] == 行名) {
            预播放行数 = i + 1;
            break;
        }
    }
    if (预播放行数 <= 0) {
        return;
    }
    开始播放();
}

// ============================================================
// 开始播放
// ============================================================

bool 监测动画触发组件::开始播放() {
    if (!启用播放) {
        return false;
    }
    if (动画表.is_null() || 引用的动画播放器 == nullptr) {
        return false;
    }
    // A6 <= 0 表示当前没有要播放的
    if (预播放行数 <= 0 || 预播放行数 > 动画表->get_row_count()) {
        预播放行数 = -1;
        return false;
    }

    String 行名 = 取行名(预播放行数);
    double 新权重 = 取值(行名, 列_权重).to_float();

    // 权重大的覆盖小的；权重相同也覆盖；只有"更小"才忽略
    if (正在播放 && 新权重 < 当前权重) {
        预播放行数 = -1;
        return false;
    }

    String 动画名 = 取值(行名, 列_动画名);
    if (动画名.is_empty()) {
        预播放行数 = -1;
        return false;
    }
    double 淡入时间 = 取值(行名, 列_淡入时间).to_float();
    double 播放倍速 = 取值(行名, 列_播放倍速).to_float();
    bool 倒放 = 转布尔(取值(行名, 列_倒放));
    bool 循环播放 = 转布尔(取值(行名, 列_循环播放));

    // 循环标志挂在 Animation 资源上，play() 不带这个参数
    // 注意：Godot 4 是 set_loop_mode(枚举)，不是 3.x 的 set_loop(bool)
    Ref<Animation> 动画 = 引用的动画播放器->get_animation(动画名);
    if (动画.is_valid()) {
        动画->set_loop_mode(循环播放 ? Animation::LOOP_LINEAR : Animation::LOOP_NONE);
    }

    // play 的四个参数正好对应表里的四列：动画名 / 淡入时间 / 倍速 / 倒放
    引用的动画播放器->play(动画名, 淡入时间, 播放倍速, 倒放);

    正在播放 = true;
    当前权重 = 新权重;
    当前动画名 = 动画名;
    预播放行数 = -1;
    return true;
}

// ============================================================
// 结束播放
// ============================================================

void 监测动画触发组件::结束播放() {
    if (引用的动画播放器 != nullptr) {
        引用的动画播放器->stop();
    }
    正在播放 = false;
    当前权重 = 0.0;
    当前动画名 = String();
}

// ============================================================
// 播放完毕回调
// ============================================================

void 监测动画触发组件::动画播放完毕(const StringName &p_动画名) {
    // 循环动画不会触发 animation_finished；只有播放一次到末尾才来
    if (当前动画名.is_empty() || String(p_动画名) != 当前动画名) {
        return;
    }
    正在播放 = false;
    当前权重 = 0.0;
    当前动画名 = String();
    emit_signal(StringName(String::utf8("播放结束")));
}

// ============================================================
// 小工具
// ============================================================

String 监测动画触发组件::取行名(int p_序号) {
    if (动画表.is_null()) {
        return String();
    }
    PackedStringArray 所有行 = 动画表->get_row_names();
    if (p_序号 <= 0 || p_序号 > 所有行.size()) {
        return String();
    }
    return 所有行[p_序号 - 1];
}

String 监测动画触发组件::取值(const String &p_行名, const char *p_列名) {
    if (动画表.is_null() || p_行名.is_empty()) {
        return String();
    }
    return 动画表->get_value(p_行名, String::utf8(p_列名));
}

bool 监测动画触发组件::转布尔(const String &p_文本) {
    String 小写 = p_文本.to_lower().strip_edges();
    return 小写 == String("true") || 小写 == String("1") || 小写 == String("yes");
}

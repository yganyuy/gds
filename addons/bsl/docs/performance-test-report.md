# BiSafeLink 性能测试记录

> 整理日期：2026-12-19  
> 测试场景：`addons/bsl/tests/bsl_benchmark.tscn`、`addons/bsl/tests/bsl_rts_benchmark.tscn`  
> 说明：以下原始日志只保留测试相关行；工程启动时的 `new 载入玩家表...` 等业务日志已省略。所有结论只适用于这组硬件和这些合成负载，不等于已经在真实 RTS 或移动端验证。

## 1. 测试设备与环境

### 1.1 硬件

| 项目 | 实际值 |
|---|---|
| 机器类型 | 台式机，Gigabyte H81M-DS2 主板 |
| 主板 BIOS | FI，2014-06-19 |
| CPU | Intel Core i5-4670，4 核 4 线程，3.40 GHz |
| 内存 | 8 GB（系统显示 7.87 GiB），Kingston DDR3-1600，单条，Part No. `99U5471-056.A00LF` |
| 独立显卡 | NVIDIA GeForce GTX 660，2 GB 显存，驱动 `27.21.14.5671`（2020-09-30） |
| 集成显卡 | Intel HD Graphics 4600（同时在系统中） |
| 显示输出 | 1600 × 900 |
| 系统盘 | KingFast，111.8 GB（WMI 未明确介质类型，常见为 SSD） |
| 数据盘 | Seagate ST2000VM003-1CT164，1863 GB |
| 操作系统 | Windows 11 专业版，64 位，版本 `10.0.22000`（Build 22000） |

补充说明：

- 这是一套 2013 年前后的桌面平台（Haswell i5 + GTX 660），**不是现代高性能机器**；在现代 CPU 上同样的脚本通常会更快，在手机上可能更慢。
- 本轮测试主要是 CPU 侧的表操作、GDScript 循环和节点创建/销毁；GTX 660 只说明运行环境，不代表 CPU 性能。
- 硬盘型号记录在此，但测试中的节点和链接都在内存里，磁盘不参与每帧操作。

### 1.2 Godot 与渲染环境

```text
Godot Engine v4.8.rc3.official.3977c58c2
Vulkan 1.2.142 - Forward+ - Using Device #0: NVIDIA - GeForce GTX 660
```

- 渲染器：Forward+
- Vulkan 设备：0 号，NVIDIA GeForce GTX 660
- 插件：从当前工程加载的 `BSL` 扩展（测试期间未开启独立性能分析器）
- 计时方式：GDScript `Time.get_ticks_usec()`，记录墙钟时间
- 计时包含：GDScript 循环、`BSL.*` 调用、普通 Godot 节点创建/删除和属性赋值
- 循环中的 `retarget ops` 只统计每帧换目标那段代码，不包含渲染、物理和 RTS 业务逻辑
- 自动模式的 `plus ... waiting two process frames` 包含等待两帧的时间以及引擎真正销毁节点的成本，不能当成纯插件 CPU 时间

### 1.3 测试脚本

- `addons/bsl/tests/bsl_benchmark.tscn`：批量成对生成 owner/target，测试显式 `slink`、自动 `alink`、批量删除目标/引用者。
- `addons/bsl/tests/bsl_rts_benchmark.tscn`：RTS 风格循环，按帧换目标，按间隔批量杀死单位，并支持单目标高扇入删除测试。
- 每个节点只有一个直接成员 `target_ref: Node`，没有把目标放进数组或字典。

---

## 2. 原始测试日志

### 2.1 `bsl_benchmark`：10 万对节点，第一次运行

这轮包含操作顺序问题，完整保留用于说明边界：

```text
Ready. Choose a count and mode, then click Generate Pairs.
Generated 100000 pairs in 902.319 ms (9.02 us/pair).
Linked 100000 pairs (explicit) in 276.649 ms (2.77 us/pair), failures=0.
Delete Owners (explicit sdel): 152.830 ms for 100000 owners (1.53 us/owner), targets still linked=0.
Delete Targets (explicit sdel): 92.886 ms for 100000 targets (0.93 us/target), cleared=0/0.
Mode selected: auto
Generated 100000 pairs in 832.818 ms (8.33 us/pair).
Delete Owners (auto queue_free): queue_free calls 31.768 ms, plus 201.123 ms waiting two process frames; targets still linked=0.
Delete Targets (auto queue_free): queue_free calls 29.692 ms, plus 176.332 ms waiting two process frames; cleared=0/0.
```

有效性说明：

- 显式 `Delete Targets` 前已经删掉全部 owner，所以 `cleared=0/0` 不是清理失败，而是没有 owner 可检查。
- 自动模式这一轮没有点击 `Link All`，因此自动链接和自动清理没有被测到。
- 显式 `Delete Owners` 有效：10 万 owner 在仍有链接时成功摘除了出边，`targets still linked=0`。

### 2.2 `bsl_benchmark`：10 万对节点，自动模式有效重测

```text
Mode selected: auto
Generated 100000 pairs in 869.479 ms (8.69 us/pair).
Linked 100000 pairs (auto) in 342.435 ms (3.42 us/pair), failures=0.
Delete Targets (auto queue_free): queue_free calls 29.166 ms, plus 339.988 ms waiting two process frames; cleared=100000/100000.
Delete Owners (auto queue_free): queue_free calls 29.016 ms, plus 294.101 ms waiting two process frames; targets still linked=0.
Reset complete.
```

有效性说明：

- `Delete Targets` 有效：10 万个目标被 `queue_free()` 后，10 万个 owner 的 `target_ref` 全部被自动清空。
- 后面的 `Delete Owners` 是在目标已经删除后执行的，`targets still linked=0` 不能证明“目标还活着时删除 owner”的自动出边清理，只说明整体没有报错。

### 2.3 `bsl_rts_benchmark`：2000 单位 + 201 目标

```text
Ready. For high fan-in: set Targets = 1, Generate, Link All, then Delete Targets.
Generated 2000 units and 201 targets in 9.392 ms.
Linked 2000 units to 201 targets (explicit) in 56.236 ms (28.12 us/unit), failures=0.
RTS loop started: units=2000 targets=201, explicit, 5.0% retarget/frame, 5.0% deaths every 0.50 s, duration 10.0 s.
RTS loop stopped: frames=601, retargets=38932, failures=0, retarget ops avg=0.306 ms, max=1.252 ms, p99=0.484 ms; death events=19, killed=1245, death-call avg=0.157 ms, max=0.259 ms; remaining units=755, targets=201.
Delete Targets (explicit sdel): 1.406 ms for 201 targets (7.00 us/target), cleared=755/755.
Reset complete.
Reset complete.
Mode selected: auto
Generated 2000 units and 201 targets in 8.944 ms.
Linked 2000 units to 201 targets (auto) in 6.419 ms (3.21 us/unit), failures=0.
RTS loop started: units=2000 targets=201, auto, 5.0% retarget/frame, 5.0% deaths every 0.50 s, duration 10.0 s.
RTS loop stopped: frames=601, retargets=38921, failures=0, retarget ops avg=0.329 ms, max=0.595 ms, p99=0.529 ms; death events=19, killed=1245, death-call avg=0.045 ms, max=0.083 ms; remaining units=755, targets=201.
Delete Targets (auto queue_free): queue_free calls 0.062 ms, plus 16.217 ms waiting two process frames; cleared=755/755.
Delete Units (auto queue_free): queue_free calls 0.206 ms, plus 16.157 ms waiting two process frames; targets still linked=0.
Reset complete.
```

有效性说明：

- 显式 `Linked ... 28.12 us/unit` 明显高于同一轮自动模式的 `3.21 us/unit` 和此前 10 万条显式的 `2.77 us/unit`，更像首次运行的冷启动/脚本首次写入抖动；需要预热后复测，不能据此认定显式比自动慢十倍。
- 两个 10 秒循环都是 601 帧，约 60 帧/秒；这是合成测试，不包含真实 RTS 的渲染、物理和 AI 负载。
- 显式 `death-call` 是 `BSL.sdel()` 同步清链耗时；自动 `death-call` 只测 `queue_free()` 调用，真正清理在帧末，两者不能直接横比。
- 最后的自动 `Delete Units` 在目标已删除后执行，`targets still linked=0` 同样不能证明“目标存活时删除 owner”的自动出边清理。
- 第一轮生成 201 个目标而不是 200，是当时 `Targets` SpinBox 的 step=100 造成的输入对齐；测试脚本后来已把 `Targets` 的 step 改为 1。

### 2.4 `bsl_rts_benchmark`：10000 单位 + 20001 目标（自动模式）

```text
Generated 10000 units and 20001 targets in 112.635 ms.
Linked 10000 units to 20001 targets (auto) in 37.362 ms (3.74 us/unit), failures=0.
RTS loop started: units=10000 targets=20001, auto, 5.0% retarget/frame, 5.0% deaths every 0.50 s, duration 10.0 s.
RTS loop stopped: frames=601, retargets=194693, failures=0, retarget ops avg=1.676 ms, max=3.202 ms, p99=2.765 ms; death events=19, killed=6227, death-call avg=0.195 ms, max=0.358 ms; remaining units=3773, targets=20001.
Delete Targets (auto queue_free): queue_free calls 5.769 ms, plus 49.955 ms waiting two process frames; cleared=3773/3773.
Delete Units (auto queue_free): queue_free calls 1.213 ms, plus 15.144 ms waiting two process frames; targets still linked=0.
Reset complete.
```

有效性说明：

- 这一轮不是高扇入：10000 单位、20001 目标，平均每个目标约 0.5 个引用单位。`20001` 也是旧 SpinBox step 造成的输入对齐。
- 但它是一个有效的 **10000 单位、每帧 5% 换目标** 压力数据：平均每帧约 1.7 ms，p99 约 2.8 ms，10 秒 601 帧（约 60 帧/秒）。
- `Delete Targets` 清空 3773/3773 有效；后面的 `Delete Units` 仍是在目标已删除后执行，目标状态检查没有意义。

### 2.5 `bsl_rts_benchmark`：100000 单位 + 1 目标（自动模式，高扇入删除）

```text
Mode selected: auto
Generated 100000 units and 1 targets in 454.565 ms.
Linked 100000 units to 1 targets (auto) in 286.493 ms (2.86 us/unit), failures=0.
RTS loop started: units=100000 targets=1, auto, 5.0% retarget/frame, 5.0% deaths every 0.50 s, duration 10.0 s.
RTS loop stopped: frames=260, retargets=763627, failures=0, retarget ops avg=6.831 ms, max=12.130 ms, p99=11.855 ms; death events=18, killed=60280, death-call avg=1.711 ms, max=2.601 ms; remaining units=39720, targets=1.
Delete Targets (auto queue_free): queue_free calls 0.004 ms, plus 39.018 ms waiting two process frames; cleared=39720/39720.
Delete Units (auto queue_free): queue_free calls 10.984 ms, plus 101.014 ms waiting two process frames; targets still linked=0.
Reset complete.
```

有效性说明：

- 这是真正的高扇入删除测试：1 个目标被 39720 个存活单位引用，删除目标后 `cleared=39720/39720`，自动清理正确。
- 这一轮循环只有 260 帧/10 秒，约 26 帧/秒；100000 单位、每帧 5% 换目标在该机器上不能保持 60 帧。
- 换目标只指向唯一目标，主要测到重复 `alink(同一目标)` 的验证/去重开销；如果目标真的在多个目标之间切换，成本可能更高。
- `Delete Units` 在目标已经删除后执行，`targets still linked=0` 仍然不能证明目标存活时的 owner-first 出边清理。
- 39720 个单位的批量删除等待约 101 ms（包含两帧等待和引擎释放节点），这是单帧里一次性删除大量节点的实际风险。

---

## 3. 数据汇总

### 3.1 一次性建链（`bsl_benchmark`）

| 测试 | 结果 |
|---|---:|
| 100000 对节点生成 | 832.8 ~ 902.3 ms，约 8.3 ~ 9.0 µs/对 |
| 100000 条显式链接 | 276.649 ms，2.77 µs/条 |
| 100000 条自动链接 | 342.435 ms，3.42 µs/条 |
| 100000 条自动链接，单目标高扇入 | 286.493 ms，2.86 µs/条 |
| 100000 owner 显式删除（有链接） | 152.830 ms，1.53 µs/owner |
| 100000 目标自动删除 | `cleared=100000/100000`，等待约 340 ms（含两帧和引擎释放） |

### 3.2 RTS 循环（每次 10 秒，每帧 5% 单位换目标）

| 单位数 / 目标数 | 模式 | 帧数 | 换目标平均 / p99 / 最大 | 结果 |
|---|---|---:|---:|---|
| 2000 / 201 | 显式 | 601 | 0.306 / 0.484 / 1.252 ms | 通过，约 60 帧/秒 |
| 2000 / 201 | 自动 | 601 | 0.329 / 0.529 / 0.595 ms | 通过，约 60 帧/秒 |
| 10000 / 20001 | 自动 | 601 | 1.676 / 2.765 / 3.202 ms | 通过，约 60 帧/秒 |
| 100000 / 1 | 自动 | 260 | 6.831 / 11.855 / 12.130 ms | 约 26 帧/秒，不能保 60 帧 |

补充：

- 2000 单位一轮：19 次死亡事件共杀死 1245 单位，剩余 755。
- 10000 单位一轮：19 次死亡事件共杀死 6227 单位，剩余 3773。
- 100000 单位一轮：18 次死亡事件共杀死 60280 单位，剩余 39720。
- 所有循环 `failures=0`。
- 自动删除目标的等待时间包含两个 `process_frame` 等待，不能全部算成插件开销。

---

## 4. 结论

### 4.1 本次可以确认的

- 显式模式在 10 万条链接规模下，建链约 2.77 µs/条，删除 owner 约 1.53 µs/个；这台机器上表现稳定。
- 自动模式建链约 2.86 ~ 3.42 µs/条，比显式多约 0.1 ~ 0.65 µs/条，符合额外的 instance binding 和双表开销预期。
- 自动模式下，目标被 `queue_free()` 销毁后，直接成员引用会被清空；10 万目标测试清空了 100000/100000，高扇入目标删除清空了 39720/39720。
- 2000 单位、每帧 5% 换目标时，插件循环平均约 0.3 ms/帧，p99 约 0.5 ms，10 秒保持约 60 帧。
- 10000 单位、每帧 5% 换目标时，插件循环平均约 1.7 ms/帧，p99 约 2.8 ms，10 秒保持约 60 帧；但这只是合成场景，不包括真实 RTS 其他逻辑。
- 100000 单位、每帧 5% 换目标时，循环只有约 26 帧/秒，已经不适合作为 60 帧实时 RTS 的常规规模。
- 一个目标被数万单位引用后删除，清理正确，但会有明显的一次性清链成本；大量单位同帧死亡也会造成帧末压力，需要分帧删除。

### 4.2 这项测试没有证明的

- 没有测试 Android/移动端。
- 没有测试长时间运行（内存增长、表碎片、重复场景切换）。
- 没有测试真实 RTS 的完整帧预算（物理、寻路、渲染、AI、网络）。
- 没有测试引用者和目标同帧销毁、场景整体卸载、自定义 setter 重入、插件卸载时仍有活动自动链接等自动模式边界。
- 没有测试目标还活着时删除 owner 的自动出边清理；多轮日志中的 `Delete Units` 都是在目标已删除后执行的。
- 没有做内存占用统计；自动模式的 instance binding 和两套表的内存开销没有量化。
- 没有用 release 模板 DLL 单独对比；日志来自 Godot 运行环境。
- 显式模式首次 2000 单位建链的 28.12 µs/unit 是异常点，需要预热后复测确认。

### 4.3 适用范围判断

- **适合**：UI 对实体的引用；单位当前目标、建筑引用、当前选中目标等“目标变化不频繁”的引用；几千单位规模、换目标按事件触发而不是每帧全量的 RTS。
- **需要控制**：单位数千到 1 万左右时，换目标比例要控制；大批单位死亡或超高扇入目标死亡要分帧处理。
- **不适合作为常规 60 帧方案**：100000 单位、每帧 5% 换目标的实时 RTS。
- **不适合**：数组/字典中的目标列表自动清理、跨线程、跨进程、完全依赖原生 `free()` 的显式链接。

---

## 5. 复现方式

```powershell
cd D:\游戏开发\GODOT\C++插件开发
# 先确保已用最新源码重新编译并复制 DLL，然后重启编辑器
```

在 Godot 中运行：

```text
res://addons/bsl/tests/bsl_benchmark.tscn
res://addons/bsl/tests/bsl_rts_benchmark.tscn
```

RTS 场景的高扇入复现场景：

```text
Targets = 1
Units = 10000 或 100000
Mode = Auto / Explicit 分别测
Generate → Link All → Delete Targets
```

“目标存活时删除 owner”的复测：

```text
Reset → Generate → Link All → Delete Units
# 不要先点 Delete Targets
```

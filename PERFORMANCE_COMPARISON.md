# RNOH 性能对比方案与进展

## 分支结构总览

```
main (RNOH 0.77.33) ─┬─ bisheng-enabled     毕昇编译器开启
                     ├─ bisheng-disabled     毕昇编译器关闭（LLVM默认）
                     ├─ hermes               Hermes JS引擎（基准）
                     ├─ jsvm                 JSVM(V8) JS引擎
                     ├─ ltpo-off             0.77.19：无LTPO
                     ├─ ltpo-2档             0.77.20：2档LTPO
                     └─ ltpo-4档             0.77.72：4档LTPO增强
```

---

## 一、毕昇编译器对比

### 对比维度
编译器优化对 Native C++ 代码（RNOH TurboModule、JSI Runtime）运行效率的影响。

### 分支配置

| 分支 | build-profile.json5 | CMakeLists.txt | 说明 |
|------|---------------------|----------------|------|
| `bisheng-enabled` | `"nativeCompiler": "BiSheng"` | `target_link_libraries(rnoh_app PUBLIC rnoh rnoh_optimization_options)` | 毕昇AOT编译 + RNOH优化选项 |
| `bisheng-disabled` | 无 nativeCompiler（默认LLVM clang） | `target_link_libraries(rnoh_app PUBLIC rnoh)` | 对照基准 |

### 改动文件
- `build-profile.json5`：app products buildOption 中添加 nativeCompiler
- `entry/src/main/cpp/CMakeLists.txt`：链接 rnoh_optimization_options（毕昇专用编译/链接优化标记）

### 推送状态
已推送至远端 `origin`

### 测量指标
- CPU 占用（hiprofiler）
- Native 方法耗时（callSync trace）
- 屏幕功耗（SmartPerf-Host，需硬件支持）

---

## 二、JS引擎对比（Hermes vs JSVM）

### 对比维度
不同JS虚拟机对JS执行性能、内存占用、启动速度的影响。

### 分支配置

| 分支 | CMakeLists.txt | Index.ets rnInstanceConfig | 说明 |
|------|---------------|---------------------------|------|
| `hermes` | `set(USE_HERMES ON)` | 无 jsvmInitOptions | Hermes自研引擎基准 |
| `jsvm` | `set(USE_HERMES 0)` | `jsvmInitOptions: JSVM_INIT_OPTIONS_PRESET.DEFAULT` | JSVM(V8)默认配置 |

### 改动文件
- `entry/src/main/cpp/CMakeLists.txt`：USE_HERMES 编译时开关
- `entry/src/main/ets/pages/Index.ets`：JSVM下添加 jsvmInitOptions + import JSVM_INIT_OPTIONS_PRESET

### 推送状态
仅本地，待推送

### JSVM 预设轮转（无需C++重编）

一次 C++ 编译后，仅改 Index.ets 即可秒级轮转：

| 预设 | V8 flags | 适用场景 |
|------|---------|---------|
| `DEFAULT` | 无 | 基准 |
| `LOW_MEMORY` | `--incremental-marking-hard-trigger=40 --min-semi-space-size=1 --max-semi-space-size=4` | 内存受限设备 |
| `HIGH_PERFORMANCE` | `--incremental-marking-hard-trigger=80 --min-semi-space-size=16 --max-semi-space-size=16` | 高性能场景 |
| 自定义 | 如 `["--max-old-space-size=256"]` | 精细调优 |

### Bundle 格式注意
公平对比必须使用纯JS bundle（`--js-engine=any`），因JSVM无法加载HBC字节码。

| 格式 | Hermes | JSVM | 打包命令 |
|------|--------|------|---------|
| 纯JS bundle.harmony.js | 支持 | 支持 | `react-native bundle-harmony --dev=false --minify=true --js-engine=any` |
| HBC hermes_bundle.hbc | 支持 | 不支持 | `react-native bundle-harmony --dev=false --minify=true --js-engine=hermes` |

### 测量指标
- JS启动耗时（ReactMarker RUN_JS_BUNDLE_START→STOP）
- 首帧时间（ReactMarker CONTENT_APPEARED）
- FPS均值/分位（hiprofiler）
- 内存占用（hiprofiler live_process）
- CPU占用

### 核心差异

| 维度 | Hermes | JSVM |
|------|--------|------|
| 底层引擎 | Hermes自研 | V8（OH NDK封装） |
| JSI实现 | 原生Runtime | 适配层翻译OH_JSVM_*调用 |
| 代码缓存 | HBC字节码 | L1磁盘+L2内存CodeCache |
| 调试支持 | 完整Inspector | Stub |
| 包体积 | 需打包libhermes.so(~6MB) | 系统libjsvm.so，可选USE_JSVM_ONLY=1剥离hermes |

---

## 三、LTPO自适应帧率对比

### 对比维度
Native动画LTPO自适应帧率对功耗、帧率稳定性的影响。

### 分支配置

| 分支 | RNOH版本 | LTPO行为 | oh-package.json5 |
|------|---------|---------|-----------------|
| `ltpo-off` | 0.77.19 | 无LTPO，VSyncListener固定60fps | `"@rnoh/react-native-openharmony": "0.77.19"` |
| `ltpo-2档` | 0.77.20 | DisplaySoloist，≤10mm/s→30fps，>10mm/s→60fps | `"@rnoh/react-native-openharmony": "0.77.20"` |
| `ltpo-4档` | 0.77.72 | DisplaySoloist，30/60/90/120fps + 迟滞阈值防跳变 | `"@rnoh/react-native-openharmony": "0.77.72"` |

### 改动文件
- `oh-package.json5`：RNOH依赖版本号
- `entry/oh-package.json5`：同上

### 推送状态
仅本地，待推送

### LTPO实现原理

| 阶段 | 实现 |
|------|------|
| 帧调度替代 | OH_DisplaySoloist替代VSyncListener驱动动画帧 |
| 速度采集 | Spring/FrameBased/Decay三种Driver每帧计算动画速度 |
| 速度→帧率映射 | m_velocity * 25.4 * scaleRatioDpi → mm/s；≤10→30fps，>10→60fps（v0.77.72扩展为4档） |
| 多动画聚合 | 取所有活跃动画帧率的max，确保快速动画不被拖慢 |
| 动态调帧率 | OH_DisplaySoloist_SetExpectedFrameRateRange，范围0-120Hz |
| 生命周期 | 动画开始→subscribe，动画完成→unsubscribe |

仅translateX/translateY触发帧率重算。JS动画（useNativeDriver:false）不支持LTPO。

### API隔离
- API ≥ 20：LTPO生效
- API < 20：自动禁用回退VSyncListener固定60fps

### 版本间对比步骤
1. 切到目标分支 → ohpm install 重装依赖 → 编译运行
2. 运行同一慢动画场景（如translateX平移）
3. hiprofiler采集功耗&FPS
4. 三分支交叉对比

### 测量指标
- 屏幕功耗（SmartPerf-Host，需LTPO设备）
- FPS均值/标准差（帧率跳变）
- 慢动画FPS（30fps降频收益）
- 快动画FPS（120fps提升收益）

### 预期对比结果

| 指标 | ltpo-off(0.77.19) | ltpo-2档(0.77.20) | ltpo-4档(0.77.72) |
|------|-------------------|-------------------|-------------------|
| 慢动画功耗 | 高(60fps) | 低(降30fps) | 低(降30fps) |
| 快动画功耗 | 60fps | 60fps | 可升120fps |
| 帧率稳定性 | 稳定60 | 可能30↔60跳变 | 迟滞防跳变 |

---

## 四、通用测量工具

| 工具 | 用途 | 路径 |
|------|------|------|
| hiprofiler | FPS/CPU/内存/方法耗时 | HarmonyOS DevTools |
| SmartPerf-Host | 屏幕功耗（需硬件） | HarmonyOS性能工具 |
| hdc rport | Metro端口映射 | `hdc rport tcp:8081 tcp:8081` |
| measure-performance.sh | FPS+CPU+内存+功耗综合报告 | scripts/performance_measurement/ |

---

## 五、待完成事项

| 分支 | 状态 | 后续操作 |
|------|------|---------|
| bisheng-enabled | 已推送远端 | 编译验证 |
| bisheng-disabled | 已推送远端 | 编译验证 |
| hermes | 仅本地 | 推送远端 + 编译验证 |
| jsvm | 仅本地 | 推送远端 + 编译验证 + 预设轮转测试 |
| ltpo-off | 仅本地 | 推送远端 + ohpm install重装 + 低版本API适配 |
| ltpo-2档 | 仅本地 | 推送远端 + ohpm install重装 + 低版本API适配 |
| ltpo-4档 | 仅本地 | 推送远端 + ohpm install重装 + 可能需恢复onCreate双参数签名 |

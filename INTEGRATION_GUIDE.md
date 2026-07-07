# RN 双 Instance Tab 切换 - 鸼蒙侧对接文档

## 1. RN 工程概述

| 项目 | 值 |
|---|---|
| RN 工程名 | `AwesomeProject` |
| RN 版本 | `0.77.x` |
| rn-harmony 版本 | `@react-native-oh/react-native-harmony ^0.77.72` |
| Bundle 入口文件 | `index.js` |

## 2. 已注册组件（appKey）

本次改造将单一组件拆分为**两个独立注册的组件**，供鸿蒙侧两个 `RNInstance` 分别加载：

| appKey | 组件名 | 文件 | 功能描述 |
|---|---|---|---|
| `AwesomeProject_Home` | `HomePage` | `HomePage.tsx` | 主页占位页，居中显示"主页"标题和说明文字 |
| `AwesomeProject_AntiIdle` | `AntiIdleDemoPage` | `App.tsx` | 防空跑演示页，包含轮播图、4 种 JS 动画、状态监控面板、心跳日志 |

**关键点：** 两个组件打包在**同一个 JS bundle** 中，鸿蒙侧两个 `RNInstance` 加载同一个 bundle 文件，通过不同的 `appKey` 参数选择渲染不同组件。

注册代码（`index.js`）：

```js
import {AppRegistry} from 'react-native';
import HomePage from './HomePage';
import AntiIdleDemoPage from './App';
import {name as appName} from './app.json';

AppRegistry.registerComponent(`${appName}_Home`, () => HomePage);
AppRegistry.registerComponent(`${appName}_AntiIdle`, () => AntiIdleDemoPage);
```

## 3. Bundle 生成

### 3.1 开发模式（带调试）

```bash
npm run dev
# 等价于: react-native bundle-harmony --dev
```

### 3.2 生产模式

```bash
npx react-native bundle-harmony --platform harmony --dev false --entry-file index.js --bundle-output harmony/entry/src/main/resources/rawfile/index.bundle --assets-dest harmony/entry/src/main/resources/rawfile
```

产物位置：

| 产物 | 路径 |
|---|---|
| JS Bundle | `harmony/entry/src/main/resources/rawfile/index.bundle` |
| 静态资源 | `harmony/entry/src/main/resources/rawfile/assets/` |

将上述产物复制到 TestApplication 工程的对应 `rawfile` 目录即可。

## 4. 鸿蒙侧实现方案

### 4.1 整体架构

```
┌─────────────────────────────────┐
│          Tabs (鸿蒙原生)          │
│  ┌───────────┬───────────────┐  │
│  │  TabContent│  TabContent   │  │
│  │           │               │  │
│  │ RNInstance│  RNInstance   │  │
│  │  (Home)   │  (AntiIdle)   │  │
│  │           │               │  │
│  └───────────┴───────────────┘  │
│  ┌───────────┬───────────────┐  │
│  │  主页 Tab │ 防空跑 Tab    │  │
│  └───────────┴───────────────┘  │
└─────────────────────────────────┘
```

- 鸿蒙侧使用原生 `Tabs` 组件做 Tab 切换
- 每个 `TabContent` 内嵌一个 `RNInstance`（或 `RNView`），通过 `appKey` 指定渲染哪个 RN 组件
- 两个 `RNInstance` 加载**同一个 bundle**，但 `appKey` 不同

### 4.2 appKey 对照表

鸿蒙侧创建 `RNInstance` 时，需传入以下 `appKey`：

| Tab | appKey 值 | 说明 |
|---|---|---|
| 主页 Tab | `"AwesomeProject_Home"` | 对应 RN 中的 `HomePage` 组件 |
| 防空跑 Tab | `"AwesomeProject_AntiIdle"` | 对应 RN 中的 `AntiIdleDemoPage` 组件 |

### 4.3 参考代码（.ets）

以下是鸿蒙侧 Tab 切换页面的参考实现，请根据 TestApplication 中实际的 RNInstance 初始化方式调整 API 调用：

```ets
import { RNInstance, RNView } from '@react-native-oh/react-native-harmony';

@Entry
@Component
struct IndexPage {
  @State currentTab: number = 0
  private homeInstance: RNInstance | null = null
  private antiIdleInstance: RNInstance | null = null

  aboutToAppear() {
    // 创建两个 RNInstance，分别加载同一个 bundle，appKey 不同
    this.homeInstance = new RNInstance({
      bundlePath: 'index.bundle',
      appKey: 'AwesomeProject_Home',
    })
    this.homeInstance.start()

    this.antiIdleInstance = new RNInstance({
      bundlePath: 'index.bundle',
      appKey: 'AwesomeProject_AntiIdle',
    })
    this.antiIdleInstance.start()
  }

  aboutToDisappear() {
    this.homeInstance?.stop()
    this.antiIdleInstance?.stop()
  }

  build() {
    Column() {
      Tabs({ index: this.currentTab }) {
        TabContent() {
          if (this.homeInstance) {
            RNView({ instance: this.homeInstance })
          }
        }
        .tabBar('主页')

        TabContent() {
          if (this.antiIdleInstance) {
            RNView({ instance: this.antiIdleInstance })
          }
        }
        .tabBar('防空跑')
      }
      .onChange((index: number) => {
        this.currentTab = index
      })
      .height('100%')
    }
  }
}
```

**注意：** 上述代码中 `RNInstance` 和 `RNView` 的 API 以 `@react-native-oh/react-native-harmony` 的实际版本为准。0.72/0.73/0.77 版本的 API 略有差异，请参照 TestApplication 中已有的单 Instance 初始化代码，将其复制一份并修改 `appKey` 参数即可。

### 4.4 页面路由配置

在 `main_pages.json` 中注册上述页面：

```json
{
  "src": [
    "pages/IndexPage"
  ]
}
```

## 5. 注意事项

### 5.1 Bundle 产物部署

每次 RN 工程代码变更后，需重新生成 bundle 并将产物复制到 TestApplication 的 `rawfile` 目录：

```bash
# 在 RN 工程目录执行
npm run dev

# 将产物复制到 TestApplication
# bundle 文件: harmony/entry/src/main/resources/rawfile/index.bundle
# 资源目录: harmony/entry/src/main/resources/rawfile/assets/
```

### 5.2 双 Instance 资源开销

- 两个 `RNInstance` 各自拥有独立的 JS 运行环境，内存开销约为单 Instance 的 2 倍
- 当前两个页面之间**不需要通信**，各自独立运行
- 如未来需要通信，可通过自定义 TurboModule 或 `DeviceEventEmitter` 实现

### 5.3 Tab 切换时的生命周期

- 鸼蒙 `Tabs` 切换 Tab 时，非当前 Tab 的 `TabContent` 不会被销毁（默认行为），两个 RNInstance 始终存活
- 防空跑页面的定时器、动画等在切换到主页 Tab 后仍会继续运行（符合防空跑需求）
- 如需在切换时暂停/恢复动画，需后续通过 TurboModule 通信实现

### 5.4 appKey 不可修改

`appKey` 是 RN 侧 `AppRegistry.registerComponent` 注册时的字符串，鸿蒙侧必须与 RN 侧完全一致：
- `AwesomeProject_Home` （注意是下划线 `_`，不是中划线 `-`）
- `AwesomeProject_AntiIdle`

## 6. 验证步骤

1. 在 RN 工程执行 `npm run dev` 生成 bundle
2. 将 bundle 产物复制到 TestApplication 的 rawfile 目录
3. 在 TestApplication 中实现 `IndexPage`（双 RNInstance + Tabs）
4. 编译运行 TestApplication
5. 验证：主页 Tab 显示"主页"占位页内容
6. 验证：防空跑 Tab 显示轮播图 + 动画 + 监控面板
7. 验证：Tab 切换后防空跑页面的动画和定时器仍在运行（查看 `[ANTI_IDLE]` 日志）

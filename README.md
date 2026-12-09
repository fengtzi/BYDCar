# 比亚迪风格车控 App · 蓝牙无感解锁

个人自用的 iOS 车控工具：界面模仿比亚迪官方 App 的深色车控风格，核心能力是**蓝牙无感解锁 / 上锁**——手机靠近车辆自动开门，远离自动落锁。

> ⚠️ **重要说明（请先读）**
>
> 比亚迪原厂「手机蓝牙钥匙」使用的是**未公开的私有加密协议**，需要原厂车机证书与配对流程才能实现，第三方 App 无法直接复刻。
>
> 本项目提供的是**通用无感方案**，分两层：
> 1. **距离判定层**（已完整实现）：手机通过 BLE 信标强度（RSSI）判定与车辆的相对距离，包含滞回、延时确认、边沿触发、冷却四重防抖。
> 2. **动作执行层**（可插拔）：把「解锁 / 上锁」指令发往 —— 蓝牙 GATT 写入（ESP32/车机中继）、HTTP 网关（HomeAssistant / 自建服务）、或演示模式（仅记录不执行）。
>
> 只要你在车上装一个能收发这两个动作的蓝牙中继（ESP32 成本约 20 元），即可实现真正的无感开锁。App 与中继之间的报文协议由你自定义（默认 `A1`=解锁、`A2`=上锁）。

---

## 一、功能清单

| 模块 | 内容 |
|---|---|
| 首页 | 车辆状态卡（电量/续航/车门/后备箱/车窗）、大圆锁车键、信号强度条、无感状态卡、快捷功能 |
| 车控 | 空调开关与温度调节、座椅加热、车窗/后备箱状态 |
| 能量 | 电量环、续航、里程、开始/停止充电 |
| 我的 | 车辆信息、无感设置入口、运行日志、设备状态、说明 |
| 无感引擎 | 滞回阈值、靠近/远离延时、边沿触发、动作冷却、信号老化保护 |
| 指令通道 | BLE GATT 写入 / HTTP 网关 / 演示模式 三选一 |
| 后台能力 | `bluetooth-central` + `bluetooth-peripheral` 后台模式、`CBCentralManagerOptionRestoreIdentifierKey` 状态恢复 |

## 二、目录结构

```
BYDCar/
├── project.yml                     # XcodeGen 工程描述（唯一真相源）
├── Sources/
│   ├── App/
│   │   ├── BYDCarApp.swift         # @main 入口
│   │   └── AppState.swift          # 全局状态协调器
│   ├── Models/
│   │   ├── AppSettings.swift       # 可配置项 + 校验
│   │   ├── VehicleState.swift      # 车辆状态与指令枚举
│   │   ├── LogEntry.swift          # 日志中心
│   │   └── SettingsStore.swift     # UserDefaults + Keychain 持久化
│   ├── Services/
│   │   ├── BLEManager.swift        # CoreBluetooth 扫描/广播/连接/写入
│   │   ├── ProximityEngine.swift   # ★ 无感判定状态机
│   │   └── CommandDispatcher.swift # 指令下发（BLE / HTTP / 演示）
│   ├── Views/
│   │   ├── Theme.swift             # 视觉规范与通用组件
│   │   ├── RootView.swift          # 根容器 + 底部导航
│   │   ├── HomeView.swift          # 首页
│   │   ├── ControlView.swift       # 车控页
│   │   ├── EnergyView.swift        # 能量页
│   │   ├── MineView.swift          # 我的页
│   │   ├── SettingsView.swift      # 无感设置页
│   │   └── LogView.swift           # 日志页
│   └── Resources/
│       ├── Info.plist              # 含后台蓝牙模式与权限描述
│       └── Assets.xcassets/
├── Tests/
│   └── ProximityEngineTests.swift  # 无感引擎单元测试（9 个用例）
├── scripts/
│   ├── build_ipa.sh                # macOS 本地打包脚本
│   ├── check_syntax.py             # Swift 语法结构检查
│   ├── check_symbols.py            # 跨文件符号一致性检查
│   ├── verify_proximity_logic.py   # 无感逻辑等价验证（无 Swift 环境可跑）
│   └── rebrand_ipa.py              # 批量改 IPA 包名/显示名（Windows 可用）
└── .github/workflows/
    └── build-ipa.yml               # 云端构建流水线
```

## 三、出 IPA 的三种方式

### 方式 A：GitHub Actions 云端构建（推荐，无需 Mac）

1. 把 `BYDCar/` 整个目录推到任意 GitHub 仓库。
2. 仓库 → **Actions** → 选择 **Build IPA** → **Run workflow**。
3. 等待约 3–5 分钟，在 Artifacts 里下载 `BYDCar-unsigned-ipa`（内含 `BYDCar-unsigned.ipa`）。
4. 导入「全能签」重签即可。

> 流水线会先跑单元测试，测试不过则不会产出 IPA。

### 方式 B：本地 Mac 打包

```bash
brew install xcodegen
cd BYDCar
./scripts/build_ipa.sh
```

产物：`BYDCar-unsigned.ipa`（已剥离 `_CodeSignature` 与 `embedded.mobileprovision`）。

### 方式 C：本机 Xcode 调试

```bash
xcodegen generate --spec project.yml
open BYDCar.xcodeproj
```
在 Xcode 里选好 Team 即可直接真机运行。

## 四、用「全能签」重签安装

### 4.1 建议先改包名（可选但推荐）

全能签改包名有时会与证书描述文件不匹配导致签名失败。用自带的脚本在 Windows 上先改好：

```bash
python scripts/rebrand_ipa.py BYDCar-unsigned.ipa BYDCar-rebranded.ipa com.yourname.bydcar 我的车控
```

脚本会同步改写 `CFBundleIdentifier`、`CFBundleName`、`CFBundleDisplayName`，并校验可执行文件完整、后台模式声明未丢失。

### 4.2 全能签操作步骤

1. 把 `BYDCar-unsigned.ipa`（或改包后的 `.ipa`）导入全能签。
2. 选择你的证书（Apple ID 证书或商业证书）。
3. 如果上一步已改过包名，这里选择对应的包 ID；若未改，**必须手动修改 Bundle ID** 为 `com.yourname.bydcar` 之类的唯一值，否则可能与他人 App 冲突或证书不匹配。
4. 如提示缺少描述文件，选择全能签自动生成/续签。
5. 签名后安装。
6. 首次启动会请求蓝牙权限，**必须允许**；并到「设置 → 通用 → 后台 App 刷新」中允许本 App 使用蓝牙。

### iOS 侧注意事项

| 事项 | 说明 |
|---|---|
| 后台扫描 | 已声明 `bluetooth-central`，但 iOS 会合并后台扫描回调，RSSI 采样间隔不保证实时，阈值需按实测调整 |
| 后台广播 | 已声明 `bluetooth-peripheral`，"手机即钥匙"模式依赖车端持续扫描手机广播 |
| 强制退出 App | 用户手动上滑杀 App 后，iOS 不会再唤醒它做后台蓝牙。这是 iOS 限制，不是 App 缺陷 |
| 免费证书 | 全能签的免费 Apple ID 证书 7 天过期，到期重签即可；App 本体无网络请求，不受证书影响 |
| 后台被杀 | 若系统回收进程，`CBCentralManagerOptionRestoreIdentifierKey` 会在下次启动时恢复连接状态 |

## 五、无感参数怎么调

在 App 内「我的 → 蓝牙无感解锁设置」：

| 参数 | 默认 | 含义与调法 |
|---|---|---|
| 解锁阈值 | `-62 dBm` | 越接近（信号越强）越早解锁。室内通常 -55~-70，车外 -75~-95 |
| 上锁阈值 | `-78 dBm` | **必须低于解锁阈值**，形成滞回区间防止抖动（App 会自动校正） |
| 靠近确认延时 | `1.5 秒` | 防止路过误开，建议 2–3 秒 |
| 远离确认延时 | `15 秒` | 防止短暂走开误锁，建议 20–30 秒 |
| 动作冷却间隔 | `8 秒` | 两次动作最小间隔 |

**调参方法**：先选「演示模式」，让 App 跑着，观察首页信号强度条上 RSSI 的实际波动范围，然后把「解锁阈值」设在**你日常靠近时的最强信号**附近，「上锁阈值」比它低 12–20 dBm。

## 六、接自己的车（三种接入方式）

### 1. ESP32 蓝牙中继（最简单）

ESP32 端用 NimBLE 建一个自定义 Service（含一个可写 Characteristic），收到 `A1` 就拉高继电器（开门），收到 `A2` 就断开继电器（关门）。App 端：
- 下发通道选 **蓝牙写入**
- 目标 Service UUID 填 ESP32 的 UUID
- 写入 Characteristic UUID 填对应特征
- 解锁载荷 `A1`，上锁载荷 `A2`

### 2. HTTP 网关（最灵活）

车机 / HomeAssistant / 中控上有 Web 服务时：
- 下发通道选 **HTTP 网关**
- 网关地址填 `http://192.168.x.x:8080`
- 解锁/上锁接口路径按需填写
- 访问令牌填 Bearer Token（存于 Keychain，不落盘明文）

请求体形如：
```json
{ "command": "unlock", "timestamp": "2026-12-09T11:04:15+08:00" }
```

### 3. 手机即钥匙（手机广播，车端识别）

选「手机即钥匙」模式，手机作为 BLE 外设广播身份标识（Service UUID + 名称 + 唯一后缀），车端模块扫描并识别。需要车端配合实现对应的匹配逻辑。

## 七、已验证 / 未验证

**已验证（本机可复现）**
- ✅ Swift 源码语法结构检查通过 —— `python scripts/check_syntax.py`（18 个文件，0 错误）
- ✅ 跨文件符号一致性检查通过 —— `python scripts/check_symbols.py`（46 个类型，0 问题）
- ✅ 无感判定逻辑等价验证通过 —— `python scripts/verify_proximity_logic.py`（29 项断言全绿，覆盖滞回/延时/边沿/冷却/开关/完整周期/载荷解析）
- ✅ IPA 改包脚本验证通过 —— `python scripts/rebrand_ipa.py`（用构造的测试包验证：包名/显示名/后台模式声明/可执行文件完整性）
- ✅ 工程配置 YAML 校验通过 —— `project.yml` 与 `build-ipa.yml` 均可正常解析

**未验证（需 macOS 环境）**
- ⚠️ Xcode 实际编译（本机为 Windows，无 Xcode/Swift 编译器）
- ⚠️ 单元测试实际执行（`Tests/ProximityEngineTests.swift` 已写好，CI 会自动跑）
- ⚠️ 真机蓝牙行为与实际车辆联动

CI 流水线已内置「跑测试 → 测试通过才打包」的门槛，因此第一次跑 Actions 时若编译失败会立刻暴露。

## 八、免责声明

本项目仅供个人学习与自用车辆改造，不含任何比亚迪原厂代码、协议或密钥，不得用于未经授权的第三方车辆。如造成车辆损坏或安全事故，责任自负。

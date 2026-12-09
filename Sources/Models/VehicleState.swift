import Foundation

/// 车辆状态模型。数据来源可插拔：演示数据 / 云端 API / 车机网关。
struct VehicleState: Equatable {
    var plate: String = "粤B·A8888"
    var modelName: String = "比亚迪 汉 EV 冠军版"
    var nickname: String = "我的小汉"
    var isLocked: Bool = true
    var doorsOpen: [String] = []
    var trunkOpen: Bool = false
    var windowsOpen: Bool = false
    var batteryPercent: Double = 78
    var rangeKm: Int = 402
    var mileageKm: Int = 18422
    var cabinTemp: Double = 23.5
    var acOn: Bool = false
    var acTargetTemp: Double = 23
    var charging: Bool = false
    var chargingSoc: Double = 0
    var seatHeatLevel: Int = 0
    /// 车辆是否处于行驶状态（行驶中不应自动上锁）。
    var isMoving: Bool = false
    var updatedAt: Date = Date()

    var allDoorsClosed: Bool { doorsOpen.isEmpty }
}

/// 需要下发到车辆的控制指令。
enum VehicleCommand: String, Equatable {
    case lock
    case unlock
    case startClimate
    case stopClimate
    case setClimateTemp
    case startCharging
    case stopCharging
    case findVehicle
    case toggleSeatHeat

    var displayName: String {
        switch self {
        case .lock: return "上锁"
        case .unlock: return "解锁"
        case .startClimate: return "开启空调"
        case .stopClimate: return "关闭空调"
        case .setClimateTemp: return "设置温度"
        case .startCharging: return "开始充电"
        case .stopCharging: return "停止充电"
        case .findVehicle: return "寻车"
        case .toggleSeatHeat: return "座椅加热"
        }
    }
}

/// 指令下发结果。
enum CommandResult: Equatable {
    case success(String)
    case failure(String)
    case skipped(String)

    var isSuccess: Bool { if case .success = self { return true }; return false }

    var message: String {
        switch self {
        case .success(let m), .failure(let m), .skipped(let m): return m
        }
    }
}

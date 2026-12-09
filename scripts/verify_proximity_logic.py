"""ProximityEngine 的 Python 等价实现，用于在无 Swift 编译器的环境下验证判定逻辑。

逻辑与 Sources/Services/ProximityEngine.swift 保持一致：
  - 滞回区间（unlockRSSIThreshold / lockRSSIThreshold）
  - 延时确认（unlockDelaySeconds / lockDelaySeconds）
  - 边沿触发（同一靠近周期只解锁一次）
  - 动作冷却（actionCooldownSeconds）
"""
import sys

UNLOCK = "shouldUnlock"
LOCK = "shouldLock"


class Engine:
    def __init__(self, unlock=-62, lock=-78, unlock_delay=1.0,
                 lock_delay=10.0, cooldown=5.0,
                 auto_unlock=True, auto_lock=True):
        self.unlock_thr = unlock
        self.lock_thr = lock
        self.unlock_delay = unlock_delay
        self.lock_delay = lock_delay
        self.cooldown = cooldown
        self.auto_unlock = auto_unlock
        self.auto_lock = auto_lock

        self.state = "unknown"
        self.in_near_zone = False
        self.unlock_fired_in_zone = False
        self.near_since = None
        self.far_since = None
        self.last_action_at = None

    def _can_act(self, now, force=False):
        if force:
            return True
        if self.last_action_at is None:
            return True
        return (now - self.last_action_at) >= self.cooldown

    def handle(self, rssi, now, force=False):
        if rssi >= self.unlock_thr:
            if not self.in_near_zone:
                self.in_near_zone = True
                self.unlock_fired_in_zone = False
                self.near_since = now
                self.far_since = None
                self.state = "near"
            dwell = now - (self.near_since if self.near_since is not None else now)
            if (not self.unlock_fired_in_zone and self.auto_unlock
                    and dwell >= self.unlock_delay and self._can_act(now, force)):
                self.unlock_fired_in_zone = True
                self.last_action_at = now
                return UNLOCK
            return None

        if rssi <= self.lock_thr:
            if self.in_near_zone:
                if self.far_since is None:
                    self.far_since = now
                dwell = now - (self.far_since if self.far_since is not None else now)
                if dwell >= self.lock_delay:
                    self.in_near_zone = False
                    self.unlock_fired_in_zone = False
                    self.near_since = None
                    self.far_since = None
                    self.state = "far"
                    if self.auto_lock and self._can_act(now, force):
                        self.last_action_at = now
                        return LOCK
            elif self.state == "unknown":
                self.state = "far"
            return None

        self.near_since = None
        self.far_since = None
        return None


FAILURES = []


def check(name, actual, expected):
    if actual != expected:
        FAILURES.append(f"{name}: 期望 {expected!r}, 实际 {actual!r}")
        print(f"  ✗ {name}: 期望 {expected!r}, 实际 {actual!r}")
    else:
        print(f"  ✓ {name}")


def test_unlock_after_dwell():
    e = Engine(unlock_delay=1.0)
    t0 = 0.0
    check("首次强信号不立即解锁", e.handle(-50, t0), None)
    check("未到延时不解锁", e.handle(-50, t0 + 0.5), None)
    check("超过延时触发解锁", e.handle(-50, t0 + 1.2), UNLOCK)


def test_hysteresis():
    e = Engine(unlock_delay=0, cooldown=0)
    check("强信号触发解锁", e.handle(-50, 0.0), UNLOCK)
    check("滞回区间内不上锁", e.handle(-70, 1.0), None)
    check("状态保持靠近", e.state, "near")


def test_lock_requires_dwell():
    e = Engine(unlock_delay=0, lock_delay=10, cooldown=0)
    e.handle(-50, 0.0)
    check("远离未到延时不上锁", e.handle(-95, 2.0), None)
    check("远离超过延时触发上锁", e.handle(-95, 12.5), LOCK)
    check("状态变为远离", e.state, "far")


def test_no_repeat_unlock():
    e = Engine(unlock_delay=0, cooldown=0)
    check("首次解锁", e.handle(-50, 0.0), UNLOCK)
    check("持续靠近不重复解锁(30s)", e.handle(-50, 30.0), None)
    check("持续靠近不重复解锁(60s)", e.handle(-52, 60.0), None)


def test_cooldown():
    e = Engine(unlock_delay=0, lock_delay=0, cooldown=30)
    check("首次解锁", e.handle(-50, 0.0), UNLOCK)
    e.handle(-95, 1.0)
    check("冷却期内不重复解锁", e.handle(-50, 2.0), None)


def test_auto_unlock_disabled():
    e = Engine(unlock_delay=0, auto_unlock=False)
    check("关闭自动解锁不触发", e.handle(-50, 0.0), None)


def test_auto_lock_disabled():
    e = Engine(unlock_delay=0, lock_delay=0, cooldown=0, auto_lock=False)
    e.handle(-50, 0.0)
    check("关闭自动上锁不触发", e.handle(-95, 1.0), None)


def test_leave_and_return_cycle():
    """完整周期：靠近解锁 → 远离上锁 → 再次靠近再次解锁。"""
    e = Engine(unlock_delay=0, lock_delay=0, cooldown=0)
    check("第一次靠近解锁", e.handle(-50, 0.0), UNLOCK)
    check("远离上锁", e.handle(-95, 5.0), LOCK)
    check("再次靠近再次解锁", e.handle(-50, 10.0), UNLOCK)


def test_hex():
    def hex_to_bytes(h):
        h = h.replace(" ", "").replace(",", "").replace("0x", "").lower()
        if len(h) == 0 or len(h) % 2 != 0:
            return []
        try:
            return [int(h[i:i + 2], 16) for i in range(0, len(h), 2)]
        except ValueError:
            return []

    check("A1 解析", hex_to_bytes("A1"), [0xA1])
    check("a1 b2 解析", hex_to_bytes("a1 b2"), [0xA1, 0xB2])
    check("奇数长度失败", hex_to_bytes("A"), [])
    check("非法字符失败", hex_to_bytes("ZZ"), [])


if __name__ == "__main__":
    for fn in [test_unlock_after_dwell, test_hysteresis, test_lock_requires_dwell,
               test_no_repeat_unlock, test_cooldown, test_auto_unlock_disabled,
               test_auto_lock_disabled, test_leave_and_return_cycle, test_hex]:
        print(f"\n[{fn.__name__}]")
        fn()

    print()
    if FAILURES:
        print(f"✗ {len(FAILURES)} 项断言失败")
        sys.exit(1)
    print("✓ 全部逻辑断言通过")

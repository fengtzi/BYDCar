"""批量修改 IPA 内的 Bundle ID 与显示名（Windows 下直接可用）。

用途：全能签虽然能改包名，但部分版本对「同包名覆盖安装」或
「与证书不匹配」处理不佳，先用本脚本改好包名再导入更稳妥。

用法：
    python scripts/rebrand_ipa.py 输入.ipa 输出.ipa 新BundleID [新显示名]

示例：
    python scripts/rebrand_ipa.py BYDCar-unsigned.ipa BYDCar-rebranded.ipa com.myname.bydcar 我的车控

依赖：仅标准库（zipfile / plistlib），无需第三方包。
说明：plistlib 输出 XML 格式的 plist，iOS 可正常读取。
"""
import plistlib
import sys
import zipfile
from pathlib import Path


def rebrand(src: Path, dst: Path, new_bundle_id: str, new_display_name: str | None) -> None:
    if dst.exists():
        dst.unlink()

    with zipfile.ZipFile(src, "r") as zin:
        names = zin.namelist()
        # IPA 结构：Payload/<Name>.app/<文件>  —— .app 是第二级目录
        info_candidates = [n for n in names if n.endswith(".app/Info.plist")]
        if not info_candidates:
            print(f"错误：{src} 中找不到 .app/Info.plist，可能不是有效的 IPA")
            sys.exit(1)
        info_path = sorted(info_candidates)[0]
        app_dir = info_path[: -len("/Info.plist")]   # 例：Payload/BYDCar.app

        with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as zout:
            for item in zin.infolist():
                data = zin.read(item.filename)

                if item.filename == info_path:
                    info = plistlib.loads(data)
                    old_bundle = info.get("CFBundleIdentifier", "(无)")
                    old_name = info.get("CFBundleDisplayName") or info.get("CFBundleName", "")
                    info["CFBundleIdentifier"] = new_bundle_id
                    if new_display_name:
                        info["CFBundleDisplayName"] = new_display_name
                        info["CFBundleName"] = new_display_name
                    data = plistlib.dumps(info)
                    print(f"App 包    : {app_dir}")
                    print(f"Bundle ID : {old_bundle}  ->  {new_bundle_id}")
                    print(f"显示名    : {old_name}  ->  {new_display_name or old_name}")

                zout.writestr(item, data)

    # 校验
    with zipfile.ZipFile(dst, "r") as z:
        out_names = z.namelist()
        if info_path not in out_names:
            print("错误：输出的 IPA 中缺少 Info.plist")
            sys.exit(1)
        got = plistlib.loads(z.read(info_path))
        exe = got.get("CFBundleExecutable")
        if exe and f"{app_dir}/{exe}" not in out_names:
            print(f"错误：可执行文件 {app_dir}/{exe} 不在包内")
            sys.exit(1)
        if got.get("CFBundleIdentifier") != new_bundle_id:
            print("错误：Bundle ID 未正确写入")
            sys.exit(1)

    print(f"可执行文件: {exe}")
    print(f"完成：{dst}  ({dst.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(1)
    rebrand(
        Path(sys.argv[1]),
        Path(sys.argv[2]),
        sys.argv[3],
        sys.argv[4] if len(sys.argv) > 4 else None,
    )

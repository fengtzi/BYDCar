"""GitHub 仓库创建 + 推送助手（走 REST API，不依赖浏览器）。

用法：
    python scripts/gh_setup.py <邮箱> <密码>

密码通过环境变量 GITHUB_PASSWORD 传入，避免出现在命令行历史里：
    set GITHUB_PASSWORD=xxx   (Windows CMD)
    export GITHUB_PASSWORD=xxx (Bash)
"""
import base64
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

API = "https://api.github.com"


def _auth_header() -> dict:
    user = os.environ.get("GITHUB_USER", "")
    pwd = os.environ.get("GITHUB_PASSWORD", "")
    if not user or not pwd:
        raise SystemExit("缺少 GITHUB_USER / GITHUB_PASSWORD 环境变量")
    raw = f"{user}:{pwd}".encode("utf-8")
    return {
        "Authorization": "Basic " + base64.b64encode(raw).decode("ascii"),
        "Accept": "application/vnd.github+json",
        "User-Agent": "bydcar-ci-setup",
    }


def api(method: str, path: str, body=None, headers_extra=None):
    url = API + path
    data = json.dumps(body).encode("utf-8") if body is not None else None
    hdr = _auth_header()
    hdr["Content-Type"] = "application/json"
    if headers_extra:
        hdr.update(headers_extra)
    req = urllib.request.Request(url, data=data, headers=hdr, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read().decode("utf-8", "replace")
            return r.status, (json.loads(raw) if raw.strip() else {})
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8", "replace")
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"raw": raw[:400]}
    except urllib.error.URLError as e:
        raise SystemExit(f"网络不可达: {e}")


def whoami():
    st, d = api("GET", "/user")
    if st != 200:
        raise SystemExit(f"认证失败 ({st}): {d}")
    return d


def create_repo(login: str, name: str, private: bool = False, description: str = ""):
    st, d = api("POST", "/user/repos", {
        "name": name,
        "private": private,
        "description": description or "比亚迪风格车控 App · 蓝牙无感解锁",
        "auto_init": False,
        "has_issues": True,
        "has_wiki": False,
    })
    if st == 201:
        return d
    if st == 422 and "already exists" in json.dumps(d):
        st2, d2 = api("GET", f"/repos/{login}/{name}")
        if st2 == 200:
            print(f"仓库已存在: {d2['html_url']}")
            return d2
    raise SystemExit(f"建仓失败 ({st}): {json.dumps(d, ensure_ascii=False)[:400]}")


def push(local: str, remote: str, login: str):
    """用 git push 推送，凭据从环境变量取，不落到命令行。"""
    pwd = os.environ.get("GITHUB_PASSWORD", "")
    env = dict(os.environ)
    # 让 git 使用 askpass 读取凭据，避免密码出现在进程命令行
    env["GIT_ASKPASS"] = os.path.abspath(__file__).replace("gh_setup.py", "askpass.py")
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_ASKPASS_REQUIRE"] = "force"
    env["GITHUB_USER"] = login
    r = subprocess.run(
        ["git", "-C", local, "push", "-u", remote, "HEAD:main"],
        env=env, capture_output=True, text=True, encoding="utf-8", errors="replace"
    )
    out = (r.stdout or "") + (r.stderr or "")
    print(out.strip()[:800])
    return r.returncode == 0


if __name__ == "__main__":
    local = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    name = os.environ.get("REPO_NAME", "BYDCar")
    private = os.environ.get("REPO_PRIVATE", "0") == "1"

    me = whoami()
    login = me["login"]
    print(f"✓ 认证成功，登录名: {login}  (id={me['id']})")
    print(f"  邮箱: {me.get('email')}")

    repo = create_repo(login, name, private=private)
    print(f"✓ 仓库就绪: {repo['html_url']}  可见性={'私有' if repo['private'] else '公开'}")

    remote = f"https://github.com/{login}/{name}.git"
    ok = push(local, remote, login)
    print("✓ 推送成功" if ok else "✗ 推送失败")
    sys.exit(0 if ok else 1)

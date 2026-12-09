"""git askpass 助手：从环境变量读取 GitHub 凭据，避免密码出现在命令行/日志中。

由 git 通过 GIT_ASKPASS 调用，分别询问 Username / Password。
"""
import os
import sys

prompt = sys.argv[1] if len(sys.argv) > 1 else ""

if "username" in prompt.lower():
    print(os.environ.get("GITHUB_USER", ""))
else:
    print(os.environ.get("GITHUB_PASSWORD", ""))

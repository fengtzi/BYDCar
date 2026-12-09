"""Swift 源码静态检查（无需 Swift 编译器）。

检查项：
1. 语法解析（tree-sitter）——括号/结构完整性
2. 花括号平衡
3. 括号内字符串未闭合的常见错误
4. 重复的 typealias/enum/struct 名
"""
import pathlib
import sys

from tree_sitter import Language, Parser
import tree_sitter_swift

LANG = Language(tree_sitter_swift.language())
parser = Parser(LANG)

root = pathlib.Path(__file__).resolve().parent.parent
files = sorted(root.glob("**/*.swift"))

ERRORS = []
declared = {}

def node_text(src, node):
    return src[node.start_byte:node.end_byte].decode("utf-8", errors="replace")

for f in files:
    src = f.read_bytes()
    tree = parser.parse(src)

    # 1) 语法错误节点
    stack = [tree.root_node]
    while stack:
        n = stack.pop()
        if n.type == "ERROR" or n.is_missing:
            line = n.start_point[0] + 1
            snippet = node_text(src, n)[:120].replace("\n", "\\n")
            ERRORS.append(f"{f.relative_to(root)}:{line} 语法错误: {snippet!r}")
        stack.extend(n.children)

    # 2) 花括号平衡（忽略字符串与注释）
    text = src.decode("utf-8", errors="replace")
    depth = 0
    i = 0
    in_line_comment = False
    in_block_comment = False
    in_string = False
    while i < len(text):
        ch = text[i]
        nxt = text[i+1] if i + 1 < len(text) else ""
        if in_line_comment:
            if ch == "\n":
                in_line_comment = False
        elif in_block_comment:
            if ch == "*" and nxt == "/":
                in_block_comment = False
                i += 1
        elif in_string:
            if ch == "\\":
                i += 1
            elif ch == '"':
                in_string = False
        else:
            if ch == "/" and nxt == "/":
                in_line_comment = True
                i += 1
            elif ch == "/" and nxt == "*":
                in_block_comment = True
                i += 1
            elif ch == '"':
                in_string = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth < 0:
                    ERRORS.append(f"{f.relative_to(root)}: 花括号提前闭合")
                    depth = 0
        i += 1
    if depth != 0:
        ERRORS.append(f"{f.relative_to(root)}: 花括号不平衡，剩余 {depth}")
    if in_string:
        ERRORS.append(f"{f.relative_to(root)}: 存在未闭合的字符串字面量")

    # 3) 重复的顶层类型名（extension 不算重定义）
    for child in tree.root_node.children:
        if child.type in ("class_declaration", "struct_declaration", "enum_declaration",
                          "extension_declaration", "protocol_declaration"):
            name_node = child.child_by_field_name("name")
            if name_node is None:
                continue
            name = node_text(src, name_node)
            # tree-sitter-swift 把 extension 也归为 class_declaration，
            # 通过声明首关键字区分。
            head = node_text(src, child).lstrip()[:20]
            if head.startswith("extension"):
                continue
            key = name
            if key in declared:
                ERRORS.append(
                    f"{f.relative_to(root)}: 类型 {name} 与 {declared[key]} 重复"
                )
            declared[key] = str(f.relative_to(root))

print(f"扫描 {len(files)} 个 Swift 文件")
if ERRORS:
    print("\n发现问题：")
    for e in ERRORS:
        print("  ✗", e)
    sys.exit(1)
print("✓ 语法结构检查通过")

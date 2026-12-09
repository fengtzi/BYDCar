"""跨文件符号一致性检查（基于 tree-sitter 语法树，精确作用域）。

检查项：
1. `Type.member` —— member 是否在 Type 中真实定义（含嵌套类型、静态成员、enum case）
2. `app.member`  —— 仅在含 @EnvironmentObject 的视图文件中检查 AppState 成员
3. 自定义类型引用 —— 引用了但项目内未定义的类型（排除成员访问与字符串）
"""
import pathlib
import re
import sys

from tree_sitter import Language, Parser
import tree_sitter_swift

LANG = Language(tree_sitter_swift.language())
parser = Parser(LANG)

root = pathlib.Path(__file__).resolve().parent.parent
files = sorted(root.glob("**/*.swift"))

sources = {f: f.read_bytes() for f in files}
texts = {f: t.decode("utf-8", errors="replace") for f, t in sources.items()}

# ——————————————————————— 作用域表 ———————————————————————

scopes = {}          # qual -> {"members": set(), "is_type": bool}
simple_map = {}      # 简单类型名 -> qual


def text_of(src, node):
    return src[node.start_byte:node.end_byte].decode("utf-8", "replace")


def scope(qual):
    return scopes.setdefault(qual, {"members": set(), "is_type": False})


def collect_members(body, src, qual):
    """收集类型体内的成员名。"""
    stack = [body]
    while stack:
        node = stack.pop()
        for child in node.children:
            ct = child.type
            if ct == "property_declaration":
                nm = child.child_by_field_name("name")
                if nm is not None:
                    scope(qual)["members"].add(text_of(src, nm))
            elif ct == "function_declaration":
                nm = child.child_by_field_name("name")
                if nm is not None:
                    scope(qual)["members"].add(text_of(src, nm))
            elif ct == "enum_case_declaration":
                for c in child.children:
                    if c.type in ("simple_identifier", "type_identifier"):
                        scope(qual)["members"].add(text_of(src, c))
            elif ct == "typealias_declaration":
                nm = child.child_by_field_name("name")
                if nm is not None:
                    scope(qual)["members"].add(text_of(src, nm))
            if ct not in ("function_body",):
                stack.append(child)


def walk(node, src, ctx=None):
    for child in node.children:
        ct = child.type
        if ct in ("class_declaration", "struct_declaration", "enum_declaration",
                  "protocol_declaration", "extension_declaration"):
            nm = child.child_by_field_name("name")
            if nm is None:
                continue
            name = text_of(src, nm)
            head = src[child.start_byte:child.start_byte + 40].decode("utf-8", "replace").lstrip()
            is_ext = head.startswith("extension")

            if is_ext:
                qual = name if ctx is None else f"{ctx}.{name}"
            elif ctx:
                qual = f"{ctx}.{name}"
            else:
                qual = name

            if not is_ext:
                scope(qual)["is_type"] = True
                simple_map.setdefault(name, qual)
                if ctx:
                    scope(ctx)["members"].add(name)   # 嵌套类型对父类型可见

            body = child.child_by_field_name("body")
            if body is not None:
                collect_members(body, src, qual)
                walk(body, src, qual)
            continue

        if ct in ("import_declaration", "comment", "multiline_comment"):
            continue
        walk(child, src, ctx)


for f, src in sources.items():
    walk(parser.parse(src).root_node, src)

# 协议自动合成成员
for qual, info in scopes.items():
    if info["is_type"]:
        info["members"].add("init")
    if "allCases" in info["members"]:
        info["members"].add("allCases")

# ——————————————————————— 检查 ———————————————————————

PROBLEMS = []

FRAMEWORK = {
    "Foundation", "SwiftUI", "Combine", "CoreBluetooth", "Security", "XCTest",
    "DispatchQueue", "URLSession", "URLSessionConfiguration", "URLRequest",
    "HTTPURLResponse", "JSONSerialization", "ISO8601DateFormatter", "DateFormatter",
    "UserDefaults", "JSONDecoder", "JSONEncoder", "Timer", "UUID", "URL", "Data",
    "Date", "String", "Int", "Double", "Bool", "Set", "Array", "Dictionary",
    "Optional", "Result", "Error", "CGFloat", "Color", "Font", "View", "Text",
    "Image", "Button", "VStack", "HStack", "ZStack", "ScrollView", "LazyVStack",
    "ForEach", "Toggle", "Slider", "Stepper", "Picker", "Section", "Divider",
    "Spacer", "GeometryReader", "Canvas", "Path", "Scene", "App", "WindowGroup",
    "NavigationStack", "NavigationLink", "ToolbarItem", "ToolbarItemPlacement",
    "State", "StateObject", "ObservedObject", "EnvironmentObject", "Environment",
    "Binding", "Published", "MainActor", "Cancellable", "AnyCancellable", "Task",
    "Capsule", "RoundedRectangle", "Rectangle", "Circle", "Ellipse", "Edge",
    "ShapeStyle", "GraphicsContext", "Gradient", "AngularGradient",
    "RadialGradient", "LinearGradient", "StrokeStyle", "Identifiable", "Codable",
    "Equatable", "CaseIterable", "Hashable", "Encodable", "Decodable", "Sendable",
    "ObservableObject", "Any", "Void", "Never", "Self", "CBUUID", "CBPeripheral",
    "CBCentralManager", "CBPeripheralManager", "CBService", "CBCharacteristic",
    "CBAdvertisementData", "UIImpactFeedbackGenerator", "UINotificationFeedbackGenerator",
    "XCTestCase", "TextField", "Group", "ViewModifier", "ViewBuilder", "EmptyView",
    "ClosedRange", "TimeInterval", "RSSI", "AnyView", "Menu", "Label", "Link",
    "SecureField", "DatePicker", "Gauge",
}
FRAMEWORK_PREFIX = ("UI", "NS", "CB", "SF", "MK", "AV", "CG", "CF", "CT", "CL", "PH",
                     "kSec", "Sec", "errSec")

IGNORE_MEMBER = {
    "self", "Type", "init", "some", "any", "all", "random", "count", "first", "last",
    "empty", "id", "value", "description", "text", "font", "name", "rawValue",
    "hashValue", "title", "label", "index", "default", "shared", "main", "body",
    "wrappedValue", "projectedValue", "state", "wrapped", "projected", "isEmpty",
    "count", "first", "last", "map", "filter", "append", "removeAll", "insert",
    "remove", "sorted", "contains", "enumerated", "joined", "uppercased", "lowercased",
    "hasPrefix", "hasSuffix", "replacingOccurrences", "trimmingCharacters",
    "addingTimeInterval", "timeIntervalSince", "string", "doubleValue", "intValue",
    "uuidString", "prefix", "suffix", "addingPercentEncoding", "startIndex",
    "endIndex", "index", "distance", "isEmpty", "reduce", "compactMap", "flatMap",
    "forEach", "onAppear", "onDisappear", "onChange", "alert", "sheet", "confirmationDialog",
    # XCTest 断言宏
    "XCTAssertEqual", "XCTAssertNil", "XCTAssertTrue", "XCTAssertFalse",
    "XCTAssertLessThan", "XCTAssertGreaterThan", "XCTAssertNotNil",
    # SwiftUI 泛型占位与容器
    "Trailing", "Content", "TrailingView",
}


# 1) Type.member
for f, text in texts.items():
    for lineno, line in enumerate(text.splitlines(), 1):
        s = line.strip()
        if s.startswith("//") or s.startswith("*"):
            continue
        for m in re.finditer(r"\b([A-Z][A-Za-z0-9_]*)\.([a-zA-Z_][A-Za-z0-9_]*)\b", line):
            tname, member = m.group(1), m.group(2)
            if member in IGNORE_MEMBER or tname in FRAMEWORK:
                continue
            if tname.startswith(FRAMEWORK_PREFIX):
                continue
            if tname not in scopes:
                continue
            if member == "allCases":
                continue
            if member not in scopes[tname]["members"]:
                avail = sorted(scopes[tname]["members"])[:14]
                PROBLEMS.append(
                    f"{f.relative_to(root)}:{lineno}: {tname}.{member} 未定义（{tname} 现有: {avail}）")

# 2) app.member（仅视图文件）
appstate = scopes.get("AppState", {"members": set()})["members"]
for f, text in texts.items():
    if "@EnvironmentObject" not in text:
        continue
    for lineno, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith("//"):
            continue
        for m in re.finditer(r"\bapp\.([a-zA-Z_][A-Za-z0-9_]*)", line):
            name = m.group(1)
            if name in IGNORE_MEMBER:
                continue
            if name not in appstate:
                PROBLEMS.append(f"{f.relative_to(root)}:{lineno}: app.{name} 在 AppState 中未定义")

# 3) 自定义类型引用
known = set()
for qual, info in scopes.items():
    if info["is_type"]:
        known.add(qual)
        known.add(qual.split(".")[-1])

for f, src in sources.items():
    tree = parser.parse(src)
    stack = [tree.root_node]
    while stack:
        node = stack.pop()
        for child in node.children:
            if child.type in ("comment", "multiline_comment", "line_str_text",
                              "string_literal", "raw_string_literal", "import_declaration"):
                continue
            stack.append(child)
        if node.type != "simple_identifier" and node.type != "type_identifier":
            continue
        parent = node.parent
        if parent is not None and parent.type in ("navigation_expression",
                                                  "navigation_suffix", "member_expression"):
            continue
        name = text_of(src, node)
        if not name[0].isupper():
            continue
        if name in known or name in FRAMEWORK or name.startswith(FRAMEWORK_PREFIX):
            continue
        if name in IGNORE_MEMBER:
            continue
        line = texts[f].splitlines()[node.start_point[0] - 1]
        if line.count('"') % 2 == 1:
            continue
        PROBLEMS.append(f"{f.relative_to(root)}:{node.start_point[0]}: 类型 {name} 未定义")

print(f"扫描 {len(files)} 个文件，定义类型 {len(known)} 个")
if PROBLEMS:
    uniq = sorted(set(PROBLEMS))
    print(f"\n发现 {len(uniq)} 个问题：")
    for p in uniq:
        print("  ✗", p)
    sys.exit(1)
print("✓ 符号一致性检查通过")

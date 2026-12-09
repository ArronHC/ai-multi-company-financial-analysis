import ast
import operator
import re
from decimal import Decimal, DecimalException

from app.core.errors import DomainError, require

ARITHMETIC = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv}
COMPARISON = {ast.Gt: operator.gt, ast.GtE: operator.ge, ast.Lt: operator.lt, ast.LtE: operator.le,
              ast.Eq: operator.eq, ast.NotEq: operator.ne}
EXTRA_NAMES = {"EBIT", "PREV_REV"}
RISK_NAMES = {"value", "mom", "yoy", "consecutive", "gap_count", "OCF", "GROSS_MARGIN_MOM"}
RISK_ALIASES = {"对外披露核心指标同业对比缺口": "gap_count", "毛利率环比变动": "GROSS_MARGIN_MOM",
                "经营现金流": "OCF", "连续期数": "consecutive", "指标值": "value", "环比": "mom", "同比": "yoy"}


def parse_formula(expression, names, *, condition=False):
    if condition:
        expression = expression.translate(str.maketrans("＜＞＝％", "<>=%")).replace("≥", ">=").replace("≤", "<=")
        for label, name in RISK_ALIASES.items():
            expression = expression.replace(label, name)
        expression = re.sub(r"\b(?:AND|OR)\b", lambda match: match[0].lower(), expression, flags=re.I)
        expression = re.sub(r"(?<![><!=])=(?!=)", "==", expression)
        expression = re.sub(r"(?<=\d)%", "", expression).strip()
        if expression.startswith(("<", ">", "=", "!=")):
            expression = "value " + expression
    try:
        tree = ast.parse(expression, mode="eval").body
    except (SyntaxError, ValueError, RecursionError):
        raise DomainError(400, "表达式语法不正确") from None
    require(sum(1 for _ in ast.walk(tree)) <= 80, "表达式过于复杂")
    if condition:
        require(isinstance(tree, (ast.Compare, ast.BoolOp)), "预警规则必须包含比较条件")
    refs = set()

    def check(node):
        if isinstance(node, ast.Name):
            require(node.id in names, f"表达式引用未知字段：{node.id}")
            refs.add(node.id)
        elif isinstance(node, ast.Constant) and type(node.value) in (int, float):
            require(abs(node.value) <= 10**16, "表达式数值超出范围")
        elif isinstance(node, ast.BinOp) and type(node.op) in ARITHMETIC:
            check(node.left)
            check(node.right)
        elif isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.UAdd, ast.USub)):
            check(node.operand)
        elif not condition and isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id in ("AVG", "ABS"):
            if node.func.id == "AVG":
                require(len(node.args) == 1 and isinstance(node.args[0], ast.Name) and not node.keywords,
                        "AVG 仅支持一个标准科目参数")
            else:
                require(len(node.args) == 1 and not node.keywords, "ABS 仅支持一个参数")
            check(node.args[0])
        elif condition and isinstance(node, ast.Compare) and all(type(op) in COMPARISON for op in node.ops):
            check(node.left)
            for value in node.comparators:
                check(value)
        elif condition and isinstance(node, ast.BoolOp) and isinstance(node.op, (ast.And, ast.Or)):
            for value in node.values:
                require(isinstance(value, (ast.BoolOp, ast.Compare)), "AND/OR 两侧必须是比较条件")
                check(value)
        else:
            raise DomainError(400, "表达式包含不支持的运算或函数")

    check(tree)
    return tree, sorted(refs)


def calculate(tree, current, previous=None):
    previous = previous or {}

    def visit(node):
        if isinstance(node, ast.Constant):
            return Decimal(str(node.value))
        if isinstance(node, ast.Name):
            return current.get(node.id)
        if isinstance(node, ast.Call):
            if node.func.id == "ABS":
                val = visit(node.args[0])
                return abs(val) if val is not None else None
            name = node.args[0].id
            a, b = current.get(name), previous.get(name)
            return (a + b) / 2 if a is not None and b is not None else None
        if isinstance(node, ast.UnaryOp):
            value = visit(node.operand)
            return -value if value is not None and isinstance(node.op, ast.USub) else value
        if isinstance(node, ast.BinOp):
            a, b = visit(node.left), visit(node.right)
            return ARITHMETIC[type(node.op)](a, b) if a is not None and b is not None else None
        if isinstance(node, ast.BoolOp):
            results = (visit(item) for item in node.values)
            return all(results) if isinstance(node.op, ast.And) else any(results)
        a = visit(node.left)
        for op, comparator in zip(node.ops, node.comparators):
            b = visit(comparator)
            if a is None or b is None or not COMPARISON[type(op)](a, b):
                return False
            a = b
        return True

    try:
        result = visit(tree)
        return result if result is None or isinstance(result, bool) or result.is_finite() else None
    except DecimalException:
        return None


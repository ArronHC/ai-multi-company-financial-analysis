import re
from urllib.parse import urlsplit, urlunsplit


SECRET_KEY = re.compile(r"password|passwd|(?:^|_)salt(?:$|_)|api.?key|secret|credential|token(?:_enc)?$|authorization|^cookie$|private.?key", re.I)
BANK_FIELDS = {"bank_account", "account_number", "account_no", "acct_no", "银行账号", "银行账户"}
SENSITIVE_TEXT = re.compile(
    r'((?:api[_ -]?key|password|passwd|token|secret|authorization|银行账号|bank_account|acct_no)["\x27]?\s*[:=：]\s*["\x27]?)(?:Bearer\s+)?[^\s"\x27,;，}]+',
    re.I,
)
BANK_NUMBER = re.compile(r"(?<![\d.])\d{15,32}(?![\d.])")


def redact_text(value):
    value = SENSITIVE_TEXT.sub(r"\1***", value)
    return BANK_NUMBER.sub(lambda match: "***" + match.group()[-4:], value)


def mask_value(value, rule):
    if value is None:
        return None
    if rule == "keep_last4":
        return "***" + str(value)[-4:] if len(str(value)) > 4 else "***"
    return "***"


def endpoint_display(value):
    try:
        parts = urlsplit(value)
        return urlunsplit((parts.scheme, parts.netloc.rsplit("@", 1)[-1], redact_text(parts.path), "", ""))
    except ValueError:
        return "***"


def sanitize(value, policies=(), company=None, source=None, external=False, scope="read", aliases=None):
    if isinstance(value, list):
        return [sanitize(item, policies, company, source, external, scope, aliases) for item in value]
    if isinstance(value, str):
        return redact_text(value)
    if not isinstance(value, dict):
        return value
    company = value.get("company_id", company)
    source = value.get("source_id", source)
    result = {}
    for name, item in value.items():
        field = name.lower()
        standard_field = aliases.get(field, field) if aliases else field
        bank_field = field in BANK_FIELDS or standard_field in BANK_FIELDS
        if field in {"salt", "password_hash", "password", "jwt_secret", "api_key_enc"}:
            continue
        if field in {"endpoint", "api_endpoint"} and item:
            result[name] = endpoint_display(item)
            continue
        rules = [
            rule for rule in policies if (rule.field_name.lower() in {field, standard_field}
                                          or bank_field and rule.field_name.lower() in BANK_FIELDS)
            and (company is None or rule.company_id == company)
            and (rule.source_id is None or source is None or rule.source_id == source)
            and rule.access_scope in (scope, "all", "*")
        ]
        if any(SECRET_KEY.search(key) for key in (field, standard_field)) and field not in {
            "token_type", "token_version", "cost_tokens", "api_key_masked"
        }:
            result[name] = "***" if item else item
        elif bank_field:
            result[name] = mask_value(item, "full_mask" if external or any(
                rule.mask_rule == "full_mask" for rule in rules
            ) else "keep_last4")
        elif rules or (external and field in {"internal_cost_detail", "account_scope"}):
            result[name] = mask_value(item, "full_mask" if external or any(
                rule.mask_rule == "full_mask" for rule in rules
            ) else "keep_last4")
        else:
            result[name] = sanitize(item, policies, company, source, external, scope, aliases)
    return result


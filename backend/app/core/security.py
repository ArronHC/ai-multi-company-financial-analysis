import base64
import hashlib
import hmac
import json
import time
from datetime import datetime
from uuid import uuid4
from zoneinfo import ZoneInfo

import bcrypt
from cryptography.fernet import Fernet, InvalidToken

from .errors import DomainError, require


def now():
    return datetime.now(ZoneInfo("Asia/Shanghai")).replace(tzinfo=None)


def identifier(prefix):
    return f"{prefix}-{b64(uuid4().bytes).decode()}"


def b64(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=")


def unb64(value):
    return base64.urlsafe_b64decode(value + b"=" * (-len(value) % 4))


def fingerprint(secret, value):
    return hmac.new(secret.encode(), value.encode(), hashlib.sha256).hexdigest()


def issue_token(settings, user):
    sent_at = int(time.time())
    payload = {"sub": str(user.user_id), "user_id": user.user_id, "username": user.username,
               "role_code": user.role_code, "token_version": user.token_version, "iat": sent_at,
               "exp": sent_at + settings.token_seconds, "jti": uuid4().hex}
    raw = b".".join((b64(b'{"alg":"HS256","typ":"JWT"}'), b64(json.dumps(payload).encode())))
    signature = hmac.digest(settings.jwt_secret.encode(), raw, "sha256")
    return (raw + b"." + b64(signature)).decode(), payload


def read_token(settings, token):
    try:
        header, payload, signature = token.encode("ascii").split(b".")
        expected = hmac.digest(settings.jwt_secret.encode(), header + b"." + payload, "sha256")
        if not hmac.compare_digest(b64(expected), signature):
            raise ValueError()
        if json.loads(unb64(header)) != {"alg": "HS256", "typ": "JWT"}:
            raise ValueError()
        claims = json.loads(unb64(payload))
        if not claims["iat"] <= time.time() < claims["exp"]:
            raise ValueError()
        if str(claims["user_id"]) != claims["sub"] or not claims["jti"]:
            raise ValueError()
        return claims
    except (ValueError, KeyError, TypeError):
        raise DomainError(401, "登录已失效，请重新登录") from None


def password_hash(password):
    encoded = password.encode("utf-8")
    require(6 <= len(password) and len(encoded) <= 72, "密码至少6字符且最多72字节")
    return bcrypt.hashpw(encoded, bcrypt.gensalt()).decode()


def password_valid(password, encoded):
    try:
        return bcrypt.checkpw(password.encode(), encoded.encode())
    except (ValueError, TypeError):
        return False


def vault(settings):
    require(settings.credential_secret, "保存接入凭证前请配置 CREDENTIAL_SECRET")
    key = hashlib.sha256(settings.credential_secret.encode()).digest()
    return Fernet(base64.urlsafe_b64encode(key))


def encrypt_credential(settings, value):
    return "fernet:" + vault(settings).encrypt(value.encode()).decode() if value else ""


def decrypt_credential(settings, value):
    if not value or not value.startswith("fernet:"):
        return ""
    try:
        return vault(settings).decrypt(value[7:].encode()).decode()
    except InvalidToken:
        raise DomainError(400, "凭证无法解密，请检查密钥配置") from None


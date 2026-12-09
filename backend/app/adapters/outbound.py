from urllib.parse import urlsplit

import httpx

from app.core.errors import require

MAX_BYTES = 8 * 1024 * 1024


def check_endpoint(settings, endpoint):
    try:
        parts = urlsplit(endpoint)
        require(parts.scheme in {"http", "https", "local"} and parts.hostname and
                not parts.username and not parts.password and not parts.fragment,
                "接入地址无效，认证信息须使用独立凭证字段")
        if parts.scheme != "local":
            require(not parts.query, "接入地址不能包含查询参数，请使用独立凭证字段")
        if parts.scheme == "http":
            require(parts.hostname in settings.allowed_hosts, "HTTP 接入主机未配置")
        return parts
    except ValueError:
        require(False, "接入地址无效")


def request(settings, method, endpoint, *, token="", timeout=8, json=None):
    parts = check_endpoint(settings, endpoint)
    require(parts.scheme in {"http", "https"} and parts.hostname in settings.allowed_hosts,
            "接入主机未加入 OUTBOUND_HOSTS")
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    with httpx.Client(timeout=timeout, follow_redirects=False, trust_env=False) as client:
        with client.stream(method, endpoint, headers=headers, json=json) as response:
            response.raise_for_status()
            content = bytearray()
            for chunk in response.iter_bytes():
                content.extend(chunk)
                require(len(content) <= MAX_BYTES, "外部响应超过 8 MiB")
            return bytes(content)


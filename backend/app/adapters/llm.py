import json
from dataclasses import dataclass, field

import httpx

from app.adapters import outbound
from app.core.errors import DomainError, require
from app.core.security import decrypt_credential


@dataclass
class Execution:
    mode: str
    model: str
    content: str
    steps: list[dict] = field(default_factory=list)
    tokens: int = 0


def complete(ctx, prompt, rule_answer, *, agent=None, simulate_primary_fail=False, simulate_all_fail=False,
             offline=False, routing_test=False):
    original = ctx.get("ai_llm_config", agent.llm_id) if agent and agent.llm_id else None
    model = original or ctx.one("ai_llm_config", is_primary=1, status=1)
    steps = []
    visited = set()
    while model and model.llm_id not in visited:
        visited.add(model.llm_id)
        endpoint = model.api_endpoint or ""
        if endpoint.startswith("local://") or model.provider_code == "rule_engine":
            break
        step = {"model": model.model_name, "mode": "llm" if not steps else "backup"}
        try:
            require(model.status == 1, "模型已停用")
            require(not (offline or simulate_all_fail or (not steps and simulate_primary_fail)), "模拟模型不可达")
            if routing_test and "demo.example/" in endpoint:
                require(model.connectivity_status == 1, "演示模型不可达")
                answer, tokens = "演示连通性检查成功", 0
            else:
                secret = decrypt_credential(ctx.settings, model.api_key_enc)
                system_prompt = agent.prompt_tpl if agent else "依据所给财务证据回答。缺失数据应明确说明。"
                timeout = min(model.timeout_ms, agent.timeout_ms if agent else model.timeout_ms) / 1000
                result = json.loads(outbound.request(ctx.settings, "POST", endpoint, token=secret, timeout=timeout,
                    json={"model": model.model_name, "messages": [{"role": "system", "content": system_prompt},
                        {"role": "user", "content": prompt}], "max_tokens": 1200}))
                answer = result["choices"][0]["message"]["content"]
                require(isinstance(answer, str) and answer.strip(), "模型返回空内容")
                if secret:
                    answer = answer.replace(secret, "***")
                tokens = int((result.get("usage") or {}).get("total_tokens", 0))
            steps.append(step | {"status": "success"})
            return Execution(step["mode"], model.model_name, answer[:10000], steps, max(0, min(tokens, 2**31 - 1)))
        except (DomainError, httpx.HTTPError, ValueError, KeyError, IndexError, TypeError, OverflowError) as error:
            steps.append(step | {"status": "failed", "reason": error.message if isinstance(error, DomainError) else "模型请求或响应失败"})
        model = ctx.get("ai_llm_config", model.fallback_llm_id) if model.fallback_llm_id else None
    local = model.model_name if model and model.status == 1 and model.provider_code == "rule_engine" else "fin-rule-v1"
    steps.append({"model": local, "mode": "rule_engine", "status": "success"})
    return Execution("rule_engine", local, rule_answer, steps)


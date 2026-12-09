import re
import time
from collections import Counter

from sqlalchemy import update

from app.adapters import llm, outbound
from app.core.errors import DomainError, require
from app.core.security import encrypt_credential, identifier, now
from app.models.database import as_dict
from . import finance, statements


TOOLS = {"parse_excel", "parse_pdf", "map_account", "reconcile_check", "calc_indicator", "compare_period",
         "eval_alert_rules", "score_risk", "trace_voucher", "load_template", "render_report", "attach_citations",
         "controlled_query", "rag_search", "cite_trace"}


def active_agent(ctx, kind):
    return min(ctx.all("ai_agent", agent_type=kind, status=1, is_deleted=0),
               key=lambda row: row.agent_id, default=None)


def safe_to_disable(ctx, row):
    require(any(candidate.agent_id != row.agent_id for candidate in ctx.all(
        "ai_agent", agent_type=row.agent_type, status=1, is_deleted=0)), "同类型至少保留一个启用的智能体")


def agent_input(ctx, body):
    ctx.lock("agent-directory")
    model = ctx.need("ai_llm_config", body.llm_id)
    require(model.status == 1, "模型已停用")
    if body.kb_id:
        ctx.need("ai_knowledge_base", body.kb_id)
    require(len(body.tools) == len(set(body.tools)) and set(body.tools) <= TOOLS, "工具重复或尚未登记")
    row = ctx.one("ai_agent", agent_code=body.agent_code)
    props = body.model_dump(exclude={"prompt_tpl"}) | {
        "model_provider": model.provider_code, "model_name": model.model_name, "operator_id": ctx.uid,
        "updated_at": now(),
    }
    if not row:
        row = ctx.add("ai_agent", **props, prompt_tpl=body.prompt_tpl, created_at=now())
        ctx.save_state("agent_prompt", f"{row.agent_id}:{row.prompt_version}",
                       {"prompt": row.prompt_tpl, "operator_id": ctx.uid, "changed_at": now().isoformat()})
        return as_dict(row)
    if row.status and row.agent_type != body.agent_type:
        safe_to_disable(ctx, row)
    if row.prompt_tpl != body.prompt_tpl:
        number = 1
        while ctx.state("agent_prompt", f"{row.agent_id}:V1.{number}") or row.prompt_version == f"V1.{number}":
            number += 1
        change_prompt(ctx, row, body.prompt_tpl, f"V1.{number}")
    return as_dict(ctx.change(row, **props))


def agent_status(ctx, identity, status):
    ctx.lock("agent-directory")
    row = ctx.need("ai_agent", identity)
    if row.status and not status:
        safe_to_disable(ctx, row)
    return as_dict(ctx.change(row, status=status, operator_id=ctx.uid, updated_at=now()))


def change_prompt(ctx, row, prompt, version):
    old_key = f"{row.agent_id}:{row.prompt_version}"
    new_key = f"{row.agent_id}:{version}"
    require(old_key != new_key and ctx.state("agent_prompt", new_key) is None, "提示词版本已存在", 409)
    if ctx.state("agent_prompt", old_key) is None:
        ctx.save_state("agent_prompt", old_key, {"prompt": row.prompt_tpl, "operator_id": row.operator_id})
    ctx.save_state("agent_prompt", new_key, {"prompt": prompt, "operator_id": ctx.uid, "changed_at": now().isoformat()})
    ctx.audit(target_id=row.agent_id, before_val={"prompt_version": row.prompt_version},
              after_val={"prompt_version": version})
    return as_dict(ctx.change(row, prompt_tpl=prompt, prompt_version=version, operator_id=ctx.uid, updated_at=now()))


def update_prompt(ctx, identity, body):
    ctx.lock("agent-directory")
    return change_prompt(ctx, ctx.need("ai_agent", identity), body.prompt_tpl, body.prompt_version)


def save_knowledge(ctx, body):
    ctx.lock("knowledge-directory")
    old = ctx.one("ai_knowledge_base", kb_code=body.kb_code, is_deleted=0)
    values = body.model_dump() | {"operator_id": ctx.uid, "updated_at": now()}
    if old:
        changed = (old.doc_content, old.doc_title) != (body.doc_content, body.doc_title)
        if changed:
            values.update(index_status=0, indexed_at=None)
            ctx.delete_state("knowledge_index", old.kb_id)
        return as_dict(ctx.change(old, **values))
    return as_dict(ctx.add("ai_knowledge_base", **values, created_at=now()))


def terms(text):
    result = re.findall(r"[A-Za-z0-9_]+", text.lower())
    for segment in re.findall(r"[\u3400-\u9fff]+", text):
        result.extend(segment)
        result.extend(segment[i:i + 2] for i in range(len(segment) - 1))
    return Counter(result)


def knowledge_index(content):
    chunks = []
    for segment in re.split(r"(?<=[。！？；])|\n+", content):
        segment = segment.strip()
        for i in range(0, len(segment), 400):
            text = segment[i:i + 400]
            chunks.append({"text": text, "terms": dict(terms(text))})
    return chunks


def reindex(ctx, identity):
    ctx.lock("knowledge-directory")
    row = ctx.need("ai_knowledge_base", identity)
    chunks = knowledge_index(row.doc_content or "")
    require(chunks, "知识库文档为空")
    match = re.fullmatch(r"V(\d+)\.(\d+)", row.version or "")
    version = f"V{match[1]}.{int(match[2]) + 1}" if match else "V1.1"
    moment = now()
    ctx.save_state("knowledge_index", identity, chunks)
    ctx.change(row, index_status=1, version=version, indexed_at=moment, updated_at=moment)
    return {"kb_id": row.kb_id, "index_status": 1, "indexed_at": moment}


def retrieve(ctx, query, kb_id=None, *, external=False):
    words = terms(query)
    hits = []
    for row in ctx.all("ai_knowledge_base", index_status=1, is_deleted=0):
        if external and row.kb_code != "KB-IR-01":
            continue
        if kb_id and row.kb_id != kb_id:
            continue
        index = ctx.state("knowledge_index", row.kb_id) or knowledge_index(row.doc_content or "")
        scored = []
        for index_no, chunk in enumerate(index):
            tokens = chunk["terms"]
            score = sum((3 if len(token) > 1 else 1) * min(tokens.get(token, 0), count)
                        for token, count in words.items())
            if score >= 3:
                scored.append((score, index_no, chunk["text"]))
        for score, offset, text in sorted(scored, key=lambda item: (-item[0], item[1]))[:row.top_k]:
            hits.append((score, {"kb_id": row.kb_id, "doc_title": row.doc_title, "version": row.version,
                                 "chunk": offset, "excerpt": text}))
    return [hit for _, hit in sorted(hits, key=lambda item: -item[0])[:8]]


def model_view(row):
    return as_dict(row) | {"api_key_masked": "***" if row.api_key_enc else ""}


def save_model(ctx, body):
    ctx.lock("model-directory")
    row = ctx.one("ai_llm_config", provider_code=body.provider_code)
    if body.api_endpoint:
        parts = outbound.check_endpoint(ctx.settings, body.api_endpoint)
        require(parts.scheme != "local" or body.provider_code == "rule_engine", "仅离线规则引擎允许本地模型地址")
    ref = body.fallback_llm_id
    visited = {row.llm_id} if row else set()
    while ref is not None:
        require(ref not in visited, "模型备援链不能自引用或形成环路")
        visited.add(ref)
        fallback = ctx.get("ai_llm_config", ref)
        require(fallback and fallback.status == 1, "备用模型不存在或已停用")
        ref = fallback.fallback_llm_id
    require(not body.is_primary or body.provider_code != "rule_engine", "离线规则引擎不能设为主模型")
    values = body.model_dump(exclude={"api_key"}) | {"operator_id": ctx.uid, "updated_at": now()}
    if row and body.api_endpoint != row.api_endpoint and row.api_key_enc:
        require(body.api_key not in (None, "***"), "更改地址时请重新提供或清空密钥")
    if body.api_key is not None and body.api_key != "***":
        values["api_key_enc"] = encrypt_credential(ctx.settings, body.api_key)
    if body.is_primary:
        model = ctx.table("ai_llm_config")
        ctx.session.execute(update(model).where(model.is_primary == 1).values(is_primary=0))
    if row:
        ctx.change(row, **values)
    else:
        row = ctx.add("ai_llm_config", **values, created_at=now())
    return model_view(row)


def fallback_test(ctx, body):
    exec_result = llm.complete(ctx, "返回一句连通性确认。", "本地财务规则已就绪", routing_test=True,
                               simulate_primary_fail=body.simulate_primary_fail,
                               simulate_all_fail=body.simulate_all_fail)
    mode = exec_result.mode
    return {"steps": exec_result.steps, "final_mode": mode,
            "alert_text": {"llm": "主模型可用", "backup": "主模型不可用，已切换备用模型",
                           "rule_engine": "在线模型不可用，已切换本地规则引擎"}[mode]}


def dag_order(nodes, edges):
    ids = {}
    for node in nodes:
        identity = node.get("id")
        agent_id = node.get("agent_id", node.get("data", {}).get("agent_id") if isinstance(node.get("data"), dict) else None)
        require(isinstance(identity, (str, int)) and str(identity).strip() and len(str(identity)) <= 80
                and str(identity) not in ids, "工作流节点缺少唯一标识")
        require(type(agent_id) is int and agent_id > 0, f"节点 {identity} 未指定智能体")
        ids[str(identity)] = agent_id
    graph = {key: [] for key in ids}
    parents = {key: [] for key in ids}
    for edge in edges:
        if isinstance(edge, dict):
            start, end = edge.get("source", edge.get("from")), edge.get("target", edge.get("to"))
        else:
            require(isinstance(edge, list) and len(edge) == 2, "工作流连线格式无效")
            start, end = edge
        start, end = str(start), str(end)
        require(start in ids and end in ids, "工作流连线引用缺失节点")
        require(end not in graph[start], "工作流连线重复")
        graph[start].append(end)
        parents[end].append(start)
    state = {}
    order = []

    def visit(key):
        require(state.get(key) != 1, "工作流存在环路")
        if state.get(key) == 2:
            return
        state[key] = 1
        for parent in parents[key]:
            visit(parent)
        state[key] = 2
        order.append(key)

    for node in ids:
        visit(node)
    return [(key, ids[key], parents[key]) for key in order]


def save_workflow(ctx, body):
    ordered = dag_order(body.dag_nodes, body.dag_edges)
    for _, identity, _ in ordered:
        agent = ctx.need("ai_agent", identity)
        require(agent.status == 1, "工作流引用已停用智能体")
    ctx.lock(f"workflow:{body.workflow_code}")
    row = ctx.one("agent_workflow", workflow_code=body.workflow_code)
    values = body.model_dump(exclude={"revision"}) | {"operator_id": ctx.uid, "is_acyclic_verified": 1, "updated_at": now()}
    if row:
        require(body.revision == row.revision, "工作流已变更或缺少 revision", 409)
        return as_dict(ctx.change(row, **values, revision=row.revision + 1))
    require(body.revision in (None, 1), "新工作流 revision 应为1", 409)
    return as_dict(ctx.add("agent_workflow", **values, created_at=now()))


def record_task(ctx, agent, started, execution, *, summary, trace, workflow_id=None, run_id=None,
                node_id=None, parent=None, error=None):
    result = ctx.add("agent_task", task_no=identifier("TASK"), agent_id=agent.agent_id,
        workflow_id=workflow_id, run_id=run_id, node_id=node_id, parent_task_id=parent,
        agent_version=agent.prompt_version, operator_id=ctx.uid,
        status=3 if error else 2, elapsed_ms=round((time.perf_counter() - started) * 1000),
        input_summary=summary[:500], output_summary=execution.content[:500] if execution else "",
        actual_model=execution.model if execution else None,
        exec_mode=execution.mode if execution else "rule_engine",
        cost_tokens=execution.tokens if execution else 0,
        fallback_reason=";".join(item["reason"] for item in execution.steps if item.get("reason"))[:400] if execution else None,
        error_msg=error, trace_log=trace | {"steps": execution.steps if execution else []}, created_at=now(), finished_at=now())
    return result


def node_result(ctx, kind, company_id, period):
    headers = statements.active_headers(ctx, company_id, period)
    if kind == "parse":
        return {"report_count": len(headers), "reconciled_count": sum(row.is_reconciled for row in headers),
                "citations": finance.citations(headers), "blocked_reason": finance.blocked_reason(
                    ctx, company_id, period, headers
                )}
    computed = finance.indicators(ctx, company_id, period)
    if kind in {"risk", "alert"}:
        return finance.risk_scores(ctx, company_id, period)
    metrics = [{'name': item["ind_name"], 'value': item["value"], 'unit': item["unit"]} for item in computed["items"]]
    if kind == "report":
        return {"period": period, "summary": metrics, "citations": finance.citations(headers),
                "blocked_reason": computed.get("blocked_reason")}
    return {"metrics": metrics, "blocked_reason": computed.get("blocked_reason")}


def run_workflow(ctx, identity, body):
    workflow = ctx.need("agent_workflow", identity)
    require(workflow.status == 1 and workflow.is_acyclic_verified, "工作流未启用或未通过校验")
    company = ctx.company(body.company_id)
    company_id = company.company_id
    period = body.period or max((row.period for row in ctx.all("fin_statement_header",
                                                               company_id=company_id, is_active=1)),
                                default=now().strftime("%Y-%m"))
    snapshot = as_dict(workflow)
    order = dag_order(snapshot["dag_nodes"], snapshot["dag_edges"])
    run = ctx.add("agent_workflow_run", run_no=identifier("WFRUN"), workflow_id=identity,
        is_dry_run=int(body.is_dry_run), operator_id=ctx.uid, started_at=now(), status=1,
        dag_snapshot={"nodes": snapshot["dag_nodes"], "edges": snapshot["dag_edges"], "revision": workflow.revision,
                      "company_id": company_id, "period": period})
    tasks = {}
    modes = set()
    for key, agent_id, parents in order:
        started = time.perf_counter()
        agent = ctx.need("ai_agent", agent_id)
        error = None
        execution = None
        trace = {"company_id": company_id, "period": period, "is_dry_run": body.is_dry_run, "depends_on": parents}
        try:
            require(agent.status == 1, "智能体已停用")
            require(all(tasks[parent].status == 2 for parent in parents), "前置任务失败")
            result = node_result(ctx, agent.agent_type, company_id, period)
            trace["result"] = result
            if not body.is_dry_run:
                require(not result.get("blocked_reason"), result.get("blocked_reason"))
            evidence = str(ctx.output(result, company=company_id))
            parent_output = [tasks[parent].output_summary for parent in parents]
            prompt = f"期间 {period} 的财务证据：{evidence}。前置任务输出：{parent_output}。请概述观察和数据缺口。"
            execution = llm.complete(ctx, prompt, evidence, agent=agent, offline=body.is_dry_run)
            modes.add(execution.mode)
        except DomainError as failure:
            error = failure.message
        tasks[key] = record_task(ctx, agent, started, execution, summary=f"{period} {agent.agent_name}",
            trace=trace, workflow_id=identity, run_id=run.run_id, node_id=key,
            parent=tasks[parents[0]].task_id if parents else None, error=error)
    mode = "rule_engine" if "rule_engine" in modes or not modes else "backup" if "backup" in modes else "llm"
    ctx.change(run, status=3 if any(row.status == 3 for row in tasks.values()) else 2,
               exec_mode=mode, finished_at=now())
    ctx.audit(action_type="workflow_run", target_id=run.run_id, after_val={"run_no": run.run_no})
    return as_dict(run) | {"tasks": [as_dict(task) for task in tasks.values()]}


def task_list(ctx, status, workflow_id):
    model = ctx.table("agent_task")
    filters = {key: value for key, value in {"status": status, "workflow_id": workflow_id}.items() if value is not None}
    rows = ctx.session.scalars(ctx.query("agent_task", **filters).order_by(model.task_id.desc())).all()
    items = []
    for row in rows:
        task = as_dict(row)
        trace = task["trace_log"]
        company_id = trace.get("company_id") if isinstance(trace, dict) else None
        message = ctx.one("qa_message", task_id=row.task_id)
        if message:
            qa = ctx.get("qa_session", message.session_id)
            company_id = qa.company_id
        if company_id is None:
            legacy = ctx.all("sys_user_scope", user_id=row.operator_id, status=1) if row.operator_id else []
            company_id = legacy[0].company_id if len(legacy) == 1 else None
        if company_id in ctx.scopes and (ctx.role in ("admin", "auditor") or row.operator_id == ctx.uid):
            items.append(task)
    return items


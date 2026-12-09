from app.api.base import data, router
from app.core.access import access
from app.models.database import as_dict
from app.schemas.agents import AgentInput, FallbackInput, KnowledgeInput, ModelInput, PromptInput, WorkflowInput, WorkflowRun
from app.schemas.common import Envelope, Id, Paging, StatusInput
from app.services import agents as service

routes = router(tags=["M3 智能体和工作流"])
Admin = access("admin")
Operator = access("admin", "analyst")


@routes.get("/agents", response_model=Envelope)
def agents(ctx: access("admin", "analyst", "cfo", "auditor"), agent_type: str | None = None):
    return data(ctx, [as_dict(row) for row in ctx.all("ai_agent", is_deleted=0)
                      if agent_type is None or row.agent_type == agent_type])


@routes.post("/agents", response_model=Envelope)
def save_agent(ctx: Admin, body: AgentInput):
    return data(ctx, service.agent_input(ctx, body))


@routes.put("/agents/{id}/status", response_model=Envelope)
def status(ctx: Admin, id: Id, body: StatusInput):
    return data(ctx, service.agent_status(ctx, id, body.status))


@routes.put("/agents/{id}/prompt", response_model=Envelope)
def prompt(ctx: Admin, id: Id, body: PromptInput):
    return data(ctx, service.update_prompt(ctx, id, body))


@routes.get("/knowledge-bases", response_model=Envelope)
def knowledge(ctx: Operator):
    return data(ctx, [as_dict(row) for row in ctx.all("ai_knowledge_base", is_deleted=0)])


@routes.post("/knowledge-bases", response_model=Envelope)
def save_knowledge(ctx: Admin, body: KnowledgeInput):
    return data(ctx, service.save_knowledge(ctx, body))


@routes.post("/knowledge-bases/{id}/reindex", response_model=Envelope)
def reindex(ctx: Admin, id: Id):
    return data(ctx, service.reindex(ctx, id))


@routes.get("/llm-configs", response_model=Envelope)
def models(ctx: Operator):
    return data(ctx, [service.model_view(row) for row in ctx.all("ai_llm_config")])


@routes.post("/llm-configs", response_model=Envelope)
def save_model(ctx: Admin, body: ModelInput):
    return data(ctx, service.save_model(ctx, body))


@routes.post("/llm-configs/test-fallback", response_model=Envelope)
def test_fallback(ctx: Operator, body: FallbackInput | None = None):
    return data(ctx, service.fallback_test(ctx, body or FallbackInput()))


@routes.get("/workflows", response_model=Envelope)
def workflows(ctx: access("analyst", "admin", "cfo")):
    return data(ctx, [as_dict(row) for row in ctx.all("agent_workflow")])


@routes.post("/workflows", response_model=Envelope)
def save_workflow(ctx: Operator, body: WorkflowInput):
    return data(ctx, service.save_workflow(ctx, body))


@routes.post("/workflows/{id}/runs", response_model=Envelope)
def run_workflow(ctx: Operator, id: Id, body: WorkflowRun):
    return data(ctx, service.run_workflow(ctx, id, body))


@routes.get("/agent-tasks", response_model=Envelope)
def tasks(ctx: access("analyst", "admin", "auditor"), paging: Paging, status: int | None = None,
          workflow_id: int | None = None):
    return data(ctx, paging.result(service.task_list(ctx, status, workflow_id)))



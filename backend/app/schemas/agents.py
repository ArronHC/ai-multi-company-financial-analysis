from typing import Any

from pydantic import BaseModel, Field

from .common import Code, Id, Name, Period, Status


class AgentInput(BaseModel):
    agent_code: Code
    agent_name: Name
    agent_type: Code
    llm_id: Id
    tools: list[Code] = Field(max_length=30)
    prompt_tpl: str = Field(min_length=1, max_length=16000)
    kb_id: Id | None = None
    timeout_ms: int = Field(5000, ge=100, le=60000)


class PromptInput(BaseModel):
    prompt_tpl: str = Field(min_length=1, max_length=16000)
    prompt_version: Code


class KnowledgeInput(BaseModel):
    kb_code: Code
    kb_name: Name
    doc_title: Name
    doc_file_name: str | None = Field(None, max_length=200)
    doc_content: str = Field(min_length=1, max_length=80000)
    top_k: int = Field(5, ge=1, le=20)


class ModelInput(BaseModel):
    provider_code: Code
    provider_name: Name
    model_name: Name
    api_endpoint: str | None = Field(None, max_length=2000)
    api_key: str | None = Field(None, max_length=4096)
    is_primary: Status = 0
    fallback_llm_id: Id | None = None
    timeout_ms: int = Field(5000, ge=100, le=60000)


class FallbackInput(BaseModel):
    simulate_primary_fail: bool = False
    simulate_all_fail: bool = False


class WorkflowInput(BaseModel):
    workflow_code: Code
    workflow_name: Name
    trigger_mode: Code
    dag_nodes: list[dict[str, Any]] = Field(min_length=1, max_length=100)
    dag_edges: list = Field(max_length=500)
    revision: int | None = Field(None, ge=1)


class WorkflowRun(BaseModel):
    is_dry_run: bool
    company_id: Id | None = None
    period: Period | None = None


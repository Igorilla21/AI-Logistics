"""Read-only explanations: deliberately no replacement values or executable actions."""
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


class ExplanationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    report_id: UUID


class ExplanationSource(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)
    evidence_id: str
    document_type: str
    page_no: int
    field_name: str | None
    text_snippet: str


class ExplanationHypothesis(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)
    possible_cause: str = Field(min_length=1, max_length=1000)
    evidence_ids: list[str] = Field(min_length=1, max_length=12)
    what_to_check: str = Field(min_length=1, max_length=1000)


class ModelExplanation(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)
    interpretation: str = Field(min_length=1, max_length=1500)
    hypotheses: list[ExplanationHypothesis] = Field(max_length=4)
    limitations: str = Field(min_length=1, max_length=1000)


class ExplanationResponse(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)
    report_id: UUID
    rule_code: str
    status: Literal["disabled", "unavailable", "insufficient_evidence", "busy", "invalid_response", "completed"]
    message: str
    advisory_only: Literal[True] = True
    sources: list[ExplanationSource] = Field(default_factory=list)
    explanation: ModelExplanation | None = None
    input_sha256: str | None = None
    model_id: str | None = None
    prompt_version: str = "discrepancy-explanation-v1"

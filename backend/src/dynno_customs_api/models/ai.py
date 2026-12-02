"""Advisory-only AI contracts. Source observations are never overwritten."""
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator


class AiObservation(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    evidence_id: str = Field(min_length=1)
    document_id: UUID
    page_no: int = Field(ge=1)
    field_name: str = Field(min_length=1)
    role: str = Field(min_length=1)
    raw_value: str = Field(min_length=1, max_length=2000)


class AiAnalysisRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    pack_id: UUID
    observations: tuple[AiObservation, ...] = Field(min_length=1, max_length=40)

    @model_validator(mode="after")
    def unique_evidence(self):
        ids = [item.evidence_id for item in self.observations]
        if len(ids) != len(set(ids)):
            raise ValueError("Evidence IDs must be unique")
        return self


class AiSuggestion(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    action: Literal["flag_discrepancy", "possible_ocr_noise", "abstain"]
    evidence_ids: tuple[str, ...] = Field(min_length=1, max_length=40)
    explanation: str = Field(min_length=1, max_length=2000)
    requires_human_confirmation: Literal[True] = True


class AiAnalysisResult(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    status: Literal["disabled", "unavailable", "completed"]
    suggestions: tuple[AiSuggestion, ...] = ()
    message: str


def validate_suggestion_sources(request: AiAnalysisRequest, suggestion: AiSuggestion) -> None:
    """Reference integrity only; this cannot establish semantic correctness."""
    known_ids = {item.evidence_id for item in request.observations}
    if not set(suggestion.evidence_ids).issubset(known_ids):
        raise ValueError("AI suggestion references unknown evidence")

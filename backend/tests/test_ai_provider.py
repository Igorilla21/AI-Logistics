from uuid import uuid4

import pytest
from pydantic import ValidationError

from dynno_customs_api.config import Settings
from dynno_customs_api.models.ai import (
    AiAnalysisRequest, AiObservation, AiSuggestion, validate_suggestion_sources,
)
from dynno_customs_api.services.ai_provider import get_ai_provider


def request():
    return AiAnalysisRequest(pack_id=uuid4(), observations=(AiObservation(
        evidence_id="coa:manufacturer:1", document_id=uuid4(), page_no=1,
        field_name="manufacturer_name", role="manufacturer",
        raw_value="HUGESTONE ENTERPRISY/CO., LIMITED",
    ),))


def test_disabled_provider_does_not_modify_observations():
    item = request()
    before = item.model_dump()
    result = get_ai_provider(Settings(_env_file=None, ai_mode="disabled")).analyze(item)
    assert result.status == "disabled"
    assert result.suggestions == ()
    assert item.model_dump() == before


def test_on_demand_is_unavailable_until_runtime_is_implemented(tmp_path):
    result = get_ai_provider(Settings(
        _env_file=None, ai_mode="on_demand", ai_pack_dir=tmp_path,
    )).analyze(request())
    assert result.status == "unavailable"
    assert not list(tmp_path.iterdir())


def test_rejects_fabricated_evidence():
    suggestion = AiSuggestion(action="possible_ocr_noise", evidence_ids=("invented",),
                              explanation="Check the source.")
    with pytest.raises(ValueError, match="unknown evidence"):
        validate_suggestion_sources(request(), suggestion)


def test_rejects_automatic_confirmation():
    with pytest.raises(ValidationError):
        AiSuggestion(action="possible_ocr_noise", evidence_ids=("source",),
                     explanation="Check", requires_human_confirmation=False)


def test_rejects_duplicate_evidence_ids():
    item = request()
    with pytest.raises(ValidationError, match="unique"):
        AiAnalysisRequest(pack_id=item.pack_id, observations=item.observations * 2)

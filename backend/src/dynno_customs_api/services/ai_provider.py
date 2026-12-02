"""Optional interpretation boundary; no model import, process start or network IO."""
from typing import Protocol

from dynno_customs_api.config import Settings
from dynno_customs_api.models.ai import AiAnalysisRequest, AiAnalysisResult


class AiInterpretationProvider(Protocol):
    def analyze(self, request: AiAnalysisRequest) -> AiAnalysisResult: ...


class DisabledAiProvider:
    def analyze(self, request: AiAnalysisRequest) -> AiAnalysisResult:
        return AiAnalysisResult(status="disabled", message="AI assistance is disabled.")


class UnavailableAiProvider:
    def analyze(self, request: AiAnalysisRequest) -> AiAnalysisResult:
        return AiAnalysisResult(
            status="unavailable",
            message="Local AI runtime integration has not been installed or verified.",
        )


def get_ai_provider(config: Settings) -> AiInterpretationProvider:
    if config.ai_mode == "disabled":
        return DisabledAiProvider()
    # A configured path alone is not proof of a working model/runtime.
    return UnavailableAiProvider()

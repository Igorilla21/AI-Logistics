import { useEffect, useRef, useState } from "react";
import { AiExplanation, explainRule } from "./lib/api";

export function AiExplanationPanel({ packId, reportId, ruleCode, authToken, pendingChanges }: {
  packId: string; reportId: string; ruleCode: string; authToken: string; pendingChanges: boolean;
}) {
  const [result, setResult] = useState<AiExplanation | null>(null);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  const controller = useRef<AbortController | null>(null);
  useEffect(() => () => controller.current?.abort(), []);

  async function explain() {
    const active = new AbortController();
    controller.current?.abort();
    controller.current = active;
    setLoading(true); setResult(null); setError("");
    try {
      const response = await explainRule(packId, reportId, ruleCode, authToken, active.signal);
      if (!active.signal.aborted && response.report_id === reportId) setResult(response);
    } catch (cause) {
      if (!active.signal.aborted) setError(cause instanceof Error ? cause.message : "Не удалось получить пояснение.");
    } finally {
      if (!active.signal.aborted) setLoading(false);
    }
  }

  return <section aria-label="Пояснение ИИ" className="ai-explanation">
    <button type="button" disabled={loading || pendingChanges} onClick={explain}>
      {loading ? "Подготовка пояснения…" : "Объяснить расхождение · ИИ"}
    </button>
    {loading && <button type="button" onClick={() => {
      controller.current?.abort(); setLoading(false);
    }}>Скрыть ожидание</button>}
    {pendingChanges && <p>Сначала повторите проверку после ручных правок.</p>}
    <small>Только трактовка. ИИ не исправляет поля и не меняет результат проверки.</small>
    <div aria-live="polite">
      {error && <p role="alert">{error}</p>}
      {result && <>
        <p>{result.message}</p>
        {result.explanation && <>
          <p>{result.explanation.interpretation}</p>
          {result.explanation.hypotheses.map((hypothesis, index) => <div key={index}>
            <strong>Возможная причина</strong>
            <p>{hypothesis.possible_cause}</p>
            <p>Что проверить: {hypothesis.what_to_check}</p>
            {hypothesis.evidence_ids.map((id) => {
              const source = result.sources.find((item) => item.evidence_id === id);
              return source ? <blockquote key={id}>
                {source.document_type} · стр. {source.page_no} · {source.field_name ?? "фрагмент"} [{id}]
                <p>{source.text_snippet}</p>
              </blockquote> : null;
            })}
          </div>)}
          <p>Ограничения: {result.explanation.limitations}</p>
          <small>Источники указаны по типу документа и странице. Это не точная ссылка на файл, если документов одного типа несколько.</small>
        </>}
      </>}
    </div>
  </section>;
}

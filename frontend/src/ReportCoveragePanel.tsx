import { ValidationResult, ValidationRunResponse } from "./lib/api";

export function resultCategory(result: ValidationResult): string {
  if (result.status === "passed") return "Пройдено";
  if (result.status === "skipped") return "Не проверено / пропуск";
  if (result.status === "needs_review") return "Требует просмотра / неоднозначное чтение";
  if (result.reason_kind === "missing_data") return "Недостающие данные";
  return "Расхождение / нарушение условия правила";
}

export function ReportCoveragePanel({ run }: { run: ValidationRunResponse }) {
  const c = run.coverage;
  return <section className="detail-card" aria-label="Полнота проверки">
    <h2>{c.fully_checked ? "Все настроенные правила пройдены" : "Проверка с ограничениями"}</h2>
    <p>Пройдено: {c.passed} · Расхождения/условия правил: {c.rule_failures} · Недостающие данные: {c.missing_data} · Требуют просмотра: {c.needs_review} · Пропущено: {c.skipped}</p>
    <p>Пропуск не означает успешную проверку. Информационные пропуски и необязательные документы не становятся ошибками. Отсутствие извлечённого значения не доказывает его отсутствие в исходнике.</p>
    {run.has_pending_changes && <p role="alert">Есть ручные правки: отчёт относится к предыдущим значениям. Повторите проверку.</p>}
    {c.processing_issues.length > 0 && <div role="alert">
      <strong>Обработка документов не завершена полностью</strong>
      <ul>{c.processing_issues.map(item => <li key={item.document_id}>
        {item.kind === "technical_error" ? "Техническая ошибка" : "Требуется просмотр"}: {item.file_name} — {item.message}
      </li>)}</ul>
    </div>}
    <details>
      <summary>Все {run.report.results.length} результатов — что проверено и что не проверено</summary>
      <ul>{run.report.results.map(item => <li key={item.rule_code}>
        <strong>{item.rule_code} · {resultCategory(item)}</strong>
        <p>{item.message}</p>
        <small>{item.documents.join(", ")} · {item.fields.join(", ")}</small>
      </li>)}</ul>
    </details>
    <small>Оценки confidence — внутренние сигналы извлечения, не измеренная вероятность правильности. Подтверждение оператором не увеличивает покрытие проверки.</small>
  </section>;
}

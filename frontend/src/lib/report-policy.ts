import type { ValidationResult } from "./api";

export function optionalPaymentStage(stageId: string, hasDocument: boolean, results: ValidationResult[]): boolean {
  return stageId === "payment-confirmation" && !hasDocument && results.length > 0 && results.every(
    result => result.rule_code === "R018" && (result.status === "passed" || (result.status === "failed" && result.severity === "warning")),
  );
}

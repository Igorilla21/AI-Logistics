const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const ts = require('typescript');
const React = require('react');
const { renderToStaticMarkup } = require('react-dom/server');

const source = fs.readFileSync(path.join(__dirname, 'src/ReportCoveragePanel.tsx'), 'utf8');
const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX } }).outputText;
const componentModule = { exports: {} };
vm.runInNewContext(compiled, { exports: componentModule.exports, require });
const { ReportCoveragePanel, resultCategory } = componentModule.exports;
const categories = [
  [{ status: 'passed' }, 'Пройдено'],
  [{ status: 'skipped' }, 'Не проверено / пропуск'],
  [{ status: 'needs_review' }, 'Требует просмотра / неоднозначное чтение'],
  [{ status: 'failed', reason_kind: 'missing_data' }, 'Недостающие данные'],
  [{ status: 'failed' }, 'Расхождение / нарушение условия правила'],
];
for (const [result, expected] of categories) assert.equal(resultCategory(result), expected);
const run = {
  status: 'validated', review_status: 'confirmed_with_exceptions', has_pending_changes: false,
  coverage: { fully_checked: false, passed: 22, rule_failures: 0, missing_data: 0, needs_review: 0, skipped: 5, processing_issues: [] },
  report: { results: [{ rule_code: 'R002', status: 'skipped', documents: ['contract'], fields: ['seller'], message: 'Optional contract not supplied' }] },
};
let html = renderToStaticMarkup(React.createElement(ReportCoveragePanel, { run }));
assert.ok(html.includes('Проверка с ограничениями'));
assert.ok(html.includes('Optional contract not supplied'));
assert.ok(html.includes('Не проверено / пропуск'));
assert.ok(!html.includes('Все настроенные правила пройдены'));
run.coverage.processing_issues.push({ document_id: 'test', file_name: '<broken>.pdf', kind: 'technical_error', message: 'OCR failed' });
run.has_pending_changes = true;
html = renderToStaticMarkup(React.createElement(ReportCoveragePanel, { run }));
assert.ok(html.includes('Техническая ошибка'));
assert.ok(html.includes('&lt;broken&gt;.pdf'));
assert.ok(html.includes('Есть ручные правки'));
assert.ok(html.includes('не измеренная вероятность'));
console.log('Coverage rendering: 5 categories, skipped/confirmed, technical failure, pending edits, escaping OK');
const policySource = fs.readFileSync(path.join(__dirname, 'src/lib/report-policy.ts'), 'utf8');
const policy = { exports: {} };
vm.runInNewContext(ts.transpileModule(policySource, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText, { exports: policy.exports, require });
const optional = policy.exports.optionalPaymentStage;
assert.equal(optional('payment-confirmation', false, [{rule_code: 'R018', status: 'passed'}]), true);
assert.equal(optional('payment-confirmation', false, [{rule_code: 'R018', status: 'failed', severity: 'warning'}]), true);
assert.equal(optional('payment-confirmation', false, [{rule_code: 'R018', status: 'skipped'}]), false);
assert.equal(optional('payment-confirmation', false, [{rule_code: 'R018', status: 'failed', severity: 'error'}]), false);
assert.equal(optional('payment-confirmation', true, [{rule_code: 'R018', status: 'passed'}]), false);
console.log('Optional payment: passed/warning remain optional; unknown/error are not silently hidden');

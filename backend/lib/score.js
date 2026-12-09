// ML scoring helpers: standardised logistic regression exported from ml/train.py.
const M = require('../model.json');
const NUM = ['Age', 'BMI', 'Age_at_Menarche', 'Cycle_Length_Days', 'Parity', 'Symptom_Duration_Months', 'Dysmenorrhea_Severity', 'Chronic_Pelvic_Pain_Severity'];
const PAIN = { Dysmenorrhea_Severity: 'Period pain', Chronic_Pelvic_Pain_Severity: 'Pelvic pain' };
const sym = a => [...Object.keys(PAIN).filter(k => a[k] != null).map(k => `${PAIN[k]}: ${a[k]}/10`),
  ...Object.keys(a).filter(k => !NUM.includes(k) && a[k] === 1).map(k => M.labels[k]),
  ...(a.Age ? [`Age ${a.Age}`] : []), ...(a.BMI ? [`BMI ${a.BMI}`] : [])];
// ---- ML scoring: standardised logistic regression exported from ml/train.py, with per-feature explanations
function predict(a) {
  let z = M.intercept; const parts = [];
  M.features.forEach((f, i) => {
    let v = Number(a[f]); if (!Number.isFinite(v)) v = M.medians[i];
    const c = M.coef[i] * (v - M.mean[i]) / M.std[i]; z += c; parts.push({ f, c });
  });
  const p = 1 / (1 + Math.exp(-z));
  const band = p >= M.thr_balanced ? 'high' : p >= M.thr_sens90 ? 'moderate' : 'low';
  const drivers = parts.filter(x => x.c > 0.15).sort((x, y) => y.c - x.c).slice(0, 4).map(x => M.labels[x.f]);
  return { probability: +p.toFixed(3), band, drivers };
}
const clean = a => { const o = {}; for (const f of M.features) { const v = Number(a?.[f]); if (Number.isFinite(v) && v >= 0 && v <= 500) o[f] = v; } return o; };
module.exports = { M, NUM, PAIN, sym, predict, clean };

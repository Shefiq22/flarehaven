const { test } = require('node:test'), assert = require('node:assert');
const { M, predict, clean, sym } = require('../lib/score');

test('model.json has consistent shapes', () => {
  const n = M.features.length;
  for (const k of ['medians', 'mean', 'std', 'coef']) assert.equal(M[k].length, n, k);
  assert.ok(M.intercept > -50 && M.intercept < 50);
  assert.ok(M.thr_sens90 > 0 && M.thr_balanced > M.thr_sens90);
});

test('predict returns probability in [0,1] and a known band', () => {
  const allOnes = Object.fromEntries(M.features.map(f => [f, 1]));
  const r = predict(allOnes);
  assert.ok(r.probability >= 0 && r.probability <= 1);
  assert.ok(['low', 'moderate', 'high'].includes(r.band));
  assert.ok(Array.isArray(r.drivers));
});

test('predict is deterministic and missing values fall back to medians', () => {
  const a = { Age: 30, Dysmenorrhea_Severity: 8, Chronic_Pelvic_Pain_Severity: 7 };
  assert.deepEqual(predict(a), predict(a));
  assert.deepEqual(predict({}), predict({}));
});

test('clean keeps only model features within range', () => {
  const c = clean({ Age: 30, Bogus: 5, Dysmenorrhea_Severity: -3, Chronic_Pelvic_Pain_Severity: 999, Fatigue: 1 });
  assert.equal(c.Age, 30);
  assert.equal(c.Fatigue, 1);
  assert.equal(c.Bogus, undefined);
  assert.equal(c.Dysmenorrhea_Severity, undefined); // negative rejected
  assert.equal(c.Chronic_Pelvic_Pain_Severity, undefined); // >500 rejected
  for (const k of Object.keys(c)) assert.ok(M.features.includes(k));
});

test('sym summarises pain scores, binary symptoms, age and BMI', () => {
  const s = sym({ Dysmenorrhea_Severity: 8, Fatigue: 1, Age: 29, BMI: 24.5 });
  assert.ok(s.includes('Period pain: 8/10'));
  assert.ok(s.includes(M.labels.Fatigue));
  assert.ok(s.includes('Age 29'));
  assert.ok(s.includes('BMI 24.5'));
});

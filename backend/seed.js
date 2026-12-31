eve// Demo data: run `node seed.js` while the server is running (Node 18+).
const fs = require('fs'), B = process.env.BASE_URL || 'http://localhost:3000', CL = "Demo Women's Clinic";
const call = (p, b, t) => fetch(B + '/api' + p, { method: b ? 'POST' : 'GET', headers: { 'Content-Type': 'application/json', ...(t && { Authorization: 'Bearer ' + t }) }, body: b && JSON.stringify(b) }).then(r => r.json());
(async () => {
  console.log('clinician', (await call('/auth/register', { role: 'clinician', name: 'Amina Okafor', email: 'clinician@flarehaven.app', password: 'Clinic123!', clinic: CL, license: 'MDC-0001', code: process.env.CLINICIAN_CODE || 'FLARE-CLINIC' })).error || 'ready');
  const [head, ...rows] = fs.readFileSync('../ml/synthetic_endometriosis_dataset.csv', 'utf8').trim().split('\n'), cols = head.split(',');
  for (let i = 0; i < 24; i++) {
    const v = rows[i * 7].split(','), answers = {}; cols.forEach((c, j) => { if (v[j] !== '' && !['Patient_ID', 'Diagnosis'].includes(c)) answers[c] = +v[j]; }); answers.Age = Math.max(18, answers.Age);
    const r = await call('/auth/register', { name: `Demo Patient ${i + 1}`, email: `patient${i + 1}@demo.app`, password: 'Patient123!', clinic: CL, consent: true, research: true, answers });
    console.log(`patient${i + 1}@demo.app`, r.error || r.assessment.band);
  }
  const t = (await call('/auth/login', { email: 'clinician@flarehaven.app', password: 'Clinic123!' })).token;
  for (const p of (await call('/clinician/overview', null, t)).patients.slice(0, 14)) { const pos = p.probability > .3;
    await call(`/clinician/patients/${p.id}/diagnosis`, { status: pos ? 'confirmed' : 'ruled_out', method: 'ultrasound', stage: pos ? 'II' : '' }, t); }
  console.log('diagnoses recorded for 14 patients');
})();

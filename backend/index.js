require('dotenv').config();
const express = require('express'), mongoose = require('mongoose'), bcrypt = require('bcryptjs'), jwt = require('jsonwebtoken'),
  crypto = require('crypto'), path = require('path'), { M, sym, predict, clean } = require('./lib/score');
const app = express(); app.set('trust proxy', 1);
app.use((req, res, next) => { res.set({ 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY', 'Referrer-Policy': 'no-referrer',
  'Content-Security-Policy': "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src https://fonts.gstatic.com; img-src 'self' data:; connect-src 'self'" }); next(); });
const hits = new Map(); // simple in-memory rate limit: 30 auth requests / 15 min / IP
app.use('/api/auth', (req, res, next) => { const n = (hits.get(req.ip) || []).filter(t => Date.now() - t < 9e5); n.push(Date.now()); hits.set(req.ip, n);
  n.length > 30 ? res.status(429).json({ error: 'Too many attempts. Try again in 15 minutes.' }) : next(); });
app.use(express.json({ limit: '50kb' })); app.use(express.static(path.join(__dirname, 'public')));
const SECRET = process.env.JWT_SECRET || 'dev-secret-change-me', PROD = process.env.NODE_ENV === 'production';
const sha = s => crypto.createHash('sha256').update(s).digest('hex');
const key = s => (s || '').toLowerCase().replace(/\s+/g, ' ').trim(); // clinic identifier

// ---------- Email (SMTP, or SendLiberty/Brevo API when their keys are set) ----------
let transporter = null;
if (process.env.SMTP_HOST && process.env.SMTP_USER) {
  transporter = require('nodemailer').createTransport({
    host: process.env.SMTP_HOST, port: Number(process.env.SMTP_PORT) || 587,
    secure: Number(process.env.SMTP_PORT) === 465,
    auth: { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS } });
}
const mailWrap = (title, body) => `
<div style="font-family:Arial,sans-serif;max-width:520px;margin:auto;border:1px solid #f3d5e4;border-radius:12px;overflow:hidden">
  <div style="background:linear-gradient(90deg,#d4568c,#ec9a63);color:#fff;padding:16px 20px;font-weight:bold">FlareHaven</div>
  <div style="padding:20px;color:#3b2334"><h2 style="margin-top:0">${title}</h2>${body}</div>
</div>`;
async function sendMail(to, subject, title, body) {
  const html = mailWrap(title, body);
  if (process.env.SL_API_KEY) {
    const r = await fetch('https://sendliberty.com/api/send', { method: 'POST',
      headers: { Authorization: `Bearer ${process.env.SL_API_KEY}`, 'X-API-Key': process.env.SL_API_KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ to, subject, html }) });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(d.error || d.message || `Email provider returned ${r.status}`);
    return;
  }
  if (process.env.BREVO_API_KEY) {
    const r = await fetch('https://api.brevo.com/v3/smtp/email', { method: 'POST',
      headers: { 'api-key': process.env.BREVO_API_KEY, 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ sender: { email: process.env.BREVO_SENDER || process.env.SMTP_USER, name: 'FlareHaven' },
        to: [{ email: to }], subject, htmlContent: html }) });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(d.message || d.code || `Email provider returned ${r.status}`);
    return;
  }
  if (!transporter) { console.log(`\n[EMAIL not configured → console]\nTo: ${to}\nSubject: ${subject}\n${html.replace(/<[^>]+>/g, ' ')}\n`); return; }
  await transporter.sendMail({ from: process.env.MAIL_FROM || '"FlareHaven" <no-reply@flarehaven.app>', to, subject, html });
}

const User = mongoose.model('User', new mongoose.Schema({ name: String, email: { type: String, unique: true, lowercase: true, trim: true },
  password: String, resetHash: String, resetExp: Date, otpHash: String, otpExp: Date,
  otpAttempts: { type: Number, default: 0 }, otpSentAt: Date,
  appleSub: { type: String, index: true }, role: { type: String, enum: ['patient', 'clinician'], default: 'patient' },
  phone: String, state: String, clinic: String, clinicKey: String, license: String, share: { type: Boolean, default: true }, research: { type: Boolean, default: false },
  consentAt: Date, fails: { type: Number, default: 0 }, lockUntil: Date,
  refreshHash: String, refreshExp: Date }, { timestamps: true }));
const Assessment = mongoose.model('Assessment', new mongoose.Schema({ user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', index: true },
  answers: Object, probability: Number, band: String, drivers: [String], modelVersion: String, prototype: Boolean,
  dx: { status: String, method: String, stage: String, by: mongoose.Schema.Types.ObjectId, at: Date } }, { timestamps: true }));

const Note = mongoose.model('Note', new mongoose.Schema({ patient: { type: mongoose.Schema.Types.ObjectId, index: true },
  clinician: { type: mongoose.Schema.Types.ObjectId, ref: 'User' }, text: String, status: { type: String, enum: ['reviewed', 'follow-up', 'referred'], default: 'reviewed' } }, { timestamps: true }));
// Patient ↔ clinician chat messages (same clinic only).
const Message = mongoose.model('Message', new mongoose.Schema({ from: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  to: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true }, clinicKey: { type: String, required: true, index: true },
  text: { type: String, required: true, maxlength: 1000 }, read: { type: Boolean, default: false } }, { timestamps: true }));
Message.schema.index({ from: 1, to: 1, createdAt: 1 });
// Pain / cycle diary: one entry per day per patient, used for monthly tracking (not fed to the model).
const DiaryEntry = mongoose.model('DiaryEntry', new mongoose.Schema({ user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', index: true },
  date: { type: String, required: true }, pain: { type: Number, min: 0, max: 10 }, bleeding: { type: String, enum: ['none', 'spotting', 'light', 'medium', 'heavy'] },
  symptoms: [String], note: { type: String, maxlength: 500 } }, { timestamps: true }));
DiaryEntry.schema.index({ user: 1, date: 1 }, { unique: true });
const SYMPTOMS = new Set(['cramps', 'headache', 'fatigue', 'bloating', 'nausea', 'backache', 'breast_tenderness',
  'dizziness', 'insomnia', 'low_mood', 'diarrhea', 'constipation', 'acne', 'heavy_flow']);
const save = async (uid, answers) => { const c = clean(answers); return Assessment.create({ user: uid, answers: c, ...predict(c), modelVersion: M.version, prototype: /synthetic/i.test(M.trained_on || '') }); };
const token = u => jwt.sign({ id: u._id }, SECRET, { expiresIn: '12h' });
// Refresh tokens rotate on every use; they expire after 3 days, forcing re-login.
const newRefresh = () => crypto.randomBytes(48).toString('hex');
const issueTokens = async u => {
  const refresh = newRefresh();
  u.refreshHash = sha(refresh); u.refreshExp = new Date(Date.now() + 3 * 864e5); await u.save();
  return { token: token(u), refresh };
};
const pub = u => ({ id: u._id, name: u.name, email: u.email, role: u.role, phone: u.phone, state: u.state, clinic: u.clinic, license: u.license, share: u.share, research: u.research });
const w = fn => (req, res) => fn(req, res).catch(e => { console.error(e); res.status(500).json({ error: 'Server error' }); });
const guard = (req, res, next) => { try { req.uid = jwt.verify((req.headers.authorization || '').slice(7), SECRET).id; next(); } catch { res.status(401).json({ error: 'Please log in again' }); } };
const bad = (res, m, c = 400) => res.status(c).json({ error: m });
const oid = id => /^[a-f\d]{24}$/i.test(id || '');

app.post('/api/auth/register', w(async (req, res) => {
  const { name, email, password, answers, role, clinic, license, code, consent, research, state } = req.body;
  if (!name?.trim() || !/^\S+@\S+\.\S+$/.test(email || '')) return bad(res, 'Valid name and email required');
  if ((password || '').length < 8) return bad(res, 'Password needs at least 8 characters');
  if (await User.findOne({ email: email.toLowerCase() })) return bad(res, 'Email already registered', 409);
  const clin = role === 'clinician';
  if (!key(clinic)) return bad(res, 'Please enter your clinic name or code');
  if (!clin && consent !== true) return bad(res, 'Consent is required to continue');
  if (!clin && !(Number(answers?.Age) >= 18)) return bad(res, 'You must be 18 or older to use FlareHaven');
  if (clin && code !== (process.env.CLINICIAN_CODE || 'FLARE-CLINIC')) return bad(res, 'Invalid clinic access code', 403);
  const u = await User.create({ name: name.trim(), email, password: await bcrypt.hash(password, 12), role: clin ? 'clinician' : 'patient',
    clinic, clinicKey: key(clinic), license, state: (state || '').slice(0, 60), research: !!research, consentAt: new Date() });
  res.json({ ...(await issueTokens(u)), user: pub(u), assessment: clin ? undefined : await save(u._id, answers) });
}));
app.post('/api/auth/login', w(async (req, res) => {
  const u = await User.findOne({ email: (req.body.email || '').toLowerCase() });
  if (u?.lockUntil > Date.now()) return bad(res, 'Account locked for 15 minutes after too many attempts', 429);
  if (!u || !(await bcrypt.compare(req.body.password || '', u.password))) {
    if (u) { u.fails = (u.fails || 0) + 1; if (u.fails >= 5) { u.lockUntil = Date.now() + 9e5; u.fails = 0; } await u.save(); }
    return bad(res, 'Incorrect email or password', 401);
  }
  u.fails = 0; u.lockUntil = undefined; await u.save();
  res.json({ ...(await issueTokens(u)), user: pub(u) });
}));
// Rotate the session: short-lived access token + 3-day refresh token.
app.post('/api/auth/refresh', w(async (req, res) => {
  const u = await User.findOne({ refreshHash: sha(req.body.refresh || ''), refreshExp: { $gt: Date.now() } });
  if (!u) return bad(res, 'Session expired — please log in again', 401);
  res.json(await issueTokens(u));
}));
app.post('/api/auth/logout', w(async (req, res) => {
  await User.updateOne({ refreshHash: sha(req.body.refresh || '') }, { $unset: { refreshHash: 1, refreshExp: 1 } });
  res.json({ ok: true });
}));
app.post('/api/auth/forgot', w(async (req, res) => {
  const u = await User.findOne({ email: (req.body.email || '').toLowerCase() }), out = {};
  if (u) {
    const code = String(crypto.randomInt(100000, 1000000));
    u.otpHash = sha(code + SECRET); u.otpExp = new Date(Date.now() + 10 * 60e3);
    u.otpAttempts = 0; u.otpSentAt = new Date(); await u.save();
    try {
      await sendMail(u.email, `${code} is your FlareHaven code`, 'Reset your password',
        `<p>Hi ${String(u.name || 'there').replace(/[<>&]/g, '')}, use this code to reset your FlareHaven password:</p>
         <p style="font-size:32px;letter-spacing:6px;font-weight:bold;color:#d4568c">${code}</p>
         <p>It expires in 10 minutes. If you didn't request this, ignore this email — your password stays the same.</p>`);
    } catch (e) { console.error('forgot mail failed:', e.message); }
    if (!PROD) out.devCode = code;
  }
  res.json(out); // same response whether or not the email exists
}));
app.post('/api/auth/reset-otp', w(async (req, res) => {
  const { email, code, password } = req.body;
  if ((password || '').length < 8) return bad(res, 'Password needs at least 8 characters');
  const u = await User.findOne({ email: (email || '').toLowerCase() });
  if (!u || !u.otpHash) return bad(res, 'Invalid or expired code — request a new one');
  if (u.otpAttempts >= 5 || u.otpExp < new Date()) return bad(res, 'Code expired — request a new one');
  if (sha(String(code || '') + SECRET) !== u.otpHash) {
    u.otpAttempts += 1; await u.save();
    return bad(res, 'That code is not correct');
  }
  u.password = await bcrypt.hash(password, 12);
  u.otpHash = u.otpExp = u.otpSentAt = undefined; u.otpAttempts = 0;
  u.resetHash = u.resetExp = undefined;
  await u.save(); res.json({ ok: true });
}));
app.post('/api/auth/reset', w(async (req, res) => {
  const { token: t, password } = req.body;
  if ((password || '').length < 8) return bad(res, 'Password needs at least 8 characters');
  const u = await User.findOne({ resetHash: sha(t || ''), resetExp: { $gt: Date.now() } });
  if (!u) return bad(res, 'Reset link is invalid or expired');
  u.password = await bcrypt.hash(password, 12); u.resetHash = u.resetExp = undefined; await u.save(); res.json({ ok: true });
}));
// Social sign-in: verify Google/Apple ID tokens, find-or-create the user.
const socialUser = async (provider, idToken) => {
  let email, name, appleSub;
  if (provider === 'google') {
    const r = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(idToken)}`);
    const d = await r.json();
    const auds = String(process.env.GOOGLE_CLIENT_IDS || process.env.GOOGLE_CLIENT_ID || '').split(',').map(s => s.trim()).filter(Boolean);
    if (!r.ok || !auds.includes(d.aud)) throw new Error('Google sign-in failed');
    email = d.email; name = d.name || email.split('@')[0];
  } else if (provider === 'apple') {
    const [h, p, s] = String(idToken).split('.');
    if (!h || !p || !s) throw new Error('Apple sign-in failed');
    const hdr = JSON.parse(Buffer.from(h, 'base64url').toString());
    const pl = JSON.parse(Buffer.from(p, 'base64url').toString());
    const auds = Array.isArray(process.env.APPLE_CLIENT_IDS) ? process.env.APPLE_CLIENT_IDS.split(',') : [process.env.APPLE_CLIENT_ID || ''];
    if (!auds.includes(pl.aud) || pl.iss !== 'https://appleid.apple.com') throw new Error('Apple sign-in failed');
    const keys = await (await fetch('https://appleid.apple.com/auth/keys')).json();
    const jwk = (keys.keys || []).find(k => k.kid === hdr.kid);
    if (!jwk) throw new Error('Apple sign-in failed');
    const key = crypto.createPublicKey({ key: jwk, format: 'jwk' });
    const ok = crypto.verify('sha256', Buffer.from(`${h}.${p}`), { key, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url'));
    if (!ok) throw new Error('Apple sign-in failed');
    let u = pl.sub ? await User.findOne({ appleSub: pl.sub }) : null;
    if (u) return u;
    email = pl.email; name = pl.email ? pl.email.split('@')[0] : 'FlareHaven user'; appleSub = pl.sub;
  } else throw new Error('Unsupported provider');
  if (!email) throw new Error('No email from provider — please use email sign-in');
  let u = email ? await User.findOne({ email: email.toLowerCase() }) : null;
  if (!u) u = await User.create({ name: String(name).slice(0, 80), email: email || `${provider}-${crypto.randomBytes(8).toString('hex')}@social.flarehaven.app`, password: crypto.randomBytes(32).toString('hex'), role: 'patient', consentAt: new Date(), appleSub });
  return u;
};
app.post('/api/auth/social', w(async (req, res) => {
  const { provider, idToken } = req.body;
  if (!['google', 'apple'].includes(provider) || !idToken) return bad(res, 'Invalid sign-in request');
  try { const u = await socialUser(provider, idToken); res.json({ ...(await issueTokens(u)), user: pub(u) }); }
  catch (e) { bad(res, e.message || 'Sign-in failed', 401); }
}));
app.get('/api/me', guard, w(async (req, res) => {
  const u = await User.findById(req.uid); if (!u) return bad(res, 'Not found', 401);
  const patient = u.role === 'patient';
  res.json({ user: pub(u), assessments: patient ? await Assessment.find({ user: u._id }).sort('-createdAt').limit(20) : [],
    notes: patient ? await Note.find({ patient: u._id }).sort('-createdAt').limit(5).populate('clinician', 'name') : [] });
}));
app.post('/api/profile', guard, w(async (req, res) => {
  const u = await User.findById(req.uid), b = req.body;
  if (!b.name?.trim()) return bad(res, 'Name is required');
  u.name = b.name.trim(); u.phone = (b.phone || '').slice(0, 30);
  u.state = (b.state || '').slice(0, 60);
  u.clinic = (b.clinic || '').slice(0, 100); u.clinicKey = key(u.clinic);
  if (u.role === 'clinician') u.license = (b.license || '').slice(0, 50); else { u.share = !!b.share; u.research = !!b.research; }
  await u.save(); res.json({ user: pub(u) });
}));
// ---- clinician area
const clin = [guard, (req, res, next) => User.findById(req.uid).then(u => u?.role === 'clinician' ? (req.u = u, next()) : bad(res, 'Clinicians only', 403)).catch(() => bad(res, 'Error', 500))];
app.get('/api/clinician/overview', clin, w(async (req, res) => {
  const us = await User.find({ role: 'patient', share: true, clinicKey: req.u.clinicKey }).select('name email phone');
  const as = await Assessment.aggregate([{ $match: { user: { $in: us.map(u => u._id) } } }, { $sort: { createdAt: -1 } }, { $group: { _id: '$user', a: { $first: '$$ROOT' }, n: { $sum: 1 } } }]);
  const m = Object.fromEntries(as.map(x => [String(x._id), x]));
  const patients = us.map(u => { const x = m[String(u._id)]; return { id: u._id, name: u.name, email: u.email, phone: u.phone, checkins: x?.n || 0, band: x?.a.band, probability: x?.a.probability, date: x?.a.createdAt, dx: x?.a.dx?.status }; })
    .sort((p, q) => (q.probability || 0) - (p.probability || 0));
  const c = b => patients.filter(p => p.band === b).length;
  res.json({ stats: { total: patients.length, high: c('high'), moderate: c('moderate'), low: c('low'),
    labelled: patients.filter(p => ['confirmed', 'ruled_out'].includes(p.dx)).length, awaiting: patients.filter(p => p.band && p.band !== 'low' && !p.dx).length,
    model: { version: M.version, auroc: M.auroc, source: M.trained_on } }, patients });
}));
app.get('/api/clinician/patients/:id', clin, w(async (req, res) => {
  if (!oid(req.params.id)) return bad(res, 'Patient not found', 404);
  const p = await User.findOne({ _id: req.params.id, role: 'patient', share: true, clinicKey: req.u.clinicKey }).select('name email phone createdAt');
  if (!p) return bad(res, 'Patient not found', 404);
  const assessments = await Assessment.find({ user: p._id }).sort('-createdAt').limit(20);
  res.json({ patient: p, assessments, symptoms: assessments[0] ? sym(assessments[0].answers) : [],
    notes: await Note.find({ patient: p._id }).sort('-createdAt').populate('clinician', 'name') });
}));
app.post('/api/clinician/patients/:id/notes', clin, w(async (req, res) => {
  if (!oid(req.params.id)) return bad(res, 'Patient not found', 404);
  if (!(req.body.text || '').trim()) return bad(res, 'Note is empty');
  res.json({ note: await Note.create({ patient: req.params.id, clinician: req.uid, text: req.body.text.slice(0, 1000), status: req.body.status }) });
}));
app.post('/api/assessments', guard, w(async (req, res) => res.json({ assessment: await save(req.uid, req.body.answers) })));
// ---- pain / cycle diary (patient-owned, one entry per day)
const diaryClean = b => {
  const o = {};
  if (!/^\d{4}-\d{2}-\d{2}$/.test(b.date || '')) return null;
  o.date = b.date;
  if (b.pain !== undefined && b.pain !== null && b.pain !== '') { const p = Number(b.pain); if (!Number.isFinite(p) || p < 0 || p > 10) return null; o.pain = p; }
  if (b.bleeding !== undefined && b.bleeding !== '') { if (!['none', 'spotting', 'light', 'medium', 'heavy'].includes(b.bleeding)) return null; o.bleeding = b.bleeding; }
  if (Array.isArray(b.symptoms)) o.symptoms = [...new Set(b.symptoms.filter(x => SYMPTOMS.has(x)))].slice(0, 15);
  if (b.note) o.note = String(b.note).slice(0, 500);
  return o;
};
app.get('/api/diary', guard, w(async (req, res) => {
  const days = Math.min(Math.max(+req.query.days || 120, 1), 365);
  const since = new Date(Date.now() - days * 864e5).toISOString().slice(0, 10);
  res.json({ entries: await DiaryEntry.find({ user: req.uid, date: { $gte: since } }).sort('-date').limit(days) });
}));
app.post('/api/diary', guard, w(async (req, res) => {
  const o = diaryClean(req.body); if (!o) return bad(res, 'Invalid diary entry');
  const e = await DiaryEntry.findOneAndUpdate({ user: req.uid, date: o.date }, o, { upsert: true, new: true, setDefaultsOnInsert: true });
  res.json({ entry: e });
}));
app.delete('/api/diary/:id', guard, w(async (req, res) => {
  if (!oid(req.params.id)) return bad(res, 'Entry not found', 404);
  await DiaryEntry.deleteOne({ _id: req.params.id, user: req.uid }); res.json({ ok: true });
}));
app.post('/api/clinician/patients/:id/diagnosis', clin, w(async (req, res) => {
  if (!oid(req.params.id)) return bad(res, 'Patient not found', 404);
  const p = await User.findOne({ _id: req.params.id, role: 'patient', clinicKey: req.u.clinicKey }); if (!p) return bad(res, 'Patient not found', 404);
  const { status, method, stage } = req.body; if (!['confirmed', 'ruled_out', 'pending'].includes(status)) return bad(res, 'Invalid outcome');
  const a = await Assessment.findOne({ user: p._id }).sort('-createdAt'); if (!a) return bad(res, 'No check-in to label');
  a.dx = { status, method: (method || '').slice(0, 40), stage: (stage || '').slice(0, 20), by: req.uid, at: new Date() }; await a.save(); res.json({ dx: a.dx });
}));
// Anonymised, consented, clinician-labelled data for retraining (no names, emails or IDs)
app.get('/api/clinician/export.csv', clin, w(async (req, res) => {
  const us = await User.find({ role: 'patient', research: true, clinicKey: req.u.clinicKey }).select('_id');
  const as = await Assessment.find({ user: { $in: us.map(u => u._id) }, 'dx.status': { $in: ['confirmed', 'ruled_out'] } });
  const rows = as.map(a => [...M.features.map(f => a.answers?.[f] ?? ''), a.dx.status === 'confirmed' ? 1 : 0].join(','));
  res.set({ 'Content-Type': 'text/csv', 'Content-Disposition': 'attachment; filename=flarehaven_labelled.csv' }).send([[...M.features, 'Diagnosis'].join(','), ...rows].join('\n'));
}));
// Low-resource clinic finder: public & safety-net hospitals per Nigerian state.
// Names are real public institutions; precise locations are resolved via maps search.
const CLINIC_DIRECTORY = [
  ['Lagos', 'Lagos University Teaching Hospital (LUTH)', 'Lagos Island', 6.5146557, 3.4907375],
  ['Lagos', 'Lagos State University Teaching Hospital (LASUTH)', 'Ikeja', 6.601627, 3.3515981],
  ['Ogun', 'Olabisi Onabanjo University Teaching Hospital', 'Sagamu', 6.8477165, 3.6440551],
  ['Oyo', 'University College Hospital (UCH)', 'Ibadan', 7.4028275, 3.9037086],
  ['Osun', 'Obafemi Awolowo University Teaching Hospital', 'Ile-Ife', 7.482824, 4.5604451],
  ['Ondo', 'Federal Medical Centre, Owo', 'Owo', 7.1962012, 5.5868016],
  ['Ekiti', 'Federal Teaching Hospital, Ado-Ekiti', 'Ado-Ekiti', 7.6232482, 5.22274],
  ['Kwara', 'University of Ilorin Teaching Hospital', 'Ilorin', 8.4796532, 4.5320177],
  ['Kogi', 'Federal Medical Centre, Lokja', 'Lokja'],
  ['Benue', 'Benue State University Teaching Hospital', 'Makurdi', 7.7261943, 8.5689914],
  ['Nasarawa', 'Nasarawa State University Teaching Hospital', 'Lafia', 8.4960459, 8.5147636],
  ['Niger', 'Federal Medical Centre, Bida', 'Bida', 9.083333, 6.016667],
  ['Kwara', 'General Hospital, Ilorin', 'Ilorin', 8.4790301, 4.5341335],
  ['Abia', 'Federal Medical Centre, Umuahia', 'Umuahia', 5.5168074, 7.5007381],
  ['Imo', 'Federal Medical Centre, Owerri', 'Owerri', 5.489736, 7.0341973],
  ['Anambra', 'Nnamdi Azikiwe University Teaching Hospital', 'Nnewi', 6.019531, 6.917181],
  ['Enugu', 'University of Nigeria Teaching Hospital', 'Enugu', 6.2987215, 7.4616232],
  ['Ebonyi', 'Federal Teaching Hospital, Abakaliki', 'Abakaliki', 6.3210323, 8.0921466],
  ['Cross River', 'University of Calabar Teaching Hospital', 'Calabar', 4.9553076, 8.3509878],
  ['Akwa Ibom', 'University of Uyo Teaching Hospital', 'Uyo', 4.9893785, 7.997719],
  ['Rivers', 'University of Port Harcourt Teaching Hospital', 'Port Harcourt', 4.7676576, 7.0188527],
  ['Bayelsa', 'Federal Medical Centre, Yenagoa', 'Yenagoa', 4.9372079, 6.2664427],
  ['Delta', 'Federal Medical Centre, Asaba', 'Asaba', 6.1858825, 6.7297071],
  ['Edo', 'University of Benin Teaching Hospital (UBTH)', 'Benin City', 6.3330586, 5.6221058],
  ['Delta', 'Delta State University Teaching Hospital', 'Abraka', 5.7836006, 6.1004743],
  ['Lagos', 'Lagos Mainland Hospital', 'Yaba', 6.5068212, 3.3754881],
  ['FCT', 'National Hospital, Abuja', 'Abuja', 9.0643305, 7.4892974],
  ['FCT', 'University of Abuja Teaching Hospital', 'Gwagwalada', 8.9496212, 7.0624436],
  ['Kaduna', 'Ahmadu Bello University Teaching Hospital', 'Zaria', 11.0248119, 7.6518533],
  ['Kano', 'Aminu Kano Teaching Hospital', 'Kano', 11.9630456, 8.5503421],
  ['Katsina', 'Federal Medical Centre, Katsina', 'Katsina', 12.9894283, 7.6006278],
  ['Jigawa', 'Federal Medical Centre, Dutse', 'Dutse', 11.6909859, 9.3390747],
  ['Kebbi', 'Federal Medical Centre, Birnin Kebbi', 'Birnin Kebbi', 12.4573462, 4.2006114],
  ['Sokoto', 'Usmanu Danfodiyo University Teaching Hospital', 'Sokoto', 13.0610588, 5.2373194],
  ['Zamfara', 'Federal Medical Centre, Gusau', 'Gusau', 12.1658358, 6.6606398],
  ['Borno', 'University of Maiduguri Teaching Hospital', 'Maiduguri', 11.8251734, 13.1826716],
  ['Yobe', 'Federal Medical Centre, Damaturu', 'Damaturu', 11.747, 11.9608],
  ['Gombe', 'Federal Medical Centre, Gombe', 'Gombe', 10.2822161, 11.1629771],
  ['Adamawa', 'Federal Medical Centre, Yola', 'Yola', 9.2089255, 12.4802485],
  ['Taraba', 'Federal Medical Centre, Jalingo', 'Jalingo', 8.9000407, 11.3681561],
  ['Plateau', 'Jos University Teaching Hospital', 'Jos', 9.9163293, 8.8915327],
  ['Niger', 'General Hospital, Minna', 'Minna', 9.612486, 6.5446701],
  ['Oyo', 'Ring Road State Hospital', 'Ibadan', 7.3783681, 3.8972331],
  ['Lagos', 'Lagos Island Maternity Hospital', 'Lagos Island', 6.4486616, 3.3973778],
];
const havKm = (a, b, c, d) => { // haversine distance in km
  const R = 6371, rad = x => x * Math.PI / 180;
  const dLat = rad(c - a), dLng = rad(d - b);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a)) * Math.cos(rad(c)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
};
app.get('/api/clinics', (req, res) => {
  const state = (req.query.state || '').toString();
  const lat = parseFloat(req.query.lat), lng = parseFloat(req.query.lng);
  const near = Number.isFinite(lat) && Number.isFinite(lng);
  const rows = CLINIC_DIRECTORY
    .map(([st, name, area, la, ln]) => ({ name, area, state: st, lat: la ?? null, lng: ln ?? null }))
    .filter(c => !state || c.state.toLowerCase() === state.toLowerCase());
  if (near) {
    for (const c of rows) c.km = c.lat != null ? Math.round(havKm(lat, lng, c.lat, c.lng) * 10) / 10 : null;
    rows.sort((a, b) => (a.km ?? 1e9) - (b.km ?? 1e9));
  }
  res.json({ clinics: rows, located: near });
});
// ---- AI assistant: free LLM proxy (Pollinations, no key). Guardrailed for pelvic health.
const AI_SYSTEM = `You are FlareHaven Assistant, a warm, knowledgeable pelvic-health companion inside a women's health app. ` +
  `You may answer questions in ANY language the user writes in — always reply in the same language they use. ` +
  `You give general wellness information about menstrual health, endometriosis, pelvic pain and self-care. ` +
  `You are NOT a doctor: never diagnose, never prescribe medication or dosage, and always encourage consulting a clinician for persistent or severe symptoms. ` +
  `Be concise (under 150 words), warm and practical. If a question is unrelated to health, gently steer back.`;
app.post('/api/ai/chat', guard, w(async (req, res) => {
  const msgs = (req.body.messages || []).slice(-20).map(m => ({ role: ['user', 'assistant'].includes(m.role) ? m.role : 'user', content: String(m.content || '').slice(0, 2000) }));
  if (!msgs.length || msgs[msgs.length - 1].role !== 'user') return bad(res, 'Empty message');
  const ask = async url => {
    const r = await fetch(url, { signal: AbortSignal.timeout(40000) });
    if (!r.ok) throw new Error('upstream ' + r.status);
    const t = (await r.text()).trim();
    if (!t) throw new Error('empty');
    return t.slice(0, 4000);
  };
  const body = JSON.stringify({ messages: [{ role: 'system', content: AI_SYSTEM }, ...msgs], model: 'openai' });
  const last = encodeURIComponent(msgs[msgs.length - 1].content.slice(0, 1500));
  const attempts = [
    () => fetch('https://text.pollinations.ai/', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body, signal: AbortSignal.timeout(40000) }).then(async r => {
      if (!r.ok) throw new Error('upstream ' + r.status);
      const t = (await r.text()).trim(); if (!t) throw new Error('empty'); return t.slice(0, 4000);
    }),
    () => ask(`https://text.pollinations.ai/${last}?model=openai`),
    () => ask(`https://text.pollinations.ai/openai/${last}`),
  ];
  for (const a of attempts) {
    try { return res.json({ reply: await a() }); } catch (e) { console.error('AI attempt failed:', e.message); }
  }
  res.status(502).json({ error: 'The assistant is resting right now — please try again in a moment.' });
}));
// ---- messaging: patients ↔ clinicians of the same clinic
const canMessage = async (from, to) => {
  if (String(from._id) === String(to._id)) return false;
  if (from.role === 'patient' && to.role === 'clinician') return from.clinicKey === to.clinicKey && to.clinicKey;
  if (from.role === 'clinician' && to.role === 'patient') return from.clinicKey === to.clinicKey && to.clinicKey && to.share !== false;
  return false;
};
app.get('/api/messages/threads', guard, w(async (req, res) => {
  const me = await User.findById(req.uid); if (!me) return bad(res, 'Not found', 401);
  const others = me.role === 'clinician'
    ? await User.find({ role: 'patient', clinicKey: me.clinicKey, share: { $ne: false } }).select('name role')
    : await User.find({ role: 'clinician', clinicKey: me.clinicKey }).select('name role clinic');
  const ids = others.map(u => u._id);
  const msgs = await Message.find({ clinicKey: me.clinicKey, $or: [{ from: me._id, to: { $in: ids } }, { to: me._id, from: { $in: ids } }] })
    .sort('-createdAt').limit(500);
  const threads = [];
  for (const u of others) {
    const convo = msgs.filter(m => (String(m.from) === String(me._id) && String(m.to) === String(u._id)) || (String(m.to) === String(me._id) && String(m.from) === String(u._id)));
    if (!convo.length) continue;
    const last = convo[0];
    threads.push({ user: { id: u._id, name: u.name, role: u.role, clinic: u.clinic }, last: last.text, at: last.createdAt,
      unread: convo.filter(m => String(m.to) === String(me._id) && !m.read).length });
  }
  threads.sort((a, b) => new Date(b.at) - new Date(a.at));
  res.json({ threads });
}));
app.get('/api/messages/:userId', guard, w(async (req, res) => {
  if (!oid(req.params.userId)) return bad(res, 'Not found', 404);
  const msgs = await Message.find({ $or: [{ from: req.uid, to: req.params.userId }, { from: req.params.userId, to: req.uid }] }).sort('createdAt').limit(300);
  await Message.updateMany({ from: req.params.userId, to: req.uid, read: false }, { read: true });
  res.json({ messages: msgs });
}));
app.post('/api/messages', guard, w(async (req, res) => {
  const text = (req.body.text || '').trim().slice(0, 1000);
  if (!text) return bad(res, 'Message is empty');
  if (!oid(req.body.to)) return bad(res, 'Invalid recipient');
  const [me, to] = await Promise.all([User.findById(req.uid), User.findById(req.body.to)]);
  if (!me || !to || !(await canMessage(me, to))) return bad(res, 'You can only message clinicians or patients in your clinic', 403);
  res.json({ message: await Message.create({ from: me._id, to: to._id, clinicKey: me.clinicKey, text }) });
}));
app.get('/api/model', (_, res) => res.json(M));
app.post('/api/auth/change', guard, w(async (req, res) => {
  const u = await User.findById(req.uid), { current, password } = req.body;
  if (!(await bcrypt.compare(current || '', u.password))) return bad(res, 'Current password is incorrect', 401);
  if ((password || '').length < 8) return bad(res, 'New password needs at least 8 characters');
  u.password = await bcrypt.hash(password, 12); await u.save(); res.json({ ok: true });
}));
app.delete('/api/account', guard, w(async (req, res) => {
  const u = await User.findById(req.uid); if (!(await bcrypt.compare(req.body.password || '', u.password))) return bad(res, 'Password is incorrect', 401);
  await Promise.all([Assessment.deleteMany({ user: u._id }), Note.deleteMany({ $or: [{ patient: u._id }, { clinician: u._id }] }),
    DiaryEntry.deleteMany({ user: u._id }), Message.deleteMany({ $or: [{ from: u._id }, { to: u._id }] }), u.deleteOne()]); res.json({ ok: true });
}));
app.get('/api/health', (_, res) => res.json({ ok: true, model: { auroc: M.auroc, note: M.note } }));

mongoose.connect(process.env.MONGODB_URI || 'mongodb://127.0.0.1:27017/flarehaven')
  .then(() => app.listen(process.env.PORT || 3000, () => console.log('FlareHaven running on port', process.env.PORT || 3000)))
  .catch(e => { console.error('MongoDB connection failed:', e.message); process.exit(1); });

"""Train the FlareHaven risk model and export it as JSON for the Node backend."""
import pandas as pd, numpy as np, json
from sklearn.model_selection import train_test_split
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score, roc_curve
LABELS = {'Age':'Age','BMI':'Body mass index','Age_at_Menarche':'Early first period','Cycle_Length_Days':'Short cycle length',
 'Menstrual_Irregularity':'Irregular periods','Heavy_Menstrual_Bleeding':'Heavy bleeding','Dysmenorrhea_Severity':'Severe period pain',
 'Chronic_Pelvic_Pain_Severity':'Pelvic pain outside periods','Dyspareunia':'Pain during sex','Painful_Bowel_Movements':'Painful bowel movements',
 'Painful_Urination_Cyclic':'Painful urination near periods','Leg_Back_Pain':'Pain spreading to leg or back','Family_History_Endometriosis':'Family history','Infertility_12m':'Difficulty conceiving',
 'Known_Cyst_History':'History of ovarian cysts','Parity':'Fewer births','Symptom_Duration_Months':'Long-lasting symptoms','Prior_Pelvic_Surgery':'Previous pelvic surgery','Prior_PID':'Previous pelvic infection',
 'Fatigue':'Frequent fatigue','Bloating_Nausea':'Bloating or nausea','Missed_Work_School':'Missed work or school'}
import sys
SRC = sys.argv[1] if len(sys.argv) > 1 else 'synthetic_endometriosis_dataset.csv'  # e.g. python train.py ../flarehaven_labelled.csv
df = pd.read_csv(SRC)
assert len(df) >= 300 or 'synthetic' in SRC, 'Need at least 300 labelled records to retrain'
X = df.drop(columns=[c for c in ['Patient_ID', 'Diagnosis', 'Hormone_Abnormality'] if c in df]); y = df.Diagnosis  # hormone labs can't be self-reported
Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=.25, stratify=y, random_state=1)
med = Xtr.median(); fill = lambda A: A.fillna(med)
mu, sd = fill(Xtr).mean(), fill(Xtr).std()
sc = lambda A: (fill(A) - mu) / sd
m = LogisticRegression(C=.5, max_iter=2000).fit(sc(Xtr), ytr)
p = m.predict_proba(sc(Xte))[:, 1]
fpr, tpr, th = roc_curve(yte, p)
def thr_at(s):  # threshold reaching sensitivity s, or the strictest one available
    ok = np.where(tpr >= s)[0]
    return float(th[ok[0]]) if len(ok) else float(th[-1])
thr = thr_at
auc = roc_auc_score(yte, p)
print(f'AUROC {auc:.3f} | thr@90%sens {thr(.9):.2f} (spec {1-fpr[np.argmax(tpr>=.9)]:.2f}) | thr@80%sens {thr(.8):.2f}')
sd_safe = sd.replace(0, 1.0)  # constant features would otherwise produce NaN scores
json.dump(dict(features=list(X.columns), medians=med.tolist(), mean=mu.tolist(), std=sd_safe.tolist(), coef=m.coef_[0].tolist(),
  intercept=float(m.intercept_[0]), thr_sens90=thr(.9), thr_balanced=thr(.8), auroc=round(auc, 3), labels=LABELS,
  version=pd.Timestamp.now().strftime('%Y%m%d-%H%M'), trained_on=SRC, n_train=len(df),
  note='Trained on SYNTHETIC data. Prototype only, not clinically validated.' if 'synthetic' in SRC else 'Trained on real clinic data. Validate externally before clinical use.'), open('../backend/model.json', 'w'), indent=1)

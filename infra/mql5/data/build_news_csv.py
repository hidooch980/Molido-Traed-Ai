"""Build molido_news_hist.csv: USD/EUR/GBP/JPY high-impact events, 2023-01-01..2026-11-21 (UTC).
Part 1 (2023-01-01..2025-04-04): Forex Factory snapshot, HF dataset Ehsanrs2/Forex_Factory_Calendar (High impact).
Part 2 (2025-04-05..2026-11-21): official schedules: BLS (NFP/CPI/PPI/JOLTS/ECI), Fed (FOMC), ECB, BoE, BoJ
  + deterministic rules (weekly claims Thu 08:30 ET, ADP = NFP-2d, ISM mfg 1st / services 3rd business day).
Columns: time_utc,currency,impact,title,src   (src: ff | official | rule)"""
import re, html, sys, csv
from datetime import datetime, timedelta, date, timezone
from zoneinfo import ZoneInfo
import pandas as pd
D = '/workspace/tools/molido-news-cal/'
START = pd.Timestamp('2023-01-01', tz='UTC'); FF_END = pd.Timestamp('2025-04-05', tz='UTC'); END = pd.Timestamp('2026-11-22', tz='UTC')
rows = []
# ---- part 1
df = pd.read_csv('/tmp/cal/ff.csv', usecols=['DateTime','Currency','Impact','Event'], dtype=str)
df['t'] = pd.to_datetime(df['DateTime'], utc=True, errors='coerce')
h = df[df.Impact.str.contains('High', na=False) & df.Currency.isin(['USD','EUR','GBP','JPY']) & (df.t >= START) & (df.t < FF_END)]
for r in h.itertuples():
    rows.append((r.t.to_pydatetime(), r.Currency, 'High', str(r.Event).replace(',', ';').strip(), 'ff'))
n_ff = len(rows)
# ---- part 2
NY, BER, LON = ZoneInfo('America/New_York'), ZoneInfo('Europe/Berlin'), ZoneInfo('Europe/London')
GAP0, GAP1 = datetime(2025,4,5,tzinfo=timezone.utc), datetime(2026,11,22,tzinfo=timezone.utc)
def add(dt_utc, ccy, title, src='official'):
    if GAP0 <= dt_utc < GAP1: rows.append((dt_utc, ccy, 'High', title, src))
def loc(d, hh, mm, tz): return datetime(d.year,d.month,d.day,hh,mm,tzinfo=tz).astimezone(timezone.utc)
# BLS
nfp_dates = []
for fn in ('bls_2025.txt','bls_2026.txt'):
    for m in re.finditer(r'\|\s*\w+, (\w+) (\d+), (\d{4}) \|\s*(\d+):(\d+) (AM|PM) \|\s*([^|]+?)\s*\|', open(D+fn).read()):
        mon, dd, yy, hh, mi, ap, name = m.groups()
        d = datetime.strptime(f'{mon} {dd} {yy}', '%B %d %Y').date()
        hh = int(hh) % 12 + (12 if ap == 'PM' else 0)
        t = loc(d, hh, int(mi), NY)
        if re.match(r'Employment Situation for ', name): add(t,'USD','Non-Farm Employment Change / Unemployment Rate'); nfp_dates.append(d)
        elif re.match(r'Consumer Price Index for ', name): add(t,'USD','CPI m/m / Core CPI m/m')
        elif re.match(r'Producer Price Index for ', name): add(t,'USD','PPI m/m / Core PPI m/m')
        elif name.startswith('Job Openings and Labor Turnover Survey'): add(t,'USD','JOLTS Job Openings')
        elif re.match(r'Employment Cost Index for ', name): add(t,'USD','Employment Cost Index q/q')
# FOMC
txt = re.sub(r'\s+',' ',html.unescape(re.sub(r'<script.*?</script>|<style.*?</style>|<[^>]+>',' ',open(D+'fomc.html',encoding='utf-8',errors='ignore').read(), flags=re.S)))
MON = {m:i for i,m in enumerate(['January','February','March','April','May','June','July','August','September','October','November','December'],1)}
for y in (2025, 2026):
    i = txt.find(f'{y} FOMC Meetings'); j = txt.find(f'{y-1} FOMC Meetings') if y == 2026 else txt.find('2024 FOMC Meetings')
    seg = txt[i:(j if j > i else i+12000)]
    for m in re.finditer(r'(January|February|March|April|May|June|July|August|September|October|November|December) (\d+)(?:-(\d+))?(\*?)(?: \(notation vote\))? Statement(.{0,260}?)(?=(?:January|February|March|April|May|June|July|August|September|October|November|December) \d+(?:-\d+)?\*?(?: \(notation vote\))? Statement|$)', seg):
        mon, d1, d2, star, rest = m.groups()
        d = date(y, MON[mon], int(d2 or d1))
        if 'notation' in m.group(0)[:60]: continue
        add(loc(d,14,0,NY),'USD','FOMC Statement / Federal Funds Rate')
        add(loc(d,14,30,NY),'USD','FOMC Press Conference')
        mm = re.search(r'Released (\w+) (\d+), (\d{4})', rest)
        if mm:
            add(loc(date(int(mm.group(3)), MON[mm.group(1)], int(mm.group(2))),14,0,NY),'USD','FOMC Meeting Minutes')
# ECB (Governing Council monetary policy meetings; decision 14:15 CET/CEST, press conf 14:45)
for s in ['2025-04-17','2025-06-05','2025-07-24','2025-09-11','2025-10-30','2025-12-18','2026-02-05','2026-03-19','2026-04-30','2026-06-11','2026-07-23','2026-09-10','2026-10-29','2026-12-17']:
    d = date.fromisoformat(s); add(loc(d,14,15,BER),'EUR','Main Refinancing Rate / Monetary Policy Statement'); add(loc(d,14,45,BER),'EUR','ECB Press Conference')
# BoE (2025 from BoE published schedule; 2026 parsed from BoE page) 12:00 UK local
boe = ['2025-05-08','2025-06-19','2025-08-07','2025-09-18','2025-11-06','2025-12-18']
bt = re.sub(r'\s+',' ',html.unescape(re.sub(r'<script.*?</script>|<style.*?</style>|<[^>]+>',' ',open(D+'boe.html',encoding='utf-8',errors='ignore').read(), flags=re.S)))
seg = bt[bt.find('2026 confirmed dates'):bt.find('2027 confirmed dates')]
for m in re.finditer(r'Thursday (\d+) (\w+)', seg): boe.append(f'2026-{MON[m.group(2)]:02d}-{int(m.group(1)):02d}')
assert len(boe) == 14, boe
for s in boe: add(loc(date.fromisoformat(s),12,0,LON),'GBP','Official Bank Rate / Monetary Policy Summary')
# BoJ (decision ~03:00 UTC, press conf ~06:30 UTC; end day of the 2-day MPM)
for s in ['2025-05-01','2025-06-17','2025-07-31','2025-09-19','2025-10-30','2025-12-19','2026-01-23','2026-03-19','2026-04-28','2026-06-16','2026-07-31','2026-09-18','2026-10-30','2026-12-18']:
    d = date.fromisoformat(s); add(datetime(d.year,d.month,d.day,3,0,tzinfo=timezone.utc),'JPY','BOJ Policy Rate / Monetary Policy Statement'); add(datetime(d.year,d.month,d.day,6,30,tzinfo=timezone.utc),'JPY','BOJ Press Conference')
# rules
d = date(2025,4,10)
while d < date(2026,11,22):
    add(loc(d,8,30,NY),'USD','Unemployment Claims','rule'); d += timedelta(days=7)
for nd in nfp_dates:
    ad = nd - timedelta(days=2)
    if ad.weekday() == 2 and ad >= date(2025,4,5): add(loc(ad,8,15,NY),'USD','ADP Non-Farm Employment Change','rule')
from pandas.tseries.holiday import USFederalHolidayCalendar
from pandas.tseries.offsets import CustomBusinessDay
cbd = CustomBusinessDay(calendar=USFederalHolidayCalendar())
for y in (2025, 2026):
    for mth in range(1, 13):
        first = pd.Timestamp(y, mth, 1)
        b1 = (first - cbd + cbd) if False else (first if first.weekday() < 5 and first not in USFederalHolidayCalendar().holidays(first, first) else first + cbd)
        b3 = b1 + 2*cbd
        add(loc(b1.date(),10,0,NY),'USD','ISM Manufacturing PMI','rule'); add(loc(b3.date(),10,0,NY),'USD','ISM Services PMI','rule')
rows.sort(key=lambda r: (r[0], r[1], r[3]))
seen, out = set(), []
for r in rows:
    k = (r[0], r[1], r[3])
    if k in seen: continue
    seen.add(k); out.append(r)
with open(sys.argv[1], 'w', newline='') as f:
    f.write('time_utc,currency,impact,title,src\n')
    for t, c, i, ti, s in out: f.write(f'{t.astimezone(timezone.utc):%Y-%m-%d %H:%M},{c},{i},{ti},{s}\n')
cnt = pd.Series([r[4] for r in out]).value_counts().to_dict()
print('rows', len(out), cnt, 'ff', n_ff, 'first', out[0][0], 'last', out[-1][0])
print(pd.Series([r[0].strftime('%Y-%m') for r in out]).value_counts().sort_index().to_string())

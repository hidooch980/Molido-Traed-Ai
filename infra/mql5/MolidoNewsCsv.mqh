//+------------------------------------------------------------------+
//| MolidoNewsCsv.mqh - Expert 2.45 tester-only historical calendar.  |
//| The MT5 calendar is not available in the Strategy Tester, so when  |
//| MQL_TESTER is true the news filters (2.43 #6, 2.44 RT06) read a    |
//| CSV: time_utc,currency,impact,title,src. Live is unchanged.        |
//| Source: Forex Factory snapshot to 2025-04-04, official schedules + |
//| rules after (see data/build_news_csv.py). Missing/empty => BLOCK.  |
//+------------------------------------------------------------------+
#ifndef MOLIDO_NEWS_CSV_MQH
#define MOLIDO_NEWS_CSV_MQH

#resource "data\\molido_news_hist.csv" as string g_nc_resource

datetime g_nc_t[];
string   g_nc_ccy[];
string   g_nc_title[];
int      g_nc_n = 0;
int      g_nc_state = 0;     // 0 not tried, 1 loaded, -1 failed
string   g_nc_source = "";

bool ExpertCurrencyMatch(const string symbol, const string currency);
bool Ag244CcyMatch(const string symbol, const string ccy);

bool NewsCsvAddLine(string line)
  {
   StringTrimRight(line);
   StringTrimLeft(line);
   if(StringLen(line) < 16 || StringGetCharacter(line, 0) == 't')
      return(true); // header / blank
   string p[];
   if(StringSplit(line, ',', p) < 4)
      return(true);
   if(p[2] != "High")
      return(true);
   string ts = p[0];
   StringReplace(ts, "-", ".");
   datetime t = StringToTime(ts);
   if(t <= 0)
      return(true);
   int n = g_nc_n + 1;
   ArrayResize(g_nc_t, n);
   ArrayResize(g_nc_ccy, n);
   ArrayResize(g_nc_title, n);
   g_nc_t[g_nc_n] = t;
   g_nc_ccy[g_nc_n] = p[1];
   g_nc_title[g_nc_n] = p[3];
   g_nc_n = n;
   return(true);
  }

bool NewsCsvReadFile(const string name, const int flags)
  {
   int h = FileOpen(name, FILE_READ | FILE_TXT | FILE_ANSI | flags);
   if(h == INVALID_HANDLE)
      return(false);
   while(!FileIsEnding(h))
      NewsCsvAddLine(FileReadString(h));
   FileClose(h);
   return(g_nc_n > 0);
  }

bool NewsCsvLoad()
  {
   if(g_nc_state != 0)
      return(g_nc_state > 0);
   g_nc_n = 0;
   string name = ExpertNewsCsvName;
   if(NewsCsvReadFile(name, FILE_COMMON))
      g_nc_source = "Common\\Files\\" + name;
   else
     {
      g_nc_n = 0;
      if(NewsCsvReadFile(name, 0))
         g_nc_source = "MQL5\\Files\\" + name;
     }
   if(g_nc_n <= 0 && ExpertNewsCsvEmbedFallback)
     {
      string lines[];
      int k = StringSplit(g_nc_resource, '\n', lines);
      g_nc_n = 0;
      for(int i = 0; i < k; i++)
         NewsCsvAddLine(lines[i]);
      if(g_nc_n > 0)
         g_nc_source = "embedded resource (file not found)";
     }
   if(g_nc_n <= 0)
     {
      g_nc_state = -1;
      Print("MolidoNewsCsv: no calendar rows in tester (file ", name, " missing/empty) — news filters will BLOCK");
      return(false);
     }
   g_nc_state = 1;
   Print("MolidoNewsCsv: loaded ", g_nc_n, " high-impact events ",
         TimeToString(g_nc_t[0], TIME_DATE), "..", TimeToString(g_nc_t[g_nc_n - 1], TIME_DATE),
         " from ", g_nc_source);
   return(true);
  }

//--- First index with g_nc_t >= t (file is sorted).
int NewsCsvLowerBound(const datetime t)
  {
   int lo = 0, hi = g_nc_n;
   while(lo < hi)
     {
      int mid = (lo + hi) / 2;
      if(g_nc_t[mid] < t) lo = mid + 1; else hi = mid;
     }
   return(lo);
  }

//--- mode 0 = Expert 2.43 currency match, 1 = Agents 2.44 match.
//--- Returns true when blocked (event in window, or no data => BLOCK).
bool NewsCsvBlocked(const string symbol, const datetime now_utc, const int mins_before,
                    const int mins_after, const int mode, string &why)
  {
   if(!NewsCsvLoad())
     { why = "news CSV unavailable in tester — BLOCK"; return(true); }
   if(now_utc < g_nc_t[0] - 86400 * 3 || now_utc > g_nc_t[g_nc_n - 1] + 86400 * 3)
     { why = "news CSV does not cover this date — BLOCK"; return(true); }
   datetime from = now_utc - mins_after * 60;
   datetime to   = now_utc + mins_before * 60;
   for(int i = NewsCsvLowerBound(from); i < g_nc_n && g_nc_t[i] <= to; i++)
     {
      bool m = (mode == 1 ? Ag244CcyMatch(symbol, g_nc_ccy[i]) : ExpertCurrencyMatch(symbol, g_nc_ccy[i]));
      if(!m)
         continue;
      why = "high-impact " + g_nc_ccy[i] + " " + g_nc_title[i] + " (csv) within -" +
            IntegerToString(mins_before) + "/+" + IntegerToString(mins_after) + " min";
      return(true);
     }
   return(false);
  }

//--- 2.47: event due within the next `mins` minutes. False when there is no data (never forces an exit).
bool NewsCsvSoon(const string symbol, const datetime now_utc, const int mins, string &why)
  {
   if(!NewsCsvLoad())
      return(false);
   if(now_utc < g_nc_t[0] || now_utc > g_nc_t[g_nc_n - 1] + 86400)
      return(false);
   datetime to = now_utc + mins * 60;
   for(int i = NewsCsvLowerBound(now_utc); i < g_nc_n && g_nc_t[i] <= to; i++)
     {
      if(!ExpertCurrencyMatch(symbol, g_nc_ccy[i]))
         continue;
      why = "high-impact " + g_nc_ccy[i] + " " + g_nc_title[i] + " (csv) within " + IntegerToString(mins) + " min";
      return(true);
     }
   return(false);
  }

#endif

//+------------------------------------------------------------------+
//| MolidoEntry248.mqh - Expert 2.48 (all inputs default off).        |
//| 1) Minimum stop distance (x M15 ATR): widen SL, keep the R:R, and  |
//|    the lot is re-sized by the normal risk sizing (risk constant;   |
//|    skipped by the existing size checks when below min lot).        |
//| 2) ExpertTpRMult: TP = N x R of the final SL distance (test aid).  |
//| 3) M5 confirmation: after the signal, enter only once an M5 bar    |
//|    closes in the trade direction, within N M5 bars, else cancel.   |
//+------------------------------------------------------------------+
#ifndef MOLIDO_ENTRY248_MQH
#define MOLIDO_ENTRY248_MQH

void DemoEvaluateSymbol(const string raw_name);

bool Expert248Levels(const string symbol, const string side, const double entry, double &sl, double &tp, string &why)
  {
   if(!ExpertMinStopEnable && ExpertTpRMult <= 0.0)
      return(true);
   if(entry <= 0.0 || sl <= 0.0)
      return(true);
   bool buy = (side == "buy");
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double d = MathAbs(entry - sl);
   if(d <= 0.0)
      return(true);
   if(ExpertMinStopEnable)
     {
      double atr = DemoAtr(symbol, PERIOD_M15, 14);
      double min_d = (ExpertMinStopAtrMult > 0.0 ? ExpertMinStopAtrMult : 1.0) * atr;
      if(atr > 0.0 && d < min_d)
        {
         double rr = (tp > 0.0 ? MathAbs(tp - entry) / d : 0.0);
         d = min_d;
         sl = NormalizeDouble(buy ? entry - d : entry + d, digits);
         if(rr > 0.0)
            tp = NormalizeDouble(buy ? entry + rr * d : entry - rr * d, digits);
         d = MathAbs(entry - sl);
        }
     }
   if(ExpertTpRMult > 0.0)
     {
      double want = ExpertTpRMult * d;
      tp = NormalizeDouble(buy ? entry + want : entry - want, digits);
      if(point > 0.0 && MathAbs(tp - entry) < want - 1e-9)   // rounding must not fall under N R
         tp = NormalizeDouble(buy ? tp + point : tp - point, digits);
     }
   if(sl <= 0.0 || tp <= 0.0)
     { why = "2.48 levels invalid"; return(false); }
   return(true);
  }

string   g_248_sym[16];
string   g_248_side[16];
datetime g_248_m5[16];
datetime g_248_m15[16];
datetime g_248_chk[16];
string   g_248_go = "";

int Expert248Slot(const string symbol, const bool create)
  {
   int free_i = -1;
   for(int i = 0; i < 16; i++)
     {
      if(g_248_sym[i] == symbol)
         return(i);
      if(g_248_sym[i] == "" && free_i < 0)
         free_i = i;
     }
   if(create && free_i >= 0)
     {
      g_248_sym[free_i] = symbol;
      return(free_i);
     }
   return(-1);
  }

void Expert248Clear(const int s)
  {
   if(s < 0)
      return;
   g_248_sym[s] = "";
   g_248_side[s] = "";
   g_248_m5[s] = 0;
   g_248_m15[s] = 0;
   g_248_chk[s] = 0;
  }

//--- Gate: true = enter now (confirmed rerun); false = pending / cannot confirm.
bool Expert248M5Gate(const string symbol, const string side, string &why)
  {
   string key = symbol + "|" + side;
   if(g_248_go == key)
     {
      g_248_go = "";
      return(true);
     }
   datetime m5 = iTime(symbol, PERIOD_M5, 0);
   datetime m15 = iTime(symbol, PERIOD_M15, 0);
   int s = Expert248Slot(symbol, true);
   if(m5 <= 0 || s < 0)
     {
      why = "M5 confirm: data/slot unavailable";
      return(false);
     }
   g_248_side[s] = side;
   g_248_m5[s] = m5;
   g_248_m15[s] = m15;
   g_248_chk[s] = m5;
   why = "M5 confirm: waiting for an M5 close in trade direction";
   return(false);
  }

void Expert248M5Tick()
  {
   if(!ExpertM5ConfirmEnable)
      return;
   int maxbars = (ExpertM5ConfirmBars > 0 ? ExpertM5ConfirmBars : 2);
   for(int s = 0; s < 16; s++)
     {
      if(g_248_sym[s] == "" || g_248_side[s] == "")
         continue;
      string sym = g_248_sym[s];
      datetime m5now = iTime(sym, PERIOD_M5, 0);
      if(m5now <= 0 || m5now <= g_248_chk[s])
         continue;
      g_248_chk[s] = m5now;
      if(iTime(sym, PERIOD_M15, 0) != g_248_m15[s])
        {
         Expert248Clear(s);   // a new M15 bar: the normal scan re-evaluates
         continue;
        }
      int k = (int)((m5now - g_248_m5[s]) / 300);
      double o = iOpen(sym, PERIOD_M5, 1);
      double c = iClose(sym, PERIOD_M5, 1);
      string side = g_248_side[s];
      bool ok = (side == "buy" ? c > o : c < o);
      if(ok)
        {
         g_248_go = sym + "|" + side;
         Expert248Clear(s);
         DemoEvaluateSymbol(sym);
         g_248_go = "";
        }
      else if(k >= maxbars)
         Expert248Clear(s);   // not confirmed in time: cancel
     }
  }

#endif

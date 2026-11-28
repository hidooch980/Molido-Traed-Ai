//+------------------------------------------------------------------+
//| MolidoAgents.mqh - Expert 2.44 lightweight agent ports.           |
//| RK01 RK02 RK03 RK05 AI01 TA04 SC05 RT06, each behind its own      |
//| input, all default OFF. Agents can only tighten or block: they    |
//| never raise risk, never widen prop limits. Missing data = BLOCK.  |
//| Included only when MOLIDO_EXPERT_UI is defined.                   |
//+------------------------------------------------------------------+
#ifndef MOLIDO_AGENTS_MQH
#define MOLIDO_AGENTS_MQH

bool   DemoDailyPnlPct(double &pnl_pct);
bool   DemoLoadStartEquity(double &start);
double DemoAtr(const string symbol, const ENUM_TIMEFRAMES tf, const int period);
double DemoEma(const string symbol, const ENUM_TIMEFRAMES tf, const int period, const int shift);

bool Ag244AnyOn()
  {
   return(AgUseRK01 || AgUseRK02 || AgUseRK03 || AgUseRK05 ||
          AgUseAI01 || AgUseTA04 || AgUseSC05 || AgUseRT06);
  }

string Ag244Flags()
  {
   return(StringFormat("RK01=%s RK02=%s RK03=%s RK05=%s AI01=%s TA04=%s SC05=%s RT06=%s",
                       AgUseRK01 ? "on" : "off", AgUseRK02 ? "on" : "off",
                       AgUseRK03 ? "on" : "off", AgUseRK05 ? "on" : "off",
                       AgUseAI01 ? "on" : "off", AgUseTA04 ? "on" : "off",
                       AgUseSC05 ? "on" : "off", AgUseRT06 ? "on" : "off"));
  }

//--- Total drawdown from start equity (balance-based start file / FTMO initial).
bool Ag244TotalDdPct(double &dd)
  {
   dd = 0.0;
   double start = 0.0;
   if(!DemoLoadStartEquity(start) || start <= 0.0)
      return(false);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq <= 0.0)
      return(false);
   dd = 100.0 * (start - eq) / start;
   if(dd < 0.0)
      dd = 0.0;
   return(true);
  }

//--- Open risk of Molido positions as % of equity. A position without SL is
//--- unknown risk => false (caller blocks).
bool Ag244OpenRiskPct(double &pct)
  {
   pct = 0.0;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq <= 0.0)
      return(false);
   double money = 0.0;
   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !PositionSelectByTicket(t))
         return(false);
      if(!IsMolidoMagic((long)PositionGetInteger(POSITION_MAGIC)))
         continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(sl <= 0.0)
         return(false);
      bool buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double dist = buy ? (open - sl) : (sl - open);
      if(dist <= 0.0)
         continue; // stop at/beyond break-even: no remaining risk
      double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
      double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
      if(ts <= 0.0 || tv <= 0.0)
         return(false);
      money += dist / ts * tv * vol;
     }
   pct = 100.0 * money / eq;
   return(true);
  }

//--- RK01 chief risk guard: daily loss stop, total DD stop, max open risk.
bool Ag244RK01(string &why)
  {
   double day = 0.0, dd = 0.0, open = 0.0;
   if(!DemoDailyPnlPct(day))
     { why = "RK01: daily P&L unavailable"; return(false); }
   if(-day >= AgRK01DailyStopPct)
     { why = "RK01: daily loss " + DoubleToString(-day, 2) + "% >= " + DoubleToString(AgRK01DailyStopPct, 2) + "%"; return(false); }
   if(!Ag244TotalDdPct(dd))
     { why = "RK01: start equity unavailable"; return(false); }
   if(dd >= AgRK01MaxDdPct)
     { why = "RK01: total DD " + DoubleToString(dd, 2) + "% >= " + DoubleToString(AgRK01MaxDdPct, 2) + "%"; return(false); }
   if(!Ag244OpenRiskPct(open))
     { why = "RK01: open risk unknown (missing SL or tick value)"; return(false); }
   if(open >= AgRK01MaxOpenRiskPct)
     { why = "RK01: open risk " + DoubleToString(open, 2) + "% >= " + DoubleToString(AgRK01MaxOpenRiskPct, 2) + "%"; return(false); }
   return(true);
  }

//--- RK05 FTMO monitor: 5% daily / 10% max with buffer. Day boundary is the
//--- 2.43 DemoDayStart (CET on FTMO profile). Monitor only, limits unchanged.
bool Ag244RK05(string &why)
  {
   double buf = AgRK05BufferFrac;
   if(buf <= 0.0 || buf > 1.0)
      buf = 0.8;
   double day = 0.0, dd = 0.0;
   if(!DemoDailyPnlPct(day))
     { why = "RK05: daily P&L unavailable"; return(false); }
   if(-day >= 5.0 * buf)
     { why = "RK05: daily loss " + DoubleToString(-day, 2) + "% at FTMO buffer " + DoubleToString(5.0 * buf, 2) + "%"; return(false); }
   if(!Ag244TotalDdPct(dd))
     { why = "RK05: start equity unavailable"; return(false); }
   if(dd >= 10.0 * buf)
     { why = "RK05: max loss " + DoubleToString(dd, 2) + "% at FTMO buffer " + DoubleToString(10.0 * buf, 2) + "%"; return(false); }
   return(true);
  }

//--- ADX(14) main line at closed bar 1. <0 when missing.
double Ag244Adx(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   int h = iADX(symbol, tf, 14);
   if(h == INVALID_HANDLE)
      return(-1.0);
   double buf[];
   ArraySetAsSeries(buf, true);
   double v = -1.0;
   if(CopyBuffer(h, 0, 1, 1, buf) == 1 && buf[0] > 0.0 && buf[0] < 100.0)
      v = buf[0];
   IndicatorRelease(h);
   return(v);
  }

//--- AI01 regime: VOLATILE (ATR pct >= high) or RANGE (ADX < min) blocks.
bool Ag244AI01(const string symbol, string &why)
  {
   double pct = ExpertAtrPercentile(symbol, PERIOD_H1);
   double adx = Ag244Adx(symbol, PERIOD_H1);
   if(pct < 0.0 || adx < 0.0)
     { why = "AI01: regime data missing (ATR pct / ADX)"; return(false); }
   if(pct >= AgAI01VolatilePct)
     { why = "AI01: regime VOLATILE (H1 ATR pct " + DoubleToString(pct, 0) + ")"; return(false); }
   if(adx < AgAI01MinAdx)
     { why = "AI01: regime RANGE (H1 ADX " + DoubleToString(adx, 1) + ")"; return(false); }
   return(true);
  }

//--- TA04 trend: H4 EMA50/200 direction and H1 close on the same side of H1 EMA50.
bool Ag244TA04(const string symbol, const string side, string &why)
  {
   double f4 = DemoEma(symbol, PERIOD_H4, 50, 1);
   double s4 = DemoEma(symbol, PERIOD_H4, 200, 1);
   double e1 = DemoEma(symbol, PERIOD_H1, 50, 1);
   double c1 = iClose(symbol, PERIOD_H1, 1);
   if(f4 <= 0.0 || s4 <= 0.0 || e1 <= 0.0 || c1 <= 0.0)
     { why = "TA04: trend data missing"; return(false); }
   int dir = 0;
   if(f4 > s4 && c1 > e1) dir = 1;
   if(f4 < s4 && c1 < e1) dir = -1;
   if(dir == 0)
     { why = "TA04: no clear HTF trend"; return(false); }
   if((side == "buy" && dir < 0) || (side == "sell" && dir > 0))
     { why = "TA04: against HTF trend"; return(false); }
   return(true);
  }

//--- SC05 spread intelligence: WAIT when cost is large vs ATR or vs edge.
bool Ag244SC05(const string symbol, const double entry, const double tp,
               const double spread, string &why)
  {
   double atr = DemoAtr(symbol, PERIOD_M15, 14);
   double edge = MathAbs(tp - entry);
   if(spread <= 0.0 || atr <= 0.0 || tp <= 0.0 || edge <= 0.0)
     { why = "SC05: spread/ATR/edge missing"; return(false); }
   if(spread / atr > AgSC05MaxSpreadAtr)
     { why = "SC05: spread " + DoubleToString(100.0 * spread / atr, 0) + "% of ATR14 — WAIT"; return(false); }
   if(spread / edge > AgSC05MaxCostEdge)
     { why = "SC05: cost " + DoubleToString(100.0 * spread / edge, 0) + "% of edge — WAIT"; return(false); }
   return(true);
  }

bool Ag244CcyMatch(const string symbol, const string ccy)
  {
   if(StringLen(ccy) == 0)
      return(false);
   string u = ccy, sym = symbol;
   StringToUpper(u);
   StringToUpper(sym);
   if(StringFind(sym, u) >= 0)
      return(true);
   string b = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
   string p = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);
   StringToUpper(b);
   StringToUpper(p);
   if(u == b || u == p)
      return(true);
   if(StringFind(sym, "XAU") >= 0 || StringFind(sym, "XAG") >= 0)
      return(u == "USD" || u == "EUR" || u == "GBP" || u == "JPY");
   return(false);
  }

//--- RT06 catalyst news: high-impact blackout pre/post (server time, as the
//--- MQL5 calendar uses). Calendar error/unavailable => BLOCK (fail-closed).
bool Ag244RT06(const string symbol, string &why)
  {
   int pre = (AgRT06MinsBefore > 0 ? AgRT06MinsBefore : 30);
   int post = (AgRT06MinsAfter > 0 ? AgRT06MinsAfter : 15);
   if((bool)MQLInfoInteger(MQL_TESTER))
      return(!NewsCsvBlocked(symbol, ExpertGmtNow(), pre, post, 1, why)); // 2.45: tester reads the CSV
   datetime now = TimeTradeServer();
   if(now <= 0)
      now = TimeCurrent();
   MqlCalendarValue v[];
   ResetLastError();
   int got = CalendarValueHistory(v, now - post * 60, now + pre * 60, NULL, NULL);
   int err = GetLastError();
   if(got < 0 || (got == 0 && err != 0))
     { why = "RT06: calendar unavailable (err " + IntegerToString(err) + ") — BLOCK"; return(false); }
   for(int i = 0; i < got; i++)
     {
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id, ev))
        { why = "RT06: calendar event lookup failed — BLOCK"; return(false); }
      if(ev.importance < CALENDAR_IMPORTANCE_HIGH)
         continue;
      MqlCalendarCountry co;
      if(!CalendarCountryById(ev.country_id, co))
        { why = "RT06: calendar country lookup failed — BLOCK"; return(false); }
      if(!Ag244CcyMatch(symbol, co.currency))
         continue;
      why = "RT06: high-impact " + co.currency + " " + ev.name + " within -" +
            IntegerToString(pre) + "/+" + IntegerToString(post) + " min";
      return(false);
     }
   return(true);
  }

//--- RK02 dynamic SL/TP: SL distance clamped to [min,max] x ATR14(M15),
//--- TP = RR x SL. Sizing runs after, so a wider stop means fewer lots.
bool Ag244RK02(const string symbol, const string side, const double entry,
               double &sl, double &tp, string &why)
  {
   if(!AgUseRK02)
      return(true);
   double atr = DemoAtr(symbol, PERIOD_M15, 14);
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(atr <= 0.0 || entry <= 0.0 || sl <= 0.0)
     { why = "RK02: ATR/entry/SL missing"; return(false); }
   double lo = (AgRK02MinAtr > 0.0 ? AgRK02MinAtr : 1.0);
   double hi = (AgRK02MaxAtr > lo ? AgRK02MaxAtr : 3.0);
   double rr = (AgRK02RR > 0.5 ? AgRK02RR : 2.0);
   double d = MathAbs(entry - sl);
   d = MathMax(d, lo * atr);
   d = MathMin(d, hi * atr);
   bool buy = (side == "buy");
   sl = NormalizeDouble(buy ? entry - d : entry + d, digits);
   tp = NormalizeDouble(buy ? entry + rr * d : entry - rr * d, digits);
   if(sl <= 0.0 || tp <= 0.0)
     { why = "RK02: invalid levels"; return(false); }
   return(true);
  }

//--- RK03 sizing: lots from equity x risk% / SL money per lot. Returns the
//--- lower of this and the already-capped lots; 0 when data missing.
double Ag244RK03(const string symbol, const double lots, const double sl_dist)
  {
   if(!AgUseRK03)
      return(lots);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double ts = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   double minl = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   if(eq <= 0.0 || ts <= 0.0 || tv <= 0.0 || step <= 0.0 || minl <= 0.0 || sl_dist <= 0.0)
      return(0.0);
   double risk = MathMin(AgRK03RiskPct, 0.5); // never above the 0.5% hard cap
   if(risk <= 0.0)
      return(0.0);
   double per_lot = sl_dist / ts * tv;
   if(per_lot <= 0.0)
      return(0.0);
   double raw = eq * risk / 100.0 / per_lot;
   double l = MathFloor(raw / step + 1e-12) * step;
   if(l + 1e-12 < minl)
      return(0.0);
   return(MathMin(lots, l));
  }

//--- Entry gate for the six blocking agents. Order: account risk first.
bool Ag244Gate(const string symbol, const string side, const double entry,
               const double tp, const double spread, string &why)
  {
   why = "";
   if(AgUseRK01 && !Ag244RK01(why)) return(false);
   if(AgUseRK05 && !Ag244RK05(why)) return(false);
   if(AgUseRT06 && !Ag244RT06(symbol, why)) return(false);
   if(AgUseAI01 && !Ag244AI01(symbol, why)) return(false);
   if(AgUseTA04 && !Ag244TA04(symbol, side, why)) return(false);
   if(AgUseSC05 && !Ag244SC05(symbol, entry, tp, spread, why)) return(false);
   return(true);
  }

#endif

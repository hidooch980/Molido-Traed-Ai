//+------------------------------------------------------------------+
//| MolidoRegimeExit.mqh - Expert 2.47 (all inputs default off).      |
//| 1) Regime detection on H1: TREND / RANGE / VOLATILE. Only blocks  |
//|    entries or reduces risk, never raises either.                  |
//| 2) Smart exit manager: partial close + breakeven at 1R, ATR trail |
//|    on the rest, optional close before high-impact news / Friday   |
//|    close. Respects stops/freeze level, min lot and volume step.   |
//+------------------------------------------------------------------+
#ifndef MOLIDO_REGIME_EXIT_MQH
#define MOLIDO_REGIME_EXIT_MQH

bool SmartAmendSl(const string symbol, const ulong ticket, const double new_sl, const double tp);
bool ExpertCurrencyMatch(const string symbol, const string currency);

string Expert247RegimeName(const string symbol, double &adx, double &pct, int &dir)
  {
   pct = ExpertAtrPercentile(symbol, PERIOD_H1);
   adx = Ag244Adx(symbol, PERIOD_H1);
   double f = DemoEma(symbol, PERIOD_H1, 50, 1);
   double s = DemoEma(symbol, PERIOD_H1, 200, 1);
   double c = iClose(symbol, PERIOD_H1, 1);
   dir = 0;
   if(f > 0.0 && s > 0.0 && c > 0.0)
     {
      if(f > s && c > f)
         dir = 1;
      else if(f < s && c < f)
         dir = -1;
     }
   if(pct >= ExpertRegimeVolPct && pct >= 0.0)
      return("VOLATILE");
   if(adx < 0.0)
      return("UNKNOWN");
   if(adx >= ExpertRegimeAdxTrend && dir != 0)
      return("TREND");
   if(adx < ExpertRegimeAdxRange)
      return("RANGE");
   return("NEUTRAL");
  }

//--- Returns a size factor in [0,1]. 0 = block (why filled). Fail-open when data is missing.
double Expert247RegimeFactor(const string symbol, const string side, string &why)
  {
   if(!ExpertRegimeEnable)
      return(1.0);
   double adx = -1.0, pct = -1.0;
   int dir = 0;
   string reg = Expert247RegimeName(symbol, adx, pct, dir);
   if(reg == "VOLATILE")
     {
      if(ExpertRegimeVolMode == REGIME_VOL_BLOCK)
        {
         why = "regime VOLATILE (H1 ATR pct " + DoubleToString(pct, 0) + "): entry blocked";
         return(0.0);
        }
      double f = ExpertRegimeVolFactor;
      if(f > 1.0)
         f = 1.0;
      if(f <= 0.0)
        {
         why = "regime VOLATILE (H1 ATR pct " + DoubleToString(pct, 0) + "): entry blocked";
         return(0.0);
        }
      why = "regime VOLATILE x" + DoubleToString(f, 2);
      return(f);
     }
   if(reg == "RANGE" && ExpertRegimeBlockTrendInRange && dir != 0)
     {
      bool want_buy = (side == "buy");
      if((want_buy && dir > 0) || (!want_buy && dir < 0))
        {
         why = "regime RANGE (H1 ADX " + DoubleToString(adx, 1) + "): trend-following entry blocked";
         return(0.0);
        }
     }
   return(1.0);
  }

//--- Is a high-impact event for this symbol due within the next `mins` minutes? Fail-safe: false when no data.
bool Expert247NewsSoon(const string symbol, const int mins, string &why)
  {
   if(mins <= 0)
      return(false);
   if((bool)MQLInfoInteger(MQL_TESTER))
      return(NewsCsvSoon(symbol, ExpertGmtNow(), mins, why));
   datetime now = TimeGMT();
   MqlCalendarValue values[];
   int got = CalendarValueHistory(values, now, now + mins * 60, NULL, NULL);
   for(int i = 0; i < got; i++)
     {
      MqlCalendarEvent ev;
      if(!CalendarEventById(values[i].event_id, ev) || ev.importance < CALENDAR_IMPORTANCE_HIGH)
         continue;
      MqlCalendarCountry co;
      string cur = "";
      if(CalendarCountryById(ev.country_id, co))
         cur = co.currency;
      if(!ExpertCurrencyMatch(symbol, cur))
         continue;
      why = "high-impact " + cur + " news within " + IntegerToString(mins) + " min";
      return(true);
     }
   return(false);
  }

bool Expert247FridayClose()
  {
   if(!ExpertSExitFridayClose)
      return(false);
   MqlDateTime g;
   TimeToStruct(ExpertGmtNow(), g);
   if(g.day_of_week != 5)
      return(false);
   int mins_now = g.hour * 60 + g.min;
   int mins_close = ExpertSExitFridayHourGMT * 60 - (ExpertSExitFridayMins > 0 ? ExpertSExitFridayMins : 30);
   return(mins_now >= mins_close);
  }

bool Expert247ClosePart(const string symbol, const ulong ticket, const bool is_buy, const double volume,
                        const string comment)
  {
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0 || volume <= 0.0)
      return(false);
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = symbol;
   req.volume       = volume;
   req.position     = ticket;
   req.deviation    = MaxSlippagePts;
   req.magic        = DEMO_SCALPER_MAGIC;
   req.comment      = comment;
   req.type_filling = MolidoFilling(symbol);
   req.type         = (is_buy ? ORDER_TYPE_SELL : ORDER_TYPE_BUY);
   req.price        = (is_buy ? bid : ask);
   if(!OrderSend(req, res))
      return(false);
   return(res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
  }

void Expert247ManageExits()
  {
   if(!ExpertSmartExitEnable)
      return;
   if(!DemoAccountOk())
      return;
   if(!(bool)MQLInfoInteger(MQL_TESTER))
     {
      static uint last_ms = 0;
      uint tnow = GetTickCount();
      if(last_ms != 0 && (tnow - last_ms) < 400)
         return;
      last_ms = tnow;
     }
   bool friday = Expert247FridayClose();
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket))
         continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != DEMO_SCALPER_MAGIC)
         continue;
      string symbol = PositionGetString(POSITION_SYMBOL);
      bool is_buy = ((long)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(open <= 0.0 || bid <= 0.0 || ask <= 0.0 || point <= 0.0)
         continue;
      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      int stops  = (int)SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      int freeze = (int)SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);
      double min_dist = (stops > freeze ? stops : freeze) * point;
      double price = (is_buy ? bid : ask);
      bool in_freeze = ExpertPriceInsideFreeze(is_buy, bid, ask, sl, tp, freeze * point);

      //--- 1) scheduled flatten: before high-impact news / before the Friday close
      string nwhy = "";
      if(!in_freeze && (friday || (ExpertSExitNewsClose && Expert247NewsSoon(symbol, ExpertSExitNewsMins, nwhy))))
        {
         if(Expert247ClosePart(symbol, ticket, is_buy, vol, friday ? "molido-247-friday" : "molido-247-news"))
            Print("MolidoExpert 2.47: closed ", symbol, " ticket ", ticket, " before ",
                  (friday ? "Friday close" : nwhy));
         continue;
        }

      //--- initial risk R0 (stored once, so it survives the SL move to breakeven)
      string gk = "M247R" + IntegerToString((long)ticket);
      double r0 = 0.0;
      if(GlobalVariableCheck(gk))
         r0 = GlobalVariableGet(gk);
      else
        {
         if(is_buy && sl > 0.0 && sl < open)
            r0 = open - sl;
         else if(!is_buy && sl > 0.0 && sl > open)
            r0 = sl - open;
         else if(tp > 0.0 && ExpertMinTpR > 0.0)
            r0 = MathAbs(tp - open) / ExpertMinTpR;
         if(r0 > 0.0)
            GlobalVariableSet(gk, r0);
        }
      if(r0 <= 0.0)
         continue;
      double profit = (is_buy ? bid - open : open - ask);
      double r_now = profit / r0;
      double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      double minv = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double part_r = (ExpertSExitPartialR > 0.0 ? ExpertSExitPartialR : 1.0);

      //--- 2) partial close at part_r (state: 0 none, 1 done, 2 skipped/impossible, attempts in M247A)
      string pk = "M247P" + IntegerToString((long)ticket);
      double pstate = (GlobalVariableCheck(pk) ? GlobalVariableGet(pk) : 0.0);
      bool part_enabled = (ExpertSExitPartialPct > 0.0 && ExpertSExitPartialPct < 100.0);
      if(pstate == 0.0 && r_now >= part_r)
        {
         if(!part_enabled)
           {
            pstate = 2.0;
            GlobalVariableSet(pk, pstate);
           }
         else if(step > 0.0 && minv > 0.0)
           {
            double cv = MathFloor((vol * ExpertSExitPartialPct / 100.0) / step + 1e-9) * step;
            cv = NormalizeDouble(cv, 8);
            if(cv < minv || (vol - cv) < minv - 1e-9)
              {
               pstate = 2.0;   // volume constraints make a partial impossible; keep full size
               GlobalVariableSet(pk, pstate);
              }
            else if(!in_freeze)
              {
               string ak = "M247A" + IntegerToString((long)ticket);
               double att = (GlobalVariableCheck(ak) ? GlobalVariableGet(ak) : 0.0);
               if(att < 3.0)
                 {
                  GlobalVariableSet(ak, att + 1.0);
                  if(Expert247ClosePart(symbol, ticket, is_buy, cv, "molido-247-partial"))
                    {
                     pstate = 1.0;
                     GlobalVariableSet(pk, pstate);
                     Print("MolidoExpert 2.47: partial ", DoubleToString(cv, 2), " of ", DoubleToString(vol, 2),
                           " on ", symbol, " ticket ", ticket, " at R=", DoubleToString(r_now, 2));
                     if(!PositionSelectByTicket(ticket))
                        continue;
                     vol = PositionGetDouble(POSITION_VOLUME);
                     sl  = PositionGetDouble(POSITION_SL);
                    }
                 }
               else
                 {
                  pstate = 2.0;
                  GlobalVariableSet(pk, pstate);
                 }
              }
           }
        }

      //--- 3) breakeven (after the partial, or at part_r when no partial) + 4) ATR trail on the rest
      if(pstate == 0.0 || r_now < part_r)
         continue;
      double new_sl = sl;
      if(is_buy)
        {
         if(new_sl <= 0.0 || open > new_sl)
            new_sl = open;
        }
      else
        {
         if(new_sl <= 0.0 || open < new_sl)
            new_sl = open;
        }
      if(ExpertSExitTrailAtrMult > 0.0)
        {
         double atr = DemoAtr(symbol, PERIOD_M15, 14);
         if(atr > 0.0)
           {
            double trail = (is_buy ? bid - ExpertSExitTrailAtrMult * atr : ask + ExpertSExitTrailAtrMult * atr);
            if(is_buy && trail > new_sl)
               new_sl = trail;
            if(!is_buy && (new_sl <= 0.0 || trail < new_sl))
               new_sl = trail;
           }
        }
      if(is_buy)
        {
         if(price - new_sl < min_dist)
            new_sl = price - min_dist;
         if(new_sl <= sl + point * 0.4)
            continue;
         if(tp > 0.0 && new_sl >= tp - point)
            continue;
        }
      else
        {
         if(new_sl - price < min_dist)
            new_sl = price + min_dist;
         if(sl > 0.0 && new_sl >= sl - point * 0.4)
            continue;
         if(tp > 0.0 && new_sl <= tp + point)
            continue;
        }
      new_sl = NormalizeDouble(new_sl, digits);
      if(new_sl <= 0.0 || MathAbs(new_sl - sl) < point)
         continue;
      if((is_buy && new_sl >= price) || (!is_buy && new_sl <= price))
         continue;
      if(in_freeze)
         continue;
      if(SmartAmendSl(symbol, ticket, new_sl, tp))
         Print("MolidoExpert 2.47: SL ", symbol, " ticket ", ticket, " R=", DoubleToString(r_now, 2),
               " -> ", DoubleToString(new_sl, digits));
     }
  }

#endif

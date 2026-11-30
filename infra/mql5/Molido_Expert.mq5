//+------------------------------------------------------------------+
//| Molido_Expert.mq5 - Molido Expert – AI Trading Power v2.31       |
//| Upgrade of Molido_Master: same safety, auto-detect, real block.  |
//+------------------------------------------------------------------+
#property copyright   "MolidoTrade AI"
#property version     "2.50"
#property description "Molido Expert – AI Trading Power. Demo only; real accounts blocked."
#define MOLIDO_EXPERT_UI
#define MOLIDO_EA_NAME          "Molido_Expert"
#define MOLIDO_MAGIC            685409
#define MOLIDO_DEFAULT_PROFILE  PROFILE_AUTO
#define MOLIDO_DEFAULT_STRATEGY STRAT_AUTO
#define MOLIDO_DEFAULT_AUTO     true
#define MOLIDO_DEFAULT_NEWS     NEWS_AVOID
#define MOLIDO_DEFAULT_TOPN     5
#define MOLIDO_USE_SCALPER      true
#define MOLIDO_USE_NEWS         false
#define MOLIDO_USE_TREND        true
#define MOLIDO_USE_AUTO         true
#define MOLIDO_DEFAULT_REHEARSAL true
#define MOLIDO_USE_FIBO         false
#define MOLIDO_REAL_SUPPORTED   false
#define MOLIDO_EA_VERSION       "2.50"
//--- Expert 2.30 safety (demo). These only tighten shared Risk Brain caps.
input group "Expert 2.30 safety"
input double ExpertMetalRiskPct         = 0.15;  // XAU/XAG risk % (never above the 0.5% hard cap)
input bool   ExpertBlockMetalsInLondon  = false; // block new metal entries in London (2.40: off, IS+OOS positive config)
input int    ExpertMetalLondonOpenGMT   = 7;
input int    ExpertMetalLondonCloseGMT  = 16;
input double ExpertMaxLossPct           = 0.25;  // per-trade loss cap, % of balance
input double ExpertMaxLossUsd           = 300.0; // per-trade loss cap, USD
input double ExpertMaxLots              = 0.50;  // overall Expert lot ceiling
input double ExpertMaxLotsMetal         = 0.20;
input double ExpertMaxLotsIndex         = 0.50;
input double ExpertMaxLotsFx            = 0.50;
input bool   ExpertUsePartialTP         = false; // default off: take full TP
input bool   ExpertUseTrailing          = false;
input bool   ExpertUseBreakEven         = false;
input double ExpertMinTpR               = 1.5;   // require TP >= this R
input bool   ExpertSingleInstance       = true;  // one Molido_Expert per account
input group "Expert 2.30 quality"
input bool   ExpertUseTrendFilter       = false; // only with H1/H4 EMA trend (2.40: off, IS+OOS positive config)
input int    ExpertTrendFastEma         = 50;
input int    ExpertTrendSlowEma         = 200;
input bool   ExpertTrendRequireBoth     = true;  // H1 and H4 must agree
input bool   ExpertUseSpreadFilter      = true;
input double ExpertMaxSpreadAtrFrac     = 0.10;  // block if spread > this fraction of ATR
input int    ExpertMaxSpreadPts         = 0;     // 0 = off; extra cap in points
input bool   ExpertUseAtrFilter         = true;
input double ExpertAtrMinMult           = 0.50;  // skip if ATR < this * average ATR
input double ExpertAtrMaxMult           = 2.00;  // skip if ATR > this * average ATR
input int    ExpertAtrAvgBars           = 50;
input bool   ExpertUseNewsFilter        = false; // off by default: calendar feed is often empty
input int    ExpertNewsMinsBefore       = 30;
input int    ExpertNewsMinsAfter        = 30;
input bool   ExpertUseBeAtR             = true;  // move SL to break-even at +1R
input double ExpertBreakEvenR           = 1.0;
input bool   ExpertUseAtrTrail          = true;  // modest ATR trail after +1.5R; TP stays
input double ExpertTrailStartR          = 1.5;
input double ExpertTrailAtrMult         = 1.0;
input int    ExpertSafeModeCooldownHours= 24;    // also clear this many hours after a stop
input group "Expert 2.30 V2 confirmation (optional, default off)"
input bool   InpUseSP2LFilter           = false; // confirm with SP2L structure (closed bars)
input bool   InpUseFVGFilter            = false; // confirm with unmitigated FVG reaction
input group "Expert 2.31 backtest fixes (additive)"
input bool   ExpertTesterClockFix       = true;  // Strategy Tester only: derive GMT from server time (live unchanged)
input int    ExpertTesterGmtOffset      = 2;     // tester: broker server offset from GMT in winter
input int    ExpertTesterDstMode        = 1;     // tester: 0 none, 1 US DST (+1h), 2 EU DST (+1h)
input int    InpSP2LGapMode             = 0;     // 0 strict open gap (2.30), 1 three-bar micro gap
input group "Expert 2.42 upgrades (default off)"
input bool   ExpertUseSmartExits        = false; // BE at +1R, then ATR trailing
input bool   ExpertUseVolRisk           = false; // scale lot down in high ATR percentile; never above current cap
input double ExpertVolRiskLowPct        = 20.0;  // ATR% at/below this → full size
input double ExpertVolRiskHighPct       = 80.0;  // ATR% at/above this → min factor
input double ExpertVolRiskMinFactor     = 0.25;  // floor size factor in high vol
input bool   ExpertUseSmcH1Trend        = false; // SMC entries need H1 EMA50/200 agreement
enum ENUM_EXPERT_DAY_TZ
  {
   EXPERT_DAY_TZ_AUTO   = 0, // CET for FTMO profile, server otherwise
   EXPERT_DAY_TZ_SERVER = 1,
   EXPERT_DAY_TZ_GMT    = 2,
   EXPERT_DAY_TZ_CET    = 3
  };
enum ENUM_EXPERT_WEEKEND_CLOCK
  {
   EXPERT_WEEKEND_CLOCK_GMT    = 0,
   EXPERT_WEEKEND_CLOCK_SERVER = 1
  };
input group "Expert 2.43 safety (on by default)"
input ENUM_EXPERT_DAY_TZ ExpertDayResetTz = EXPERT_DAY_TZ_AUTO; // daily-loss / report day boundary
input group "Expert 2.43 news / weekend (default off)"
input bool   ExpertNewsFailClosed         = false; // when news filter is on, empty calendar blocks
input bool   ExpertNewsMetalsUsdEurGbpJpy = false; // metals also match EUR/GBP/JPY (USD already does)
input bool   ExpertUseWeekendCutoff       = false; // off = current GMT Fri 21 / Sun 22
input ENUM_EXPERT_WEEKEND_CLOCK ExpertWeekendClock = EXPERT_WEEKEND_CLOCK_GMT;
input int    ExpertWeekendFridayHour      = 21;    // flatten from this hour on Friday
input bool   ExpertUseRolloverBlackout    = false; // optional daily rollover entry blackout
input int    ExpertRolloverHourGMT        = 21;
input int    ExpertRolloverMinsBefore     = 15;
input int    ExpertRolloverMinsAfter      = 15;
enum ENUM_EXPERT_ELOCK_MODE
  {
   ELOCK_END_OF_DAY = 0,   // until end of day (broker/daily-TZ day)
   ELOCK_MINUTES    = 1    // for N minutes
  };
enum ENUM_EXPERT_REGIME_VOL
  {
   REGIME_VOL_HALF  = 0,   // VOLATILE regime: scale risk down (ExpertRegimeVolFactor)
   REGIME_VOL_BLOCK = 1    // VOLATILE regime: block entries
  };
input group "Expert 2.50 breakeven buffer (default off; backtest experiments)"
input int    ExpertBeBufferPoints       = 0;     // 0 = off; breakeven SL = entry +/- this many points (in profit direction)
input double ExpertBeBufferSpreadMult   = 0.0;   // 0 = off; also add this x current spread to the breakeven SL
input group "Expert 2.48 entry shaping (default off; backtest experiments)"
input bool   ExpertMinStopEnable        = false; // minimum SL distance, widened with R:R kept, lot re-sized by risk
input double ExpertMinStopAtrMult       = 1.0;   // min SL distance = this x M15 ATR(14)
input bool   ExpertM5ConfirmEnable      = false; // enter only after an M5 bar closes in the trade direction
input int    ExpertM5ConfirmBars        = 2;     // cancel if not confirmed within this many M5 bars
input double ExpertTpRMult              = 0.0;   // 0 = off; else TP = this x R of the final SL distance
input group "Expert 2.47 regime detection (default off; only blocks / reduces risk)"
input bool   ExpertRegimeEnable         = false; // classify H1: TREND / RANGE / VOLATILE
input ENUM_EXPERT_REGIME_VOL ExpertRegimeVolMode = REGIME_VOL_HALF;
input double ExpertRegimeVolFactor      = 0.5;   // risk factor in VOLATILE (<=1)
input double ExpertRegimeVolPct         = 90.0;  // VOLATILE: H1 ATR percentile >= this
input double ExpertRegimeAdxTrend       = 25.0;  // TREND: ADX >= this and EMA50/200 aligned
input double ExpertRegimeAdxRange       = 20.0;  // RANGE: ADX < this
input bool   ExpertRegimeBlockTrendInRange = false; // RANGE: block entries that follow the H1 EMA trend
input group "Expert 2.47 smart exit (default off)"
input bool   ExpertSmartExitEnable      = false; // partial + breakeven at 1R, ATR trail on the rest
input double ExpertSExitPartialPct      = 50.0;  // % of volume closed at ExpertSExitPartialR (0 = no partial)
input double ExpertSExitPartialR        = 1.0;
input double ExpertSExitTrailAtrMult    = 1.5;   // x M15 ATR(14) trail on the remainder (0 = no trail)
input bool   ExpertSExitNewsClose       = false; // close open positions before high-impact news
input int    ExpertSExitNewsMins        = 30;
input bool   ExpertSExitFridayClose     = false; // close open positions before the Friday close
input int    ExpertSExitFridayHourGMT   = 22;    // Friday market close (GMT hour)
input int    ExpertSExitFridayMins      = 30;    // minutes before that
input group "Expert 2.46 emergency lock and equity sizing (default off; can only block / shrink)"
input bool   ExpertELockEnable   = false;                // block new entries after consecutive losses
input int    ExpertELockLosses   = 3;                    // consecutive losing closed trades (this magic and symbol)
input ENUM_EXPERT_ELOCK_MODE ExpertELockMode = ELOCK_MINUTES; // lock length mode
input int    ExpertELockMinutes  = 60;                   // minutes (mode MINUTES)
input bool   ExpertEquitySizing  = false;                // risk-% lot base = min(balance, equity)
input group "Expert 2.45 tester news calendar (tester only; live unchanged)"
input string ExpertNewsCsvName          = "molido_news_hist.csv"; // Common\\Files, then MQL5\\Files
input bool   ExpertNewsCsvEmbedFallback = true;  // tester: use the compiled-in copy if the file is not found
input group "Expert 2.44 agents (each default off; tighten/block only)"
input bool   AgUseRK01             = false; // RK01 chief risk guard
input double AgRK01DailyStopPct    = 2.0;   // block new entries at this daily loss %
input double AgRK01MaxDdPct        = 6.0;   // block at this total drawdown % from start
input double AgRK01MaxOpenRiskPct  = 1.0;   // block when open SL risk >= this % equity
input bool   AgUseRK02             = false; // RK02 ATR SL/TP
input double AgRK02MinAtr          = 1.0;   // SL distance floor x ATR14 M15
input double AgRK02MaxAtr          = 3.0;   // SL distance cap x ATR14 M15
input double AgRK02RR              = 2.0;   // TP = RR x SL distance
input bool   AgUseRK03             = false; // RK03 sizing from SL distance
input double AgRK03RiskPct         = 0.25;  // equity risk %; result only lowers lots
input bool   AgUseRK05             = false; // RK05 FTMO 5%/10% monitor with buffer
input double AgRK05BufferFrac      = 0.80;  // block at 80% of each FTMO limit
input bool   AgUseAI01             = false; // AI01 regime filter
input double AgAI01VolatilePct     = 90.0;  // H1 ATR percentile => VOLATILE
input double AgAI01MinAdx          = 18.0;  // H1 ADX below => RANGE
input bool   AgUseTA04             = false; // TA04 HTF trend (H4 EMA50/200 + H1 EMA50)
input bool   AgUseSC05             = false; // SC05 spread intelligence
input double AgSC05MaxSpreadAtr    = 0.15;  // spread / ATR14 M15
input double AgSC05MaxCostEdge     = 0.10;  // spread / TP distance
input bool   AgUseRT06             = false; // RT06 news blackout (fail-closed)
input int    AgRT06MinsBefore      = 30;
input int    AgRT06MinsAfter       = 15;
//--- Dashboard size only. These do not change trading logic.
enum ENUM_DASH_UI_SIZE
  {
   DASH_UI_COMPACT = 0, // Compact corner panel (~28% width)
   DASH_UI_NORMAL  = 1, // Medium corner panel
   DASH_UI_FULL    = 2  // Full-frame layout (previous default)
  };
input group "Expert dashboard"
input ENUM_DASH_UI_SIZE DashboardUiSize = DASH_UI_COMPACT; // Compact / Normal / Full
input double            DashboardScale  = 1.60;            // Scale (0.40-1.60)
#include "MolidoRuntime.mqh"

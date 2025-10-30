//+------------------------------------------------------------------+
//|                                      Fi-EA_v109_Professional.mq5 |
//|                                         Copyright 2025, Dev.CNXs |
//|              v1.09 - Professional Trading Principles Edition     |
//|                                                                   |
//| Key Features:                                                     |
//| ✅ Multi-Timeframe Trend Filter (MTF)                            |
//| ✅ Market State Detection (Trend/Range/Volatile)                 |
//| ✅ Pullback Entry Only (No Breakout)                             |
//| ✅ Scale In/Out Position Management                              |
//| ✅ Time Filter (Best Trading Hours)                              |
//| ✅ Multiple Confirmation Signals                                  |
//| ✅ Dynamic Risk Management                                        |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Dev.CNXs"
#property link      "https://www.mql5.com"
#property version   "1.09"
#property strict
#include <Trade/Trade.mqh>
CTrade trade;

//+------------------------------------------------------------------+
//| Input Parameters                                                  |
//+------------------------------------------------------------------+
input group "=== Symbol & Timeframe ==="
input string   InpSymbol          = "";            // Symbol (ว่างไว้ = ใช้ Chart Symbol)
input ENUM_TIMEFRAMES InpTF       = PERIOD_H1;    // Entry Timeframe

input group "=== 📊 Multi-Timeframe Trend Filter ==="
input bool     UseMTFFilter       = true;          // ใช้ MTF Filter
input ENUM_TIMEFRAMES HigherTF    = PERIOD_H4;     // Higher Timeframe สำหรับดูเทรนด์หลัก
input bool     TradeWithHTFOnly   = true;          // เทรดตามทิศ HTF เท่านั้น

input group "=== 🎯 Market State Filter ==="
input bool     UseMarketStateFilter = true;        // ใช้ Market State Detection
input double   TrendingADX        = 25.0;          // ADX ≥ ค่านี้ = Trending Market
input double   RangingADX         = 20.0;          // ADX < ค่านี้ = Ranging Market
input double   VolatileATR        = 1.5;           // ATR Ratio ≥ ค่านี้ = Volatile Market
input bool     TradeInTrendOnly   = true;          // เทรดแค่ Trending Market เท่านั้น
input bool     SkipVolatileMarket = true;          // ข้าม Volatile Market

input group "=== ⏰ Time Filter ==="
input bool     UseTimeFilter      = true;          // ใช้ Time Filter
input int      StartHour          = 8;             // เริ่มเทรด (GMT+7)
input int      EndHour            = 22;            // หยุดเทรด (GMT+7)
input bool     SkipAsianSession   = true;          // ข้าม Asian Session (1:00-7:00 GMT+7)
input bool     AvoidNewsTime      = false;         // หลีกเลี่ยง News (ต้องตั้งเอง)

input group "=== 📈 Ichimoku Settings ==="
input int      Tenkan             = 9;
input int      Kijun              = 26;
input int      SenkouB            = 52;
input bool     UseIchiFilter      = true;

input group "=== 🎯 Entry Settings (Pullback Only) ==="
enum EntryMode { PULLBACK_ONLY=0, BREAKOUT=1 };
input EntryMode InpEntryMode      = PULLBACK_ONLY; // Entry Mode
input int      FractalLookback    = 20;
input double   PullbackFibLevel   = 50.0;          // Pullback ระดับ Fib (%) ที่ยอมรับ
input double   EntryBufferPts     = 30;            // Entry Buffer (points)

input group "=== 💰 Risk Management ==="
input double   RiskPercent        = 1.0;           // Risk % ต่อ Entry
input double   MinRiskReward      = 2.0;           // R:R ต่ำสุด (1:2)
input double   MaxRiskReward      = 4.0;           // R:R สูงสุด (1:4)
input int      MaxPositions       = 3;             // Positions สูงสุด
input double   MaxDailyLoss       = 3.0;           // Max Loss % ต่อวัน

input group "=== 📊 Scale In/Out Settings ==="
input bool     UseScaleIn         = false;         // ใช้ Scale In (แบ่งเข้า)
input bool     UseScaleOut        = true;          // ใช้ Scale Out (แบ่งออก)
input double   ScaleIn_Entry2_Distance = 100;     // ระยะห่าง Entry 2 (points)
input double   ScaleOut_TP1_Ratio = 30.0;         // TP1 = 30% @ R:R 1:1
input double   ScaleOut_TP2_Ratio = 40.0;         // TP2 = 40% @ R:R 1:2
input double   ScaleOut_TP3_Ratio = 30.0;         // TP3 = 30% @ R:R 1:3+

input group "=== 🛡️ Position Management ==="
input bool     UseBreakEven       = true;
input double   BE_TriggerPts      = 150;           // ลดจาก 200->150
input bool     UseTrailing        = true;
input double   TrailingStart      = 200;           // เริ่ม Trail
input double   TrailingStep       = 50;            // ระยะ Trail

input group "=== 🔧 Advanced Filters ==="
input bool     UseADXFilter       = true;
input int      ADXPeriod          = 14;
input double   MinADX             = 15.0;
input bool     UseATRFilter       = false;
input int      ATRPeriod          = 14;
input double   MinATRRatio        = 0.5;
input bool     UseCandleConfirm   = true;          // เช็คเทียนยืนยัน
input bool     UseVolumeFilter    = false;         // เช็ค Volume (future)
input double   MinStopDistance    = 50.0;          // ระยะ SL/TP ขั้นต่ำ (points) - แก้ปัญหา 4756

input group "=== 🔒 Hedge Protection ==="
input bool     UseHedgeProtection = false;         // ปิด Hedge (ไม่แนะนำ)
input double   HedgeLossThreshold = -300.0;
input double   HedgeCloseProfit   = 100.0;

input group "=== 🎨 Display ==="
input bool     ShowDebugInfo      = true;
input bool     ShowDashboard      = true;          // แสดง Dashboard บนกราฟ

input group "=== 🔢 Magic Number ==="
input int      Magic              = 889109;        // เปลี่ยนเป็น 889109 (v1.09)
int            HedgeMagicOffset   = 9000;

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+
int    hIchi_Entry, hIchi_HTF;
int    hFractal;
int    hADX_Entry, hADX_HTF;
int    hATR_Entry;
double pt, tickSize;
int    symDigits, stopLevelPts;
static int lastBuyBar = -1, lastSellBar = -1;
static double dailyStartBalance = 0;
static datetime dailyStartTime = 0;

// Market State
enum MARKET_STATE { STATE_TRENDING, STATE_RANGING, STATE_VOLATILE, STATE_UNKNOWN };
MARKET_STATE currentMarketState = STATE_UNKNOWN;

//+------------------------------------------------------------------+
//| Expert initialization                                             |
//+------------------------------------------------------------------+
int OnInit(){
  string sym = (InpSymbol=="" || InpSymbol=="") ? _Symbol : InpSymbol;
  pt = SymbolInfoDouble(sym, SYMBOL_POINT);
  symDigits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
  tickSize = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
  stopLevelPts = (int)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
  
  dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
  dailyStartTime = TimeCurrent();

  // Initialize Indicators
  hIchi_Entry = iIchimoku(sym, InpTF, Tenkan, Kijun, SenkouB);
  hIchi_HTF   = iIchimoku(sym, HigherTF, Tenkan, Kijun, SenkouB);
  hFractal    = iFractals(sym, InpTF);
  hADX_Entry  = iADX(sym, InpTF, ADXPeriod);
  hADX_HTF    = iADX(sym, HigherTF, ADXPeriod);
  hATR_Entry  = iATR(sym, InpTF, ATRPeriod);

  if(hIchi_Entry==INVALID_HANDLE || hIchi_HTF==INVALID_HANDLE || 
     hFractal==INVALID_HANDLE || hADX_Entry==INVALID_HANDLE || 
     hADX_HTF==INVALID_HANDLE || hATR_Entry==INVALID_HANDLE){
    Print("❌ Indicator initialization failed!");
    return INIT_FAILED;
  }

  Print("✅ Fi-EA v1.09 Professional Edition initialized");
  Print("📊 MTF Filter: ", (UseMTFFilter?"ON":"OFF"), " | HTF: ", EnumToString(HigherTF));
  Print("🎯 Market State Filter: ", (UseMarketStateFilter?"ON":"OFF"));
  Print("⏰ Time Filter: ", (UseTimeFilter?"ON":"OFF"));
  Print("📈 Entry Mode: ", (InpEntryMode==PULLBACK_ONLY?"PULLBACK ONLY":"BREAKOUT"));
  Print("💰 Min R:R: 1:", MinRiskReward, " | Max R:R: 1:", MaxRiskReward);
  
  return INIT_SUCCEEDED;
}

void OnDeinit(const int reason){
  if(hIchi_Entry!=INVALID_HANDLE) IndicatorRelease(hIchi_Entry);
  if(hIchi_HTF!=INVALID_HANDLE) IndicatorRelease(hIchi_HTF);
  if(hFractal!=INVALID_HANDLE) IndicatorRelease(hFractal);
  if(hADX_Entry!=INVALID_HANDLE) IndicatorRelease(hADX_Entry);
  if(hADX_HTF!=INVALID_HANDLE) IndicatorRelease(hADX_HTF);
  if(hATR_Entry!=INVALID_HANDLE) IndicatorRelease(hATR_Entry);
  Comment("");
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick(){
  string sym = (InpSymbol=="" || InpSymbol=="") ? _Symbol : InpSymbol;
  
  // Check indicators ready
  if(BarsCalculated(hIchi_Entry)<2 || BarsCalculated(hIchi_HTF)<2 ||
     BarsCalculated(hFractal)<2 || BarsCalculated(hADX_Entry)<2 ||
     BarsCalculated(hADX_HTF)<2 || BarsCalculated(hATR_Entry)<2) return;
  
  // Check new bar
  static datetime lastBarTime=0;
  datetime now = iTime(sym, InpTF, 0);
  bool newBar = (now != lastBarTime);
  if(newBar) lastBarTime = now;

  // Position Management (every tick)
  ManagePositions(sym);

  // Entry logic (only on new bar)
  if(!newBar) return;
  
  // === Daily Loss Check ===
  if(CheckDailyLoss()){
    if(ShowDebugInfo) Comment("🛑 Daily Loss Limit Reached! Stop trading for today.");
    return;
  }

  // === Time Filter ===
  if(UseTimeFilter && !IsGoodTimeToTrade()){
    if(ShowDebugInfo) Comment("⏰ Outside trading hours or bad session");
    return;
  }

  // === Position Limit ===
  int currentPositions = PositionsTotalByMagic(Magic);
  if(currentPositions >= MaxPositions){
    if(ShowDebugInfo) Comment("🔒 Max positions reached: ", currentPositions);
    return;
  }

  // === Market State Detection ===
  if(UseMarketStateFilter){
    currentMarketState = DetectMarketState(sym);
    if(TradeInTrendOnly && currentMarketState != STATE_TRENDING){
      if(ShowDebugInfo) Comment("⚠️ Market State: ", MarketStateToString(currentMarketState), " → SKIP");
      return;
    }
    if(SkipVolatileMarket && currentMarketState == STATE_VOLATILE){
      if(ShowDebugInfo) Comment("⚠️ VOLATILE Market → SKIP");
      return;
    }
  }

  // === Multi-Timeframe Filter ===
  int htfTrend = 0; // 0=none, 1=bull, -1=bear
  if(UseMTFFilter){
    htfTrend = GetHTFTrend(sym);
    if(htfTrend == 0){
      if(ShowDebugInfo) Comment("❌ HTF No Clear Trend → SKIP");
      return;
    }
  }

  // === Entry Timeframe Analysis ===
  double price = iClose(sym, InpTF, 1);
  bool bullish = false, bearish = false;
  
  // Ichimoku Filter
  if(UseIchiFilter){
    double buf_tenkan[1], buf_kijun[1], buf_senA[1], buf_senB[1];
    CopyBuffer(hIchi_Entry,0,1,1,buf_tenkan);
    CopyBuffer(hIchi_Entry,1,1,1,buf_kijun);
    CopyBuffer(hIchi_Entry,2,1,1,buf_senA);
    CopyBuffer(hIchi_Entry,3,1,1,buf_senB);
    
    double tenkan = buf_tenkan[0];
    double kijun  = buf_kijun[0];
    double senA   = buf_senA[0];
    double senB   = buf_senB[0];
    
    bullish = (price > senB && tenkan > kijun);
    bearish = (price < senA && tenkan < kijun);
  } else {
    bullish = true;
    bearish = true;
  }

  // MTF Alignment
  if(UseMTFFilter && TradeWithHTFOnly){
    if(htfTrend == 1) bearish = false; // HTF Bull → ห้าม SELL
    if(htfTrend == -1) bullish = false; // HTF Bear → ห้าม BUY
  }

  if(!bullish && !bearish){
    if(ShowDebugInfo) Comment("❌ No Entry Signal");
    return;
  }

  // === ADX Filter ===
  double adxValue = 0.0;
  if(UseADXFilter){
    double adxBuf[1];
    CopyBuffer(hADX_Entry, 0, 1, 1, adxBuf);
    adxValue = adxBuf[0];
    if(adxValue < MinADX){
      if(ShowDebugInfo) Comment("⚠️ ADX=", DoubleToString(adxValue,1), " < ", MinADX);
      return;
    }
  }

  // === ATR Filter ===
  double atrRatio = 0.0;
  if(UseATRFilter){
    double atrBuf[21];
    CopyBuffer(hATR_Entry, 0, 1, 21, atrBuf);
    double currentATR = atrBuf[0];
    double avgATR = 0.0;
    for(int i=1; i<=20; i++) avgATR += atrBuf[i];
    avgATR /= 20.0;
    atrRatio = (avgATR>0) ? (currentATR/avgATR) : 0.0;
    if(atrRatio < MinATRRatio){
      if(ShowDebugInfo) Comment("⚠️ ATR Ratio=", DoubleToString(atrRatio,2));
      return;
    }
  }

  // === Candle Confirmation ===
  if(UseCandleConfirm){
    double open1  = iOpen(sym, InpTF, 1);
    double close1 = iClose(sym, InpTF, 1);
    if(bullish && close1 <= open1) return;
    if(bearish && close1 >= open1) return;
  }

  // === Entry Logic ===
  double upFrac = FindLastFractal(sym, true);
  double dnFrac = FindLastFractal(sym, false);
  int barsTotal = iBars(sym, InpTF);

  // Show Debug Dashboard
  if(ShowDebugInfo && ShowDashboard){
    ShowTradingDashboard(sym, htfTrend, adxValue, atrRatio, bullish, bearish, upFrac, dnFrac);
  }

  // PULLBACK ONLY Mode
  if(InpEntryMode == PULLBACK_ONLY){
    // BUY Setup
    if(bullish && dnFrac>0){
      double fracUpBuf[1];
      CopyBuffer(hFractal, 0, 2, 1, fracUpBuf);
      if(fracUpBuf[0]>0 && fracUpBuf[0]!=EMPTY_VALUE){
        lastBuyBar = barsTotal - 2;
      }
      
      int waitBar = barsTotal - lastBuyBar;
      if(waitBar == 2){
        // Check Pullback completed
        if(price > dnFrac){
          ExecuteEntry(sym, ORDER_TYPE_BUY, price, dnFrac, upFrac);
        }
      }
    }

    // SELL Setup
    if(bearish && upFrac>0){
      double fracDnBuf[1];
      CopyBuffer(hFractal, 1, 2, 1, fracDnBuf);
      if(fracDnBuf[0]>0 && fracDnBuf[0]!=EMPTY_VALUE){
        lastSellBar = barsTotal - 2;
      }
      
      int waitBar = barsTotal - lastSellBar;
      if(waitBar == 2){
        if(price < upFrac){
          ExecuteEntry(sym, ORDER_TYPE_SELL, price, upFrac, dnFrac);
        }
      }
    }
  }
}

//+------------------------------------------------------------------+
//| Execute Entry with Scale In/Out                                   |
//+------------------------------------------------------------------+
void ExecuteEntry(string sym, ENUM_ORDER_TYPE type, double price, double nearFrac, double farFrac){
  double sl, tp;
  
  // Calculate SL
  if(type == ORDER_TYPE_BUY){
    sl = nearFrac - EntryBufferPts*pt;
  } else {
    sl = nearFrac + EntryBufferPts*pt;
  }
  
  // Calculate TP based on Risk:Reward
  double slDistance = MathAbs(price - sl);
  double tpDistance = slDistance * MinRiskReward;
  
  if(type == ORDER_TYPE_BUY){
    tp = price + tpDistance;
  } else {
    tp = price - tpDistance;
  }
  
  // Calculate lot size
  double lots = CalcLots(sym, sl, type==ORDER_TYPE_BUY);
  
  // Scale Out: แบ่ง lots ออกเป็น 3 ส่วน
  if(UseScaleOut){
    double lot1 = NormalizeLots(sym, lots * (ScaleOut_TP1_Ratio/100.0));
    double lot2 = NormalizeLots(sym, lots * (ScaleOut_TP2_Ratio/100.0));
    double lot3 = NormalizeLots(sym, lots * (ScaleOut_TP3_Ratio/100.0));
    
    // Entry 1: TP @ R:R 1:1
    double tp1 = (type==ORDER_TYPE_BUY) ? (price + slDistance*1.0) : (price - slDistance*1.0);
    OpenPosition(sym, type, lot1, sl, tp1, "ScaleOut-TP1");
    
    // Entry 2: TP @ R:R 1:2
    double tp2 = (type==ORDER_TYPE_BUY) ? (price + slDistance*2.0) : (price - slDistance*2.0);
    OpenPosition(sym, type, lot2, sl, tp2, "ScaleOut-TP2");
    
    // Entry 3: TP @ R:R 1:3
    double tp3 = (type==ORDER_TYPE_BUY) ? (price + slDistance*3.0) : (price - slDistance*3.0);
    OpenPosition(sym, type, lot3, sl, tp3, "ScaleOut-TP3");
    
  } else {
    // Standard Entry
    OpenPosition(sym, type, lots, sl, tp, "Standard");
  }
}

//+------------------------------------------------------------------+
//| Market State Detection                                            |
//+------------------------------------------------------------------+
MARKET_STATE DetectMarketState(string sym){
  double adxBuf[1], atrBuf[21];
  CopyBuffer(hADX_Entry, 0, 1, 1, adxBuf);
  CopyBuffer(hATR_Entry, 0, 1, 21, atrBuf);
  
  double adx = adxBuf[0];
  double currentATR = atrBuf[0];
  double avgATR = 0.0;
  for(int i=1; i<=20; i++) avgATR += atrBuf[i];
  avgATR /= 20.0;
  double atrRatio = (avgATR>0) ? (currentATR/avgATR) : 1.0;
  
  // Volatile Market
  if(atrRatio >= VolatileATR){
    return STATE_VOLATILE;
  }
  
  // Trending Market
  if(adx >= TrendingADX){
    return STATE_TRENDING;
  }
  
  // Ranging Market
  if(adx < RangingADX){
    return STATE_RANGING;
  }
  
  return STATE_UNKNOWN;
}

string MarketStateToString(MARKET_STATE state){
  switch(state){
    case STATE_TRENDING: return "TRENDING";
    case STATE_RANGING: return "RANGING";
    case STATE_VOLATILE: return "VOLATILE";
    default: return "UNKNOWN";
  }
}

//+------------------------------------------------------------------+
//| Get Higher Timeframe Trend                                        |
//+------------------------------------------------------------------+
int GetHTFTrend(string sym){
  double buf_tenkan[1], buf_kijun[1], buf_senA[1], buf_senB[1], adxBuf[1];
  CopyBuffer(hIchi_HTF, 0, 1, 1, buf_tenkan);
  CopyBuffer(hIchi_HTF, 1, 1, 1, buf_kijun);
  CopyBuffer(hIchi_HTF, 2, 1, 1, buf_senA);
  CopyBuffer(hIchi_HTF, 3, 1, 1, buf_senB);
  CopyBuffer(hADX_HTF, 0, 1, 1, adxBuf);
  
  double price = iClose(sym, HigherTF, 1);
  double tenkan = buf_tenkan[0];
  double kijun = buf_kijun[0];
  double senA = buf_senA[0];
  double senB = buf_senB[0];
  double adx = adxBuf[0];
  
  // Check ADX strength
  if(adx < TrendingADX) return 0; // No clear trend
  
  // Bullish HTF
  if(price > senB && tenkan > kijun) return 1;
  
  // Bearish HTF
  if(price < senA && tenkan < kijun) return -1;
  
  return 0;
}

//+------------------------------------------------------------------+
//| Time Filter                                                       |
//+------------------------------------------------------------------+
bool IsGoodTimeToTrade(){
  MqlDateTime dt;
  TimeToStruct(TimeCurrent(), dt);
  int hour = dt.hour;
  
  // Check trading hours
  if(hour < StartHour || hour >= EndHour) return false;
  
  // Skip Asian Session (1:00-7:00 GMT+7)
  if(SkipAsianSession && hour >= 1 && hour < 8) return false;
  
  return true;
}

//+------------------------------------------------------------------+
//| Daily Loss Check                                                  |
//+------------------------------------------------------------------+
bool CheckDailyLoss(){
  MqlDateTime dt_now, dt_start;
  TimeToStruct(TimeCurrent(), dt_now);
  TimeToStruct(dailyStartTime, dt_start);
  
  // Reset daily if new day
  if(dt_now.day != dt_start.day){
    dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    dailyStartTime = TimeCurrent();
    return false;
  }
  
  // Check daily loss
  double currentBalance = AccountInfoDouble(ACCOUNT_BALANCE);
  double dailyLoss = dailyStartBalance - currentBalance;
  double dailyLossPercent = (dailyLoss / dailyStartBalance) * 100.0;
  
  if(dailyLossPercent >= MaxDailyLoss){
    return true; // Stop trading
  }
  
  return false;
}

//+------------------------------------------------------------------+
//| Position Management                                               |
//+------------------------------------------------------------------+
void ManagePositions(string sym){
  for(int i=PositionsTotal()-1; i>=0; i--){
    ulong ticket = PositionGetTicket(i);
    if(!PositionSelectByTicket(ticket)) continue;
    
    string psym = PositionGetString(POSITION_SYMBOL);
    int mg = (int)PositionGetInteger(POSITION_MAGIC);
    if(psym != sym || mg != Magic) continue;
    
    long ptype = PositionGetInteger(POSITION_TYPE);
    double open = PositionGetDouble(POSITION_PRICE_OPEN);
    double sl = PositionGetDouble(POSITION_SL);
    double tp = PositionGetDouble(POSITION_TP);
    double price = (ptype==POSITION_TYPE_BUY) ? SymbolInfoDouble(sym,SYMBOL_BID) : SymbolInfoDouble(sym,SYMBOL_ASK);
    
    bool modified = false;
    
    // Break-even
    if(UseBreakEven){
      double profitPts = (ptype==POSITION_TYPE_BUY) ? (price-open)/pt : (open-price)/pt;
      if(profitPts >= BE_TriggerPts){
        if(ptype==POSITION_TYPE_BUY && (sl==0 || sl<open)){
          sl = open + 10*pt; // BE + 10 points
          modified = true;
        }
        if(ptype==POSITION_TYPE_SELL && (sl==0 || sl>open)){
          sl = open - 10*pt;
          modified = true;
        }
      }
    }
    
    // Trailing Stop
    if(UseTrailing){
      double profitPts = (ptype==POSITION_TYPE_BUY) ? (price-open)/pt : (open-price)/pt;
      if(profitPts >= TrailingStart){
        if(ptype==POSITION_TYPE_BUY){
          double newSL = price - TrailingStep*pt;
          if(newSL > sl){
            sl = newSL;
            modified = true;
          }
        } else {
          double newSL = price + TrailingStep*pt;
          if(sl==0 || newSL < sl){
            sl = newSL;
            modified = true;
          }
        }
      }
    }
    
    if(modified){
      EnsureValidStops(sym, (ptype==POSITION_TYPE_BUY)?ORDER_TYPE_BUY:ORDER_TYPE_SELL, sl, tp);
      trade.PositionModify(ticket, sl, tp);
    }
  }
}

//+------------------------------------------------------------------+
//| Trading Dashboard                                                 |
//+------------------------------------------------------------------+
void ShowTradingDashboard(string sym, int htfTrend, double adx, double atr, bool bull, bool bear, double upF, double dnF){
  string htfStr = (htfTrend==1) ? "BULL ⬆️" : ((htfTrend==-1) ? "BEAR ⬇️" : "NONE");
  string marketStr = MarketStateToString(currentMarketState);
  string signalStr = bull ? "BULLISH ⬆️" : (bear ? "BEARISH ⬇️" : "NONE");
  
  int positions = PositionsTotalByMagic(Magic);
  double balance = AccountInfoDouble(ACCOUNT_BALANCE);
  double equity = AccountInfoDouble(ACCOUNT_EQUITY);
  double dailyPL = balance - dailyStartBalance;
  double dailyPLPercent = (dailyPL / dailyStartBalance) * 100.0;
  
  Comment(
    "═══════════════════════════════════════\n",
    "    Fi-EA v1.09 Professional Edition\n",
    "═══════════════════════════════════════\n",
    "💰 Balance: $", DoubleToString(balance,2), " | Equity: $", DoubleToString(equity,2), "\n",
    "📊 Daily P/L: $", DoubleToString(dailyPL,2), " (", DoubleToString(dailyPLPercent,2), "%)\n",
    "📈 Positions: ", positions, " / ", MaxPositions, "\n",
    "───────────────────────────────────────\n",
    "🎯 Market State: ", marketStr, "\n",
    "📊 HTF (", EnumToString(HigherTF), "): ", htfStr, "\n",
    "📈 Entry TF (", EnumToString(InpTF), "): ", signalStr, "\n",
    "───────────────────────────────────────\n",
    "📊 ADX: ", DoubleToString(adx,1), (adx>=TrendingADX?" ✅":(adx<RangingADX?" ⚠️":" 📊")), "\n",
    "📊 ATR Ratio: ", DoubleToString(atr,2), "\n",
    "───────────────────────────────────────\n",
    "🔝 Up Fractal: ", (upF>0?DoubleToString(upF,2):"NONE"), "\n",
    "🔽 Dn Fractal: ", (dnF>0?DoubleToString(dnF,2):"NONE"), "\n",
    "═══════════════════════════════════════"
  );
}

//+------------------------------------------------------------------+
//| Helper Functions                                                  |
//+------------------------------------------------------------------+
double FindLastFractal(string sym, bool findUp){
  int bufIdx = findUp ? 0 : 1;
  double arr[100];
  int copied = CopyBuffer(hFractal, bufIdx, 0, FractalLookback, arr);
  if(copied<1) return 0.0;
  
  for(int i=2; i<copied; i++){
    if(arr[i]>0 && arr[i]!=EMPTY_VALUE){
      return arr[i];
    }
  }
  return 0.0;
}

double CalcLots(string sym, double slPrice, bool isBuy){
  double bal = AccountInfoDouble(ACCOUNT_BALANCE);
  double risk = bal * (RiskPercent/100.0);
  double price = isBuy ? SymbolInfoDouble(sym,SYMBOL_ASK) : SymbolInfoDouble(sym,SYMBOL_BID);
  double stopPts = MathAbs(price - slPrice)/pt;
  if(stopPts<=0) return SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
  
  double tick_value = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
  double tick_size  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
  double value_per_point = (tick_value/tick_size)*pt;
  if(value_per_point<=0) value_per_point=1.0;
  
  double lots = risk / (stopPts * value_per_point);
  return NormalizeLots(sym, lots);
}

double NormalizeLots(string sym, double lots){
  double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
  double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
  double vmax = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
  if(step<=0) step=0.01;
  lots = MathMax(vmin, MathMin(vmax, MathFloor(lots/step)*step));
  return lots;
}

void OpenPosition(string sym, ENUM_ORDER_TYPE type, double lots, double sl, double tp, string comment){
  trade.SetExpertMagicNumber(Magic);
  trade.SetAsyncMode(false);
  trade.SetDeviationInPoints(20);
  
  // 🔍 Debug: Print symbol info before opening
  Print("═══════════════════════════════════════");
  Print("🔧 Opening Position Debug:");
  Print("   Symbol: ", sym);
  Print("   Type: ", (type==ORDER_TYPE_BUY?"BUY":"SELL"));
  Print("   Lots: ", lots);
  Print("   SL: ", DoubleToString(sl,symDigits));
  Print("   TP: ", DoubleToString(tp,symDigits));
  
  // Check symbol exists
  if(!SymbolSelect(sym, true)){
    Print("❌ Symbol ", sym, " not found in Market Watch!");
    return;
  }
  
  // Check trading allowed
  if(!SymbolInfoInteger(sym, SYMBOL_TRADE_MODE)){
    Print("❌ Trading disabled for ", sym);
    return;
  }
  
  // Check lot size limits
  double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
  double vmax = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
  Print("   Lot Limits: ", vmin, " - ", vmax);
  
  if(lots < vmin || lots > vmax){
    Print("❌ Lot size ", lots, " outside limits [", vmin, "-", vmax, "]");
    return;
  }
  
  // Check stops level
  int stopsLevel = (int)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
  double price = (type==ORDER_TYPE_BUY) ? SymbolInfoDouble(sym,SYMBOL_ASK) : SymbolInfoDouble(sym,SYMBOL_BID);
  double slDist = MathAbs(price-sl)/pt;
  double tpDist = MathAbs(tp-price)/pt;
  
  Print("   Stops Level Required: ", stopsLevel, " pts");
  Print("   SL Distance: ", DoubleToString(slDist,1), " pts");
  Print("   TP Distance: ", DoubleToString(tpDist,1), " pts");
  
  if(stopsLevel > 0){
    if(slDist < stopsLevel){
      Print("⚠️ SL too close! Adjusting...");
      sl = (type==ORDER_TYPE_BUY) ? (price - stopsLevel*pt) : (price + stopsLevel*pt);
    }
    if(tpDist < stopsLevel){
      Print("⚠️ TP too close! Adjusting...");
      tp = (type==ORDER_TYPE_BUY) ? (price + stopsLevel*pt) : (price - stopsLevel*pt);
    }
  }
  
  EnsureValidStops(sym, type, sl, tp);
  
  Print("   Final SL: ", DoubleToString(sl,symDigits));
  Print("   Final TP: ", DoubleToString(tp,symDigits));
  Print("═══════════════════════════════════════");
  
  bool ok = (type==ORDER_TYPE_BUY) ? trade.Buy(lots, sym, 0, sl, tp, comment)
                                   : trade.Sell(lots, sym, 0, sl, tp, comment);
  if(!ok){
    uint errCode = GetLastError();
    Print("❌ Order failed!");
    Print("   Error Code: ", errCode);
    Print("   Error Description: ", trade.ResultRetcodeDescription());
    Print("   Result: ", trade.ResultRetcode());
  } else {
    Print("✅ ", comment, " | Ticket: ", trade.ResultOrder());
    Print("   Lots:", lots, " | SL:", DoubleToString(sl,symDigits), " | TP:", DoubleToString(tp,symDigits));
  }
}

void EnsureValidStops(string sym, ENUM_ORDER_TYPE type, double &sl, double &tp){
  double bid = SymbolInfoDouble(sym, SYMBOL_BID);
  double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
  double price = (type==ORDER_TYPE_BUY) ? ask : bid;
  
  // Get broker's minimum stop level
  int brokerStopLevel = (int)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
  
  // Use the larger of: broker requirement, user setting, or 50 points default
  double minDist = MathMax(brokerStopLevel*pt, MinStopDistance*pt);
  if(minDist < 50*pt) minDist = 50*pt; // Absolute minimum 50 points
  
  Print("🔧 EnsureValidStops:");
  Print("   Broker Stops Level: ", brokerStopLevel, " pts");
  Print("   User Min Distance: ", MinStopDistance, " pts");
  Print("   Final Min Distance: ", DoubleToString(minDist/pt,1), " pts");
  
  // Adjust SL
  if(sl > 0){
    if(type==ORDER_TYPE_BUY){
      double slDist = price - sl;
      if(slDist < minDist){
        sl = price - minDist;
        Print("   ⚠️ SL adjusted to ", DoubleToString(sl,symDigits));
      }
    } else {
      double slDist = sl - price;
      if(slDist < minDist){
        sl = price + minDist;
        Print("   ⚠️ SL adjusted to ", DoubleToString(sl,symDigits));
      }
    }
  }
  
  // Adjust TP
  if(tp > 0){
    if(type==ORDER_TYPE_BUY){
      double tpDist = tp - price;
      if(tpDist < minDist){
        tp = price + minDist;
        Print("   ⚠️ TP adjusted to ", DoubleToString(tp,symDigits));
      }
    } else {
      double tpDist = price - tp;
      if(tpDist < minDist){
        tp = price - minDist;
        Print("   ⚠️ TP adjusted to ", DoubleToString(tp,symDigits));
      }
    }
  }
  
  // Normalize to tick size
  double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
  if(sl>0) sl = (ts>0) ? MathRound(sl/ts)*ts : NormalizeDouble(sl, symDigits);
  if(tp>0) tp = (ts>0) ? MathRound(tp/ts)*ts : NormalizeDouble(tp, symDigits);
}

int PositionsTotalByMagic(int mg){
  int count=0;
  for(int i=0; i<PositionsTotal(); i++){
    ulong ticket = PositionGetTicket(i);
    if(!PositionSelectByTicket(ticket)) continue;
    int pmg = (int)PositionGetInteger(POSITION_MAGIC);
    if(pmg == mg) count++;
  }
  return count;
}

//+------------------------------------------------------------------+

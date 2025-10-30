//+------------------------------------------------------------------+
//|                                       Fi-EA_v108_TrendFilter.mq5 |
//|                                         Copyright 2025, Dev.CNXs |
//|                   v1.08 + ADX & ATR Filters (กรองตลาด Sideways)  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Dev.CNXs"
#property link      "https://www.mql5.com"
#property version   "1.08"
#property strict
#include <Trade/Trade.mqh>
CTrade trade;

// ===== Inputs =====
input string   InpSymbol          = "BTCUSD";
input ENUM_TIMEFRAMES InpTF       = PERIOD_CURRENT;

// Ichimoku (มาตรฐาน)
input int      Tenkan             = 9;
input int      Kijun              = 26;
input int      SenkouB            = 52;
input bool     UseIchiFilter      = true;

// โหมดสัญญาณ Fractal
enum FractalMode { BREAKOUT=0, REVERSAL_NEXT_BAR=1 };
input FractalMode InpFractalMode  = REVERSAL_NEXT_BAR;

// การเข้า/จุดกันไส้
input double   EntryBufferPts     = 30;     // เพิ่มจาก 10->30 เพื่อหลีกเลี่ยง whipsaw
input int      FractalLookback    = 20;

// เงินเสี่ยง/TP/BE/Trail
input double   RiskPercent        = 1.0;
input double   R_Multiple         = 2.0;    // เพิ่มจาก 1.5->2.0 เพื่อถือไว้นานขึ้น
input bool     UseBreakEven       = true;
input double   BE_TriggerPts      = 200;
input bool     UseFractalTrail    = true;

// ===== Lot sizing options =====
input bool     UseFixedLots       = false;
input double   FixedLots          = 0.10;

// ===== Entry concurrency options =====
input int      MaxMainPositions   = 3;
input bool     AllowNewEntriesWhileHedged = true;

// ===== Hedge add-on =====
input bool     UseHedgeProtection = true;
input double   HedgeLossThreshold = -300.0;
input double   HedgeCloseProfit   = 100.0;
input double   HedgeLotMultiplier = 1.00;

// ===== 🆕 TREND STRENGTH FILTERS (กรองตลาด Sideways) =====
input group "=== Trend Filters (ป้องกันเข้าตอน Sideways) ==="
input bool     UseADXFilter       = true;    // เปิด ADX Filter
input int      ADXPeriod          = 14;      // ADX Period
input double   MinADX             = 15.0;    // ADX ต่ำสุด (ลดจาก 22->15 เพื่อให้เข้าง่ายขึ้น)
input bool     UseATRFilter       = false;   // ปิด ATR Filter ก่อน (ทดสอบ)
input int      ATRPeriod          = 14;      // ATR Period
input double   MinATRRatio        = 0.4;     // ATR ลดจาก 0.6->0.4
input bool     UseCloudThickFilter= false;   // ปิด Cloud Filter ก่อน (ทดสอบ)
input double   MinCloudThickPips  = 30.0;    // Cloud ลดจาก 50->30 pips
input bool     UseCandleConfirm   = false;   // ปิด Candle Confirm ก่อน (ทดสอบ)
input bool     ShowDebugInfo      = true;    // แสดงข้อมูล Debug ในคอมเมนต์

// ===== Magic numbers =====
input int      Magic              = 888999;
int            HedgeMagicOffset   = 9000;

// ===== Global vars =====
int    hIchi      = INVALID_HANDLE;
int    hFractal   = INVALID_HANDLE;
int    hADX       = INVALID_HANDLE;   // 🆕
int    hATR       = INVALID_HANDLE;   // 🆕
double pt, tickSize;
int    symDigits, stopLevelPts;
static int lastBuyBar = -1, lastSellBar = -1;

//+------------------------------------------------------------------+
//| Expert initialization                                             |
//+------------------------------------------------------------------+
int OnInit(){
  string sym = (InpSymbol=="" || InpSymbol=="") ? _Symbol : InpSymbol;
  pt = SymbolInfoDouble(sym, SYMBOL_POINT);
  symDigits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
  tickSize = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
  stopLevelPts = (int)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);

  // สร้าง Indicators
  hIchi    = iIchimoku(sym, InpTF, Tenkan, Kijun, SenkouB);
  hFractal = iFractals(sym, InpTF);
  hADX     = iADX(sym, InpTF, ADXPeriod);
  hATR     = iATR(sym, InpTF, ATRPeriod);

  if(hIchi==INVALID_HANDLE || hFractal==INVALID_HANDLE || 
     hADX==INVALID_HANDLE || hATR==INVALID_HANDLE){
    Print("❌ Indicator initialization failed!");
    return INIT_FAILED;
  }

  Print("✅ Fi-EA v1.08 with Trend Filters initialized successfully");
  Print("📊 ADX Filter: ", (UseADXFilter?"ON":"OFF"), " | MinADX: ", MinADX);
  Print("📊 ATR Filter: ", (UseATRFilter?"ON":"OFF"), " | MinRatio: ", MinATRRatio);
  Print("📊 Cloud Filter: ", (UseCloudThickFilter?"ON":"OFF"), " | MinPips: ", MinCloudThickPips);
  return INIT_SUCCEEDED;
}

void OnDeinit(const int reason){
  if(hIchi!=INVALID_HANDLE) IndicatorRelease(hIchi);
  if(hFractal!=INVALID_HANDLE) IndicatorRelease(hFractal);
  if(hADX!=INVALID_HANDLE) IndicatorRelease(hADX);
  if(hATR!=INVALID_HANDLE) IndicatorRelease(hATR);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick(){
  string sym = (InpSymbol=="" || InpSymbol=="") ? _Symbol : InpSymbol;
  
  // รอให้ข้อมูล indicator พร้อม
  if(BarsCalculated(hIchi)<2 || BarsCalculated(hFractal)<2 || 
     BarsCalculated(hADX)<2 || BarsCalculated(hATR)<2) return;
  
  // เช็ค bar ใหม่
  static datetime lastBarTime=0;
  datetime now = iTime(sym, InpTF, 0);
  bool newBar = (now != lastBarTime);
  if(newBar) lastBarTime = now;

  // จัดการ position ที่มีอยู่
  managePosition(sym);

  // ถ้ายังไม่ใช่ bar ใหม่ ไม่เข้าออเดอร์
  if(!newBar) return;

  // เช็คจำนวน position หลัก
  int mainPos = PositionsTotalByMagic(Magic);
  if(mainPos >= MaxMainPositions) return;
  if(!AllowNewEntriesWhileHedged && FindHedgePositionIndex(sym)>=0) return;

  // ===== 1. Ichimoku Filter =====
  double buf_tenkan[1], buf_kijun[1], buf_senA[1], buf_senB[1];
  if(CopyBuffer(hIchi,0,1,1,buf_tenkan)<1) return;
  if(CopyBuffer(hIchi,1,1,1,buf_kijun)<1) return;
  if(CopyBuffer(hIchi,2,1,1,buf_senA)<1) return;
  if(CopyBuffer(hIchi,3,1,1,buf_senB)<1) return;

  double tenkan = buf_tenkan[0];
  double kijun  = buf_kijun[0];
  double senA   = buf_senA[0];
  double senB   = buf_senB[0];

  double price = iClose(sym, InpTF, 1);
  bool bullish = false, bearish = false;

  if(UseIchiFilter){
    // Bull: ราคาเหนือ cloud + Tenkan > Kijun
    bullish = (price > senB && tenkan > kijun);
    // Bear: ราคาใต้ cloud + Tenkan < Kijun
    bearish = (price < senA && tenkan < kijun);
  } else {
    bullish = true;
    bearish = true;
  }

  if(!bullish && !bearish){
    if(ShowDebugInfo) Comment("❌ No Ichimoku signal | Price:", price, " | SenA:", senA, " | SenB:", senB);
    return;
  }

  // ===== 🆕 2. TREND STRENGTH FILTERS =====
  
  // 2.1) ADX Filter (เทรนด์ต้องแรงพอ)
  double adxValue = 0.0;
  if(UseADXFilter){
    double adxBuf[1];
    if(CopyBuffer(hADX, 0, 1, 1, adxBuf)<1) return; // Buffer 0 = ADX Main
    adxValue = adxBuf[0];
    
    if(adxValue < MinADX){
      if(ShowDebugInfo) Comment("⚠️ ADX=", DoubleToString(adxValue,1), " < ", MinADX, " -> Sideways (Skip)");
      return; // ตลาด Sideways/Choppy
    }
  }

  // 2.2) ATR Filter (ความผันผวนต้องมากพอ)
  double atrRatio = 0.0;
  if(UseATRFilter){
    double atrBuf[21]; // ต้องการ ATR 21 บาร์ (1 current + 20 ย้อนหลัง)
    if(CopyBuffer(hATR, 0, 1, 21, atrBuf)<21) return;
    
    double currentATR = atrBuf[0];
    double avgATR = 0.0;
    for(int i=1; i<=20; i++){
      avgATR += atrBuf[i];
    }
    avgATR /= 20.0;
    
    atrRatio = (avgATR>0) ? (currentATR/avgATR) : 0.0;
    if(atrRatio < MinATRRatio){
      if(ShowDebugInfo) Comment("⚠️ ATR Ratio=", DoubleToString(atrRatio,2), " < ", MinATRRatio, " -> Low Volatility (Skip)");
      return; // ความผันผวนต่ำ = ตลาด ranging
    }
  }

  // 2.3) Cloud Thickness Filter (cloud ต้องหนา = เทรนด์ชัด)
  double cloudThickness = MathAbs(senA - senB) / pt;
  if(UseCloudThickFilter){
    if(cloudThickness < MinCloudThickPips){
      if(ShowDebugInfo) Comment("⚠️ Cloud=", DoubleToString(cloudThickness,1), " pips < ", MinCloudThickPips, " -> Thin Cloud (Skip)");
      return; // cloud บาง = consolidation
    }
  }

  // 2.4) Candle Confirmation (เทียนต้องเป็น bull/bear ชัดเจน)
  double open1  = iOpen(sym, InpTF, 1);
  double close1 = iClose(sym, InpTF, 1);
  if(UseCandleConfirm){
    if(bullish){
      if(close1 <= open1){
        if(ShowDebugInfo) Comment("⚠️ Not bullish candle | Open:", open1, " Close:", close1);
        return; // ไม่ใช่ bullish candle -> skip
      }
    }
    if(bearish){
      if(close1 >= open1){
        if(ShowDebugInfo) Comment("⚠️ Not bearish candle | Open:", open1, " Close:", close1);
        return; // ไม่ใช่ bearish candle -> skip
      }
    }
  }
  
  // ===== 3. Fractal Entry Logic =====
  
  // หา Fractal ล่าสุด
  double upFrac = FindLastFractal(sym, true);
  double dnFrac = FindLastFractal(sym, false);

  int barsTotal = iBars(sym, InpTF);
  
  // Debug Info - ผ่าน Filters ทั้งหมดแล้ว
  if(ShowDebugInfo){
    string trend = bullish ? "BULLISH ⬆️" : (bearish ? "BEARISH ⬇️" : "NONE");
    Comment("✅ Signal OK | ", trend, 
            "\nADX: ", DoubleToString(adxValue,1), (UseADXFilter?" (ON)":" (OFF)"),
            "\nATR Ratio: ", DoubleToString(atrRatio,2), (UseATRFilter?" (ON)":" (OFF)"),
            "\nCloud: ", DoubleToString(cloudThickness,1), " pips", (UseCloudThickFilter?" (ON)":" (OFF)"),
            "\nCandle: ", (UseCandleConfirm?"Checked":"Skip"),
            "\n---FRACTALS---",
            "\nUp Fractal: ", (upFrac>0 ? DoubleToString(upFrac,2) : "NONE"),
            "\nDn Fractal: ", (dnFrac>0 ? DoubleToString(dnFrac,2) : "NONE"),
            "\nBars Total: ", barsTotal,
            "\nLast Buy Bar: ", lastBuyBar, " (wait bar ", (lastBuyBar>0 ? IntegerToString(barsTotal-lastBuyBar) : "N/A"), ")",
            "\nLast Sell Bar: ", lastSellBar, " (wait bar ", (lastSellBar>0 ? IntegerToString(barsTotal-lastSellBar) : "N/A"), ")");
  }

  // --- REVERSAL_NEXT_BAR mode ---
  if(InpFractalMode == REVERSAL_NEXT_BAR){
    // BUY: ลดจาก bar 3 เป็น bar 2 (คืนค่าเดิม)
    if(bullish && dnFrac>0){
      double fracUpBuf[1];
      if(CopyBuffer(hFractal, 0, 2, 1, fracUpBuf)<1) return;
      if(fracUpBuf[0]>0 && fracUpBuf[0]!=EMPTY_VALUE){
        lastBuyBar = barsTotal - 2;
        if(ShowDebugInfo) Print("🔍 Found DOWN Fractal for BUY at: ", dnFrac, " | lastBuyBar set to: ", lastBuyBar);
      }
      
      int waitBar = barsTotal - lastBuyBar;
      if(waitBar == 2){ // ลดกลับเป็น 2 แทน 3
        if(price > dnFrac){
          if(ShowDebugInfo) Print("🚀 BUY Signal! Price:", price, " > DnFrac:", dnFrac);
          double lots = CalcLots(sym, dnFrac - EntryBufferPts*pt, true);
          double slBuy = dnFrac - EntryBufferPts*pt;
          double slPts = (price - slBuy)/pt; 
          if(slPts<=0) slPts=50;
          double tpBuy = price + (slPts * R_Multiple)*pt;
          OpenPosition(sym, ORDER_TYPE_BUY, lots, slBuy, tpBuy, "RevBuy");
        } else {
          if(ShowDebugInfo) Print("⚠️ BUY wait - Price:", price, " not > DnFrac:", dnFrac);
        }
      }
    }

    // SELL: ลดจาก bar 3 เป็น bar 2 (คืนค่าเดิม)
    if(bearish && upFrac>0){
      double fracDnBuf[1];
      if(CopyBuffer(hFractal, 1, 2, 1, fracDnBuf)<1) return;
      if(fracDnBuf[0]>0 && fracDnBuf[0]!=EMPTY_VALUE){
        lastSellBar = barsTotal - 2;
        if(ShowDebugInfo) Print("🔍 Found UP Fractal for SELL at: ", upFrac, " | lastSellBar set to: ", lastSellBar);
      }
      
      int waitBar = barsTotal - lastSellBar;
      if(waitBar == 2){ // ลดกลับเป็น 2 แทน 3
        if(price < upFrac){
          if(ShowDebugInfo) Print("🚀 SELL Signal! Price:", price, " < UpFrac:", upFrac);
          double lots = CalcLots(sym, upFrac + EntryBufferPts*pt, false);
          double slSell = upFrac + EntryBufferPts*pt;
          double slPts = (slSell - price)/pt;
          if(slPts<=0) slPts=50;
          double tpSell = price - (slPts * R_Multiple)*pt;
          OpenPosition(sym, ORDER_TYPE_SELL, lots, slSell, tpSell, "RevSell");
        } else {
          if(ShowDebugInfo) Print("⚠️ SELL wait - Price:", price, " not < UpFrac:", upFrac);
        }
      }
    }
  }

  // --- BREAKOUT mode ---
  else if(InpFractalMode == BREAKOUT){
    // BUY: breakout fractal up
    if(bullish && upFrac>0){
      double breakLevel = upFrac + EntryBufferPts*pt;
      if(price > breakLevel){
        double lots = CalcLots(sym, dnFrac - EntryBufferPts*pt, true);
        double slBuy = (dnFrac>0) ? (dnFrac - EntryBufferPts*pt) : (price - 100*pt);
        double slPts = (price - slBuy)/pt;
        if(slPts<=0) slPts=50;
        double tpBuy = price + (slPts * R_Multiple)*pt;
        OpenPosition(sym, ORDER_TYPE_BUY, lots, slBuy, tpBuy, "BrkBuy");
      }
    }

    // SELL: breakout fractal down
    if(bearish && dnFrac>0){
      double breakLevel = dnFrac - EntryBufferPts*pt;
      if(price < breakLevel){
        double lots = CalcLots(sym, upFrac + EntryBufferPts*pt, false);
        double slSell = (upFrac>0) ? (upFrac + EntryBufferPts*pt) : (price + 100*pt);
        double slPts = (slSell - price)/pt;
        if(slPts<=0) slPts=50;
        double tpSell = price - (slPts * R_Multiple)*pt;
        OpenPosition(sym, ORDER_TYPE_SELL, lots, slSell, tpSell, "BrkSell");
      }
    }
  }
}

//+------------------------------------------------------------------+
//| Fractal Finder                                                    |
//+------------------------------------------------------------------+
double FindLastFractal(string sym, bool findUp){
  int bufIdx = findUp ? 0 : 1; // 0=Up, 1=Down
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

//+------------------------------------------------------------------+
//| Calculate Lots                                                    |
//+------------------------------------------------------------------+
double CalcLots(string sym, double slPrice, bool isBuy){
  if(UseFixedLots){
    double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
    double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
    double vmax = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
    double lots = FixedLots;
    if(step<=0) step=0.01;
    lots = MathMax(vmin, MathMin(vmax, MathFloor(lots/step)*step));
    return lots;
  }

  // Risk-based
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
  double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
  double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
  double vmax = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
  if(step<=0) step=0.01;
  lots = MathMax(vmin, MathMin(vmax, MathFloor(lots/step)*step));
  return lots;
}

//+------------------------------------------------------------------+
//| Open Position                                                     |
//+------------------------------------------------------------------+
void OpenPosition(string sym, ENUM_ORDER_TYPE type, double lots, double sl, double tp, string comment){
  trade.SetExpertMagicNumber(Magic);
  trade.SetAsyncMode(false);
  trade.SetDeviationInPoints(20);

  EnsureValidStops(sym, type, sl, tp);

  bool ok = (type==ORDER_TYPE_BUY) ? trade.Buy(lots, sym, 0, sl, tp, comment)
                                   : trade.Sell(lots, sym, 0, sl, tp, comment);
  if(!ok){
    Print("❌ Order failed: ", GetLastError(), " | SL=", DoubleToString(sl,symDigits), " TP=", DoubleToString(tp,symDigits));
  } else {
    Print("✅ ", comment, " opened | Lots=", lots, " | SL=", DoubleToString(sl,symDigits), " | TP=", DoubleToString(tp,symDigits));
  }
}

//+------------------------------------------------------------------+
//| Ensure Valid Stops                                               |
//+------------------------------------------------------------------+
void EnsureValidStops(string sym, ENUM_ORDER_TYPE type, double &sl, double &tp){
  double bid = SymbolInfoDouble(sym, SYMBOL_BID);
  double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
  double minDist = (double)stopLevelPts * pt;
  if(minDist < 5*pt) minDist = 5*pt;

  if(type==ORDER_TYPE_BUY){
    if(sl>0 && (bid-sl)<minDist) sl = bid - minDist;
    if(tp>0 && (tp-ask)<minDist) tp = ask + minDist;
  } else {
    if(sl>0 && (sl-ask)<minDist) sl = ask + minDist;
    if(tp>0 && (bid-tp)<minDist) tp = bid - minDist;
  }

  if(sl>0) sl = RoundToTick(sym, sl);
  if(tp>0) tp = RoundToTick(sym, tp);
}

double RoundToTick(string sym, double price){
  double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
  return (ts>0) ? MathRound(price/ts)*ts : NormalizeDouble(price, symDigits);
}

//+------------------------------------------------------------------+
//| Manage Position (BE, Trail, Hedge)                               |
//+------------------------------------------------------------------+
void managePosition(string sym){
  double worstProfit=0.0; bool worstSet=false;
  long worstType=POSITION_TYPE_BUY; double worstLots=0.0;

  for(int i=0; i<PositionsTotal(); i++){
    ulong ticket = PositionGetTicket(i);
    if(!PositionSelectByTicket(ticket)) continue;
    string psym = PositionGetString(POSITION_SYMBOL);
    int mg = (int)PositionGetInteger(POSITION_MAGIC);
    if(psym!=sym) continue;

    // Hedge position
    if(mg == Magic+HedgeMagicOffset){
      double hp = PositionGetDouble(POSITION_PROFIT);
      if(hp >= HedgeCloseProfit){
        trade.PositionClose(ticket);
        Print("🔒 Hedge closed with profit: ", hp);
      }
      continue;
    }

    if(mg != Magic) continue;

    long ptype = PositionGetInteger(POSITION_TYPE);
    double open = PositionGetDouble(POSITION_PRICE_OPEN);
    double sl = PositionGetDouble(POSITION_SL);
    double tp = PositionGetDouble(POSITION_TP);
    double price = (ptype==POSITION_TYPE_BUY) ? SymbolInfoDouble(sym,SYMBOL_BID) : SymbolInfoDouble(sym,SYMBOL_ASK);
    double profit = PositionGetDouble(POSITION_PROFIT);

    if(!worstSet || profit < worstProfit){
      worstProfit=profit; worstSet=true;
      worstType=ptype; worstLots=PositionGetDouble(POSITION_VOLUME);
    }

    // Break-even
    if(UseBreakEven){
      if(ptype==POSITION_TYPE_BUY && price-open >= BE_TriggerPts*pt){
        sl = MathMax(sl, open);
      }
      if(ptype==POSITION_TYPE_SELL && open-price >= BE_TriggerPts*pt){
        sl = (sl==0) ? open : MathMin(sl, open);
      }
    }

    // Fractal Trail
    if(UseFractalTrail){
      double upF = FindLastFractal(sym, true);
      double dnF = FindLastFractal(sym, false);
      if(ptype==POSITION_TYPE_BUY && dnF>0){
        double newSL = dnF - EntryBufferPts*pt;
        sl = MathMax(sl, newSL);
      }
      if(ptype==POSITION_TYPE_SELL && upF>0){
        double newSL = upF + EntryBufferPts*pt;
        sl = (sl==0) ? newSL : MathMin(sl, newSL);
      }
    }

    EnsureValidStops(sym, (ptype==POSITION_TYPE_BUY)?ORDER_TYPE_BUY:ORDER_TYPE_SELL, sl, tp);
    trade.PositionModify(ticket, sl, tp);
  }

  // Hedge trigger
  if(UseHedgeProtection && worstSet && worstProfit<=HedgeLossThreshold){
    if(FindHedgePositionIndex(sym)==-1){
      OpenHedge(sym, worstType, worstLots);
    }
  }
}

//+------------------------------------------------------------------+
//| Hedge Functions                                                   |
//+------------------------------------------------------------------+
int FindHedgePositionIndex(string sym){
  for(int i=0; i<PositionsTotal(); i++){
    ulong ticket = PositionGetTicket(i);
    if(!PositionSelectByTicket(ticket)) continue;
    string psym = PositionGetString(POSITION_SYMBOL);
    int mg = (int)PositionGetInteger(POSITION_MAGIC);
    if(psym==sym && mg == Magic+HedgeMagicOffset){
      return i;
    }
  }
  return -1;
}

void OpenHedge(string sym, long mainType, double mainLots){
  ENUM_ORDER_TYPE hedgeType = (mainType==POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
  double lots = mainLots * HedgeLotMultiplier;
  double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
  double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
  double vmax = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
  if(step<=0) step=0.01;
  lots = MathMax(vmin, MathMin(vmax, MathFloor(lots/step)*step));

  trade.SetExpertMagicNumber(Magic+HedgeMagicOffset);
  bool ok = (hedgeType==ORDER_TYPE_BUY) ? trade.Buy(lots, sym, 0, 0, 0, "Hedge")
                                        : trade.Sell(lots, sym, 0, 0, 0, "Hedge");
  if(ok){
    Print("🔒 Hedge opened: ", (hedgeType==ORDER_TYPE_BUY?"BUY":"SELL"), " | Lots=", lots);
  }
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

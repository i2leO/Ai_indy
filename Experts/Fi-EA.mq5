//+------------------------------------------------------------------+
//|                                                           FI.mq5 |
//|                                         Copyright 2025, Dev.CNXs |
//|                               v1.05  (Your v1.01 + Hedge add-on) |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Dev.CNXs"
#property link      "https://www.mql5.com"
#property version   "1.07"
#property strict
#include <Trade/Trade.mqh>
CTrade trade;

// ===== Inputs =====
input string   InpSymbol          = "BTCUSD";            // kept as your original
input ENUM_TIMEFRAMES InpTF       = PERIOD_CURRENT;

// Ichimoku (มาตรฐาน)
input int      Tenkan             = 9;
input int      Kijun              = 26;
input int      SenkouB            = 52;
input bool     UseIchiFilter      = true;   // ปิดได้ถ้าอยากเทรดเฉพาะ fractal

// โหมดสัญญาณ Fractal
enum FractalMode { BREAKOUT=0, REVERSAL_NEXT_BAR=1 };
input FractalMode InpFractalMode  = REVERSAL_NEXT_BAR;

// การเข้า/จุดกันไส้
input double   EntryBufferPts     = 10;     // กันไส้เทียน/สเปรด
input int      FractalLookback    = 20;     // ใช้หา fractal ล่าสุด (โหมด BREAKOUT)

// เงินเสี่ยง/TP/BE/Trail
input double   RiskPercent        = 1.0;    // % ของ balance ต่อออเดอร์
input double   R_Multiple         = 1.5;    // TP = R เท่าของระยะ SL
input bool     UseBreakEven       = true;
input double   BE_TriggerPts      = 200;
input bool     UseFractalTrail    = true;

// ===== Lot sizing options =====
input bool     UseFixedLots       = false;   // เลือกขนาดล็อตเองแทนการคำนวณความเสี่ยง
input double   FixedLots          = 0.10;    // ขนาดล็อตคงที่เมื่อ UseFixedLots=true

// ===== Entry concurrency options =====
input int      MaxMainPositions   = 3;       // เปิดได้สูงสุดกี่ออเดอร์หลักพร้อมกัน
input bool     AllowNewEntriesWhileHedged = true; // อนุญาตให้หาโอกาสเข้าเพิ่มแม้มี hedge ค้างอยู่

// ===== Hedge add-on (ใหม่ — เสริมจาก v1.01 แต่ไม่เปลี่ยน logic เดิม) =====
input bool     UseHedgeProtection = true;      // เปิด/ปิดระบบ Hedge
input double   HedgeLossThreshold = -300.0;    // เปิด Hedge เมื่อกำไรลอยตัวของโพสิชันหลัก <= ค่านี้ (เงิน)
input double   HedgeCloseProfit   = 100.0;     // ปิด Hedge เมื่อกำไร hedge ถึงค่านี้ (เงิน)
input double   HedgeLotMultiplier = 1.00;      // ขนาด lot ของ hedge = lot หลัก × ตัวคูณนี้
input int      HedgeMagicOffset   = 9000;      // Magic ของ Hedge = Magic + Offset

input int      Magic              = 77701;     // Magic ของออเดอร์หลัก — คงเดิม

// ===== Handles =====
int hIchi=-1, hFrac=-1;
datetime lastBar=0, lastUpFrTime=0, lastDnFrTime=0;
double pt, tickSize; int symDigits; long stopLevelPts, freezeLevelPts;

//------------------------------------------------------------------//
int OnInit()
{
  // ใช้สัญลักษณ์รันไทม์จาก input หรือ fallback เป็น _Symbol
  string sym = (InpSymbol==NULL || InpSymbol=="") ? _Symbol : InpSymbol;

  // สมัครสัญลักษณ์ใน Market Watch
  if(!SymbolSelect(sym,true)) { Print("SymbolSelect failed for ",sym); return INIT_FAILED; }

  pt            = SymbolInfoDouble(sym, SYMBOL_POINT);
  tickSize      = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
  symDigits     = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
  stopLevelPts  = (long)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
  freezeLevelPts= (long)SymbolInfoInteger(sym, SYMBOL_TRADE_FREEZE_LEVEL);

  hIchi = iIchimoku(sym, InpTF, Tenkan, Kijun, SenkouB);
  if(hIchi==INVALID_HANDLE){ Print("iIchimoku create failed, err=",GetLastError()); return INIT_FAILED; }

  hFrac = iFractals(sym, InpTF);
  if(hFrac==INVALID_HANDLE){ Print("iFractals create failed, err=",GetLastError()); return INIT_FAILED; }

  return INIT_SUCCEEDED;
}
void OnDeinit(const int r){
  if(hIchi!=INVALID_HANDLE) IndicatorRelease(hIchi);
  if(hFrac!=INVALID_HANDLE) IndicatorRelease(hFrac);
}

//------------------------------------------------------------------//
void OnTick()
{
  if(Symbol()!=InpSymbol) return;  // คงเงื่อนไขเดิมของคุณ

  // ทำงานรอบแท่งใหม่
  datetime curBar = iTime(InpSymbol, InpTF, 0);
  bool newBar = (curBar!=lastBar);
  if(newBar) lastBar = curBar;

  managePosition(); // จัดการ BE/Trail/Hedge ทุกติ๊ก

  // จำกัดจำนวนออเดอร์หลัก ไม่สนใจออเดอร์ hedge
int mainCount = PositionsTotalByMagic(Magic);
int hedgeCount = PositionsTotalByMagic(Magic+HedgeMagicOffset);
if(mainCount >= MaxMainPositions) return; // ถึงเพดานแล้วหยุดเปิดเพิ่ม
// ถ้าไม่อนุญาตให้เข้าใหม่ขณะมี hedge และมี hedge อยู่ ให้หยุด
if(!AllowNewEntriesWhileHedged && hedgeCount>0 && mainCount>0) return;

  // ===== อ่าน Ichimoku ไว้เป็น filter =====
  bool bullIchi=true, bearIchi=true; // default ผ่าน
  if(UseIchiFilter){
    double tenkan[]; double kijun[]; double sa[]; double sb[]; double chikou[];
    ArraySetAsSeries(tenkan,true); ArraySetAsSeries(kijun,true);
    ArraySetAsSeries(sa,true);     ArraySetAsSeries(sb,true);     ArraySetAsSeries(chikou,true);
    if(CopyBuffer(hIchi,0,0,100,tenkan)<=0) return; // Tenkan
    if(CopyBuffer(hIchi,1,0,100,kijun)<=0) return;  // Kijun
    if(CopyBuffer(hIchi,2,0,100,sa)<=0) return;     // Senkou A
    if(CopyBuffer(hIchi,3,0,100,sb)<=0) return;     // Senkou B
    if(CopyBuffer(hIchi,4,0,100,chikou)<=0) return; // Chikou

    if(ArraySize(sa)>26 && ArraySize(sb)>26){
      double bid = SymbolInfoDouble(InpSymbol,SYMBOL_BID);
      bool priceAboveKumo = (MathMax(sa[26],sb[26]) < bid);
      bool priceBelowKumo = (MathMin(sa[26],sb[26]) > bid);
      bullIchi = priceAboveKumo && (tenkan[0] > kijun[0]);
      bearIchi = priceBelowKumo && (tenkan[0] < kijun[0]);
    } else {
      bullIchi = true; bearIchi = true;
    }
  }

  // ===== โหมด REVERSAL: เข้าแท่งถัดไปหลัง fractal ปรากฏ =====
  if(InpFractalMode==REVERSAL_NEXT_BAR && newBar)
  {
    double up = iBufferValue(hFrac,0,2);
    double dn = iBufferValue(hFrac,1,2);
    datetime sigTime = iTime(InpSymbol, InpTF, 2);

    if(up!=0.0 && sigTime!=lastUpFrTime && (!UseIchiFilter || bearIchi))
    {
      lastUpFrTime = sigTime;
      double sl = up + EntryBufferPts*pt;
      double lots = CalcLots(sl,false);
      double price = SymbolInfoDouble(InpSymbol,SYMBOL_BID);
      double tp = price - (sl - price)*R_Multiple;
      OpenPosition(ORDER_TYPE_SELL,lots,price,sl,tp,"REV: UpFr -> SELL");
      return;
    }
    if(dn!=0.0 && sigTime!=lastDnFrTime && (!UseIchiFilter || bullIchi))
    {
      lastDnFrTime = sigTime;
      double sl = dn - EntryBufferPts*pt;
      double lots = CalcLots(sl,true);
      double price = SymbolInfoDouble(InpSymbol,SYMBOL_ASK);
      double tp = price + (price - sl)*R_Multiple;
      OpenPosition(ORDER_TYPE_BUY,lots,price,sl,tp,"REV: DnFr -> BUY");
      return;
    }
  }

  // ===== โหมด BREAKOUT =====
  if(InpFractalMode==BREAKOUT && newBar)
  {
    double upBr = FindLastFractal(true);
    double dnBr = FindLastFractal(false);
    double bid = SymbolInfoDouble(InpSymbol,SYMBOL_BID);
    double ask = SymbolInfoDouble(InpSymbol,SYMBOL_ASK);

    if(upBr>0 && (!UseIchiFilter || bullIchi) && bid > upBr + EntryBufferPts*pt)
    {
      double sl = (dnBr>0 ? dnBr - EntryBufferPts*pt : 0);
      if(sl>0){
        double lots = CalcLots(sl,true);
        double tp = bid + (bid - sl)*R_Multiple;
        OpenPosition(ORDER_TYPE_BUY,lots,ask,sl,tp,"BO: UpFr -> BUY");
      }
    }
    if(dnBr>0 && (!UseIchiFilter || bearIchi) && ask < dnBr - EntryBufferPts*pt)
    {
      double sl = (upBr>0 ? upBr + EntryBufferPts*pt : 0);
      if(sl>0){
        double lots = CalcLots(sl,false);
        double tp = bid - (sl - bid)*R_Multiple;
        OpenPosition(ORDER_TYPE_SELL,lots,bid,sl,tp,"BO: DnFr -> SELL");
      }
    }
  }
}

// ===== Utilities =====
double iBufferValue(int handle,int buffer,int shift){ double a[]; if(CopyBuffer(handle,buffer,shift,1,a)<=0) return 0.0; return a[0]; }

double FindLastFractal(bool upper){ double b[]; ArraySetAsSeries(b,true); int idx = upper?0:1; if(CopyBuffer(hFrac,idx,1,FractalLookback+5,b)<=0) return 0; for(int i=1;i<=FractalLookback+4;i++) if(b[i]!=0.0) return b[i]; return 0; }

int PositionsTotalByMagic(int magic){ int c=0; for(int i=0;i<PositionsTotal();i++){ if(PositionSelectByTicket(PositionGetTicket(i))){ if((int)PositionGetInteger(POSITION_MAGIC)==magic && PositionGetString(POSITION_SYMBOL)==InpSymbol) c++; } } return c; }

int FindHedgePositionIndex(){ int idx=-1; for(int i=0;i<PositionsTotal();i++){ if(PositionSelectByTicket(PositionGetTicket(i))){ if(PositionGetString(POSITION_SYMBOL)==InpSymbol && (int)PositionGetInteger(POSITION_MAGIC)==Magic+HedgeMagicOffset){ idx=i; break; } } } return idx; }

void OpenHedge(long mainType, double mainLots){ if(!UseHedgeProtection) return; if(FindHedgePositionIndex()!=-1) return; double lots = MathMax(SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_MIN), mainLots*HedgeLotMultiplier); ENUM_ORDER_TYPE hedgeType = (mainType==POSITION_TYPE_BUY? ORDER_TYPE_SELL: ORDER_TYPE_BUY); trade.SetExpertMagicNumber(Magic+HedgeMagicOffset); bool ok = (hedgeType==ORDER_TYPE_BUY)? trade.Buy(lots,InpSymbol,0,0,0,"Auto Hedge"): trade.Sell(lots,InpSymbol,0,0,0,"Auto Hedge"); if(ok) Print("[HEDGE] opened."); }

void CloseHedgeIfTarget(){ int idx = FindHedgePositionIndex(); if(idx==-1) return; ulong ticket = PositionGetTicket(idx); if(PositionSelectByTicket(ticket)){ double p = PositionGetDouble(POSITION_PROFIT); if(p>=HedgeCloseProfit){ trade.PositionClose(ticket); Print("[HEDGE] closed with profit."); } } }

// ===== Stops/Symbol helpers =====
double RoundToTick(double price){
  return (SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_SIZE) > 0.0)
         ? MathRound(price / tickSize) * tickSize
         : NormalizeDouble(price, symDigits);
}
void EnsureValidStops(ENUM_ORDER_TYPE type, double &sl, double &tp){
  double bid = SymbolInfoDouble(InpSymbol,SYMBOL_BID);
  double ask = SymbolInfoDouble(InpSymbol,SYMBOL_ASK);
  double minDist = (double)stopLevelPts*pt; if(minDist < 5*pt) minDist = 5*pt;
  if(type==ORDER_TYPE_BUY){ if(sl>0 && (bid-sl)<minDist) sl = bid - minDist; if(tp>0 && (tp-ask)<minDist) tp = ask + minDist; }
  else { if(sl>0 && (sl-ask)<minDist) sl = ask + minDist; if(tp>0 && (bid-tp)<minDist) tp = bid - minDist; }
  if(sl>0) sl = RoundToTick(sl); if(tp>0) tp = RoundToTick(tp);
}

// ===== Risk & Execution =====
double CalcLots(double slPrice,bool isBuy){
  // 1) Fixed-lot mode
  if(UseFixedLots){
    double step = SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_STEP);
    double vmin = SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_MIN);
    double vmax = SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_MAX);
    double lots = FixedLots;
    if(step<=0) step = 0.01;
    lots = MathMax(vmin, MathMin(vmax, MathFloor(lots/step)*step));
    return lots;
  }
  // 2) Risk-based mode (เดิม)
  double bal = AccountInfoDouble(ACCOUNT_BALANCE);
  double risk = bal*(RiskPercent/100.0);
  double price = isBuy? SymbolInfoDouble(InpSymbol,SYMBOL_ASK): SymbolInfoDouble(InpSymbol,SYMBOL_BID);
  double stopPts = MathAbs(price - slPrice)/pt; if(stopPts<=0) return SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_MIN);
  double tick_value = SymbolInfoDouble(InpSymbol,SYMBOL_TRADE_TICK_VALUE);
  double tick_size  = SymbolInfoDouble(InpSymbol,SYMBOL_TRADE_TICK_SIZE);
  double value_per_point_per_lot = (tick_value/tick_size)*pt; if(value_per_point_per_lot<=0) value_per_point_per_lot = 1.0;
  double lots = risk/(stopPts*value_per_point_per_lot);
  double step = SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_STEP);
  double vmin = SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_MIN);
  double vmax = SymbolInfoDouble(InpSymbol,SYMBOL_VOLUME_MAX);
  if(step<=0) step=0.01;
  lots = MathMax(vmin, MathMin(vmax, MathFloor(lots/step)*step));
  return lots;
}

double lot_step(double step){ if(step<=0.0) return 0.01; return step; }

void OpenPosition(ENUM_ORDER_TYPE type,double lots,double price,double sl,double tp,string comment){
  trade.SetExpertMagicNumber(Magic);
  trade.SetAsyncMode(false);
  trade.SetDeviationInPoints(20);
  EnsureValidStops(type, sl, tp);
  bool ok = (type==ORDER_TYPE_BUY) ? trade.Buy(lots,InpSymbol,0,sl,tp,comment)
                                   : trade.Sell(lots,InpSymbol,0,sl,tp,comment);
  if(!ok) Print("Order send failed: ",_LastError, " | sl=",DoubleToString(sl,symDigits)," tp=",DoubleToString(tp,symDigits));
}

void managePosition(){
  // ปรับ SL/BE/Trail ให้กับทุกออเดอร์หลัก และดูแล hedge แยก
  double worstProfit = 0.0; bool worstSet=false; long worstType=POSITION_TYPE_BUY; double worstLots=0.0;

  for(int i=0;i<PositionsTotal();i++){
    ulong ticket = PositionGetTicket(i);
    if(!PositionSelectByTicket(ticket)) continue;
    string sym = PositionGetString(POSITION_SYMBOL);
    int mg = (int)PositionGetInteger(POSITION_MAGIC);
    if(sym!=InpSymbol) continue;

    // --- จัดการ Hedge แยก ---
    if(mg == Magic+HedgeMagicOffset){
      double hp = PositionGetDouble(POSITION_PROFIT);
      if(hp>=HedgeCloseProfit){ trade.PositionClose(ticket); Print("[HEDGE] closed with profit."); }
      continue;
    }

    if(mg != Magic) continue; // เฉพาะออเดอร์หลัก

    long   type  = PositionGetInteger(POSITION_TYPE);
    double open  = PositionGetDouble(POSITION_PRICE_OPEN);
    double sl    = PositionGetDouble(POSITION_SL);
    double tp    = PositionGetDouble(POSITION_TP);
    double price = (type==POSITION_TYPE_BUY)? SymbolInfoDouble(InpSymbol,SYMBOL_BID) : SymbolInfoDouble(InpSymbol,SYMBOL_ASK);
    double profit= PositionGetDouble(POSITION_PROFIT);

    // เก็บโพสิชันที่แย่สุดเพื่อตัดสินใจเปิด hedge
    if(!worstSet || profit < worstProfit){ worstProfit=profit; worstSet=true; worstType=type; worstLots=PositionGetDouble(POSITION_VOLUME); }

    // Break-even
    if(UseBreakEven){
      if(type==POSITION_TYPE_BUY && price-open >= BE_TriggerPts*pt) sl = MathMax(sl, open);
      if(type==POSITION_TYPE_SELL && open-price >= BE_TriggerPts*pt) sl = MathMin(sl, open);
    }

    // Fractal trailing
    if(UseFractalTrail){
      double up = FindLastFractal(true); double dn = FindLastFractal(false);
      if(type==POSITION_TYPE_BUY && dn>0) sl = MathMax(sl, dn - EntryBufferPts*pt);
      if(type==POSITION_TYPE_SELL && up>0) sl = MathMin(sl, up + EntryBufferPts*pt);
    }

    EnsureValidStops((type==POSITION_TYPE_BUY)?ORDER_TYPE_BUY:ORDER_TYPE_SELL, sl, tp);
    if(!trade.PositionModify(ticket, sl, tp)) Print("Modify failed: ", _LastError, " | sl=",DoubleToString(sl,symDigits)," tp=",DoubleToString(tp,symDigits));
  }

  // === Hedge trigger โดยพิจารณาจากโพสิชันหลักที่ขาดทุนหนักสุด ===
  if(UseHedgeProtection && worstSet && worstProfit<=HedgeLossThreshold){
    if(FindHedgePositionIndex()==-1){
      OpenHedge(worstType, worstLots);
    }
  }
}
//+------------------------------------------------------------------+


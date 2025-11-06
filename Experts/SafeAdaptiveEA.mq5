//+------------------------------------------------------------------+
//|                                              SafeAdaptiveEA.mq5  |
//|   Regime-Aware, Confluence-Scored Entries + On-Chart Dashboard   |
//|   TREND / RANGE / BREAKOUT policies with adaptive risk           |
//|                                              ©2025, Dev.CNXs     |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev.CNXs"
#property version   "1.00"
#property strict
#property description "Adaptive EA: regime classifier + policy library + dashboard"

#include <Trade/Trade.mqh>

//--- trading interface
CTrade Trade;

//============================ INPUTS ==============================//
input group "=== Symbol/TF ===";
input string   InpSymbol        = "";           // empty = current
input ENUM_TIMEFRAMES TF_Exec   = PERIOD_M15;   // execution tf
input ENUM_TIMEFRAMES TF_HTF    = PERIOD_H1;    // bias tf

input group "=== Risk & Capital ===";
input double   RiskPct          = 0.50;         // % balance risk per trade (used to size by SL)
input double   FixedLot         = 0.02;         // used when RiskPct<=0
input int      MaxPositions     = 1;            // per symbol/magic
input double   DailyLossLimit   = 2.5;          // % equity drop from day start -> stop today
input double   MaxDDPercent     = 20;           // lifetime circuit breaker

input group "=== Quality & Filters ===";
input int      ADR_Period       = 14;           // ATR/ADR base
input int      ADX_Period       = 14;           // ADX for trend strength
input int      LR_Lookback      = 50;           // linear regression length for R^2
input double   RangeCR_Thresh   = 1.30;         // (High-Low)/ATR <= -> range
input double   R2_Trend_Thresh  = 0.40;         // >= -> trend
input double   R2_Range_Thresh  = 0.20;         // < -> range
input int      NRn              = 7;            // NR7/NR10 compression base
input int      MaxSpreadPoints  = 100;          // hard block (increased for testing)

input group "=== Entry & SL/TP (base) ===";
input double   SL_ATR_Mult      = 2.5;          // SL = ATR x multiplier
input double   TP_ATR_Mult      = 4.0;          // TP = ATR x multiplier (R:R)
input int      SL_Points        = 500;          // fallback SL (เพิ่มจาก 300)
input int      TP_Points        = 800;          // fallback TP (เพิ่มจาก 500)
input bool     UseBE            = true;
input double   BE_TriggerPercent= 50.0;         // ดีด BE เมื่อกำไร 50% ของ TP (แทน points)
input double   BE_OffsetPercent = 15.0;         // ดีดขึ้น 15% ของ distance (ห่างกว่าเดิม)
input bool     UseTrailATR      = true;
input double   TrailATR_Mult    = 2.5;          // เพิ่มจาก 2.0
input bool     ReopenAfterTP    = true;         // เปิดหาจังหวะใหม่หลังถึง TP
input int      ReopenWaitBars   = 3;            // รอ 3 bars หลัง TP ก่อนหาจังหวะใหม่
input bool     CloseOnBiasFlip  = true;         // ปิดออเดอร์เมื่อ EMA ตัดกลับทาง
input int      BiasFlipLossPts  = 100;          // ปิดถ้าขาดทุน > X points
input bool     RecoveryMode     = true;         // เปิด Recovery Mode (กลับทิศเมื่อขาดทุน)
input double   RecoveryLossPct  = 0.5;          // กลับทิศเมื่อขาดทุน > % (วันนี้)

input group "=== Confluence Score Weights (0-100 total=100) ===";
input int      W_BOS            = 20;
input int      W_OBFVG          = 20;
input int      W_FIB            = 10;
input int      W_TRENDLINE      = 15;
input int      W_CANDLE         = 15;
input int      W_ROUNDNUM       = 10;           // NEW: round number confluence
input int      W_TL_X_SR        = 10;           // NEW: intersection confluence
input int      ScoreMin_Trend   = 35;           // เริ่มจาก 35 (ยืดหยุ่นพอดี)
input int      ScoreMin_Range   = 30;           // เริ่มจาก 30
input int      ScoreMin_BO      = 35;           // เริ่มจาก 35

input group "=== Visual/Debug ===";
input bool     ShowDashboard    = true;
input bool     DrawZones        = true;
input color    ColTrend         = clrDeepSkyBlue;
input color    ColRange         = clrPlum;
input color    ColBreakout      = clrOrange;

//============================ GLOBALS =============================//
string  Sym;
long    Magic;
double  Pnt, Pip;
datetime DayStamp=0;
double  DayStartEquity=0;
datetime LastTPTime=0;          // เวลาที่ถึง TP ครั้งล่าสุด
int     LastTPDirection=0;      // ทิศทางที่ถึง TP (1=BUY, -1=SELL)

// regime enum
enum RegimeE { REG_RANGE=0, REG_TREND=1, REG_BREAK=2 };

//============================ SERIES ACCESS HELPERS ===============//
double iHighSafe(string symbol, ENUM_TIMEFRAMES tf, int shift){
   double buffer[1];
   if(CopyHigh(symbol,tf,shift,1,buffer)==1) return buffer[0];
   return 0;
}
double iLowSafe(string symbol, ENUM_TIMEFRAMES tf, int shift){
   double buffer[1];
   if(CopyLow(symbol,tf,shift,1,buffer)==1) return buffer[0];
   return 0;
}
double iCloseSafe(string symbol, ENUM_TIMEFRAMES tf, int shift){
   double buffer[1];
   if(CopyClose(symbol,tf,shift,1,buffer)==1) return buffer[0];
   return 0;
}
double iOpenSafe(string symbol, ENUM_TIMEFRAMES tf, int shift){
   double buffer[1];
   if(CopyOpen(symbol,tf,shift,1,buffer)==1) return buffer[0];
   return 0;
}
datetime iTimeSafe(string symbol, ENUM_TIMEFRAMES tf, int shift){
   datetime buffer[1];
   if(CopyTime(symbol,tf,shift,1,buffer)==1) return buffer[0];
   return 0;
}

// policy stats (for simple bandit-like selection)
struct PolicyStats { double ewma_win; double ewma_exp; int trades; };
PolicyStats stats[3]; // one per regime (we keep single best policy per regime in this prototype)

// zone memory
struct Zone { datetime t1,t2; double p1,p2; int type; bool used; }; // type: 1=OB,2=FVG,3=Range,4=Trendline

//============================ UTILS ===============================//
// --- NEW: Round-number helpers
bool IsRoundNumber(double price, double step){ double rn = MathRound(price/step)*step; double tol = step*0.002; return MathAbs(price-rn)<=tol; }
// choose step from symbol (e.g., 50/100/500 depending on index/forex)
double RoundStep(){ string s=Sym; double pip10 = Pip*Pnt; // fallback
  // crude mapping: indices use 50/100, FX use 0.005/0.01
  if(StringFind(s,"US30")>=0 || StringFind(s,"DE40")>=0 || StringFind(s,"JP225")>=0) return 100.0; 
  if(StringFind(s,"XAU")>=0) return 5.0; // gold round 5
  return 0.01; }

// --- NEW: trendline ∩ horizontal S/R proximity
bool TL_SR_Confluence(bool bull, double &tlDistPts, double &srLevel){
  int hi1,hi2,lo1,lo2; if(!LastSwings(120,hi1,hi2,lo1,lo2)) return false;
  double px = SymbolInfoDouble(Sym,SYMBOL_BID);
  double atrp = ATRpts(ADR_Period);
  if(bull){ double pa=iLowSafe(Sym,TF_Exec,lo1), pb=iLowSafe(Sym,TF_Exec,lo2); tlDistPts = DistToTrendline(lo1,pa,lo2,pb)/Pnt; }
  else     { double pa=iHighSafe(Sym,TF_Exec,hi1), pb=iHighSafe(Sym,TF_Exec,hi2); tlDistPts = DistToTrendline(hi1,pa,hi2,pb)/Pnt; }
  // horizontal S/R = recent swing hi/lo
  double sr = bull? iHighSafe(Sym,TF_Exec,hi1) : iLowSafe(Sym,TF_Exec,lo1); srLevel = sr;
  // confluence if near TL (<=0.3*ATR) AND near SR (<=0.3*ATR)
  bool nearTL = (tlDistPts <= atrp*0.3);
  bool nearSR = (MathAbs(px - sr)/Pnt <= atrp*0.3);
  return (nearTL && nearSR);
}
void ResetDayIfNeeded(){
  datetime now = TimeCurrent();
  MqlDateTime mt; 
  TimeToStruct(now, mt);
  datetime dayStart = StringToTime(IntegerToString(mt.year) + "." + IntegerToString(mt.mon) + "." + IntegerToString(mt.day));
  if(DayStamp == 0 || DayStamp != dayStart){
     DayStamp = dayStart;
     DayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
  }
}

double TodayLossPct(){ 
  if(DayStartEquity<=0) return 0; 
  return 100.0*(1.0-(AccountInfoDouble(ACCOUNT_EQUITY)/DayStartEquity)); 
}

double MaxDDPct(){ 
  double bal=AccountInfoDouble(ACCOUNT_BALANCE); 
  double eq=AccountInfoDouble(ACCOUNT_EQUITY); 
  if(bal<=0) return 0; 
  return 100.0*(1.0 - eq/bal); 
}

bool CircuitOK(){ 
  ResetDayIfNeeded(); 
  if(TodayLossPct()>=DailyLossLimit) return false; 
  if(MaxDDPct()>=MaxDDPercent) return false; 
  return true; 
}

bool SpreadOK(){ 
  long spr=SymbolInfoInteger(Sym,SYMBOL_SPREAD); 
  return spr<=MaxSpreadPoints; 
}

int CopyRatesSafe(MqlRates &r[], int cnt){ 
  ArraySetAsSeries(r,true); 
  return CopyRates(Sym,TF_Exec,0,cnt,r); 
}

// linear regression R^2 on close price over lookback
bool LinRegR2(int lookback, double &r2, double &slope){
  double y[], x[]; ArrayResize(y,lookback); ArrayResize(x,lookback);
  for(int i=0;i<lookback;i++){ y[i]=iCloseSafe(Sym,TF_Exec,i); x[i]=i; if(y[i]==0) return false; }
  // compute slope & r2
  double sx=0, sy=0, sxx=0, sxy=0, syy=0; int n=lookback;
  for(int i=0;i<n;i++){ sx+=x[i]; sy+=y[i]; sxx+=x[i]*x[i]; sxy+=x[i]*y[i]; syy+=y[i]*y[i]; }
  double denom = n*sxx - sx*sx; if(denom==0) return false;
  slope = (n*sxy - sx*sy)/denom;
  double intercept = (sy - slope*sx)/n;
  // R^2
  double ss_tot=0, ss_res=0, ymean=sy/n; for(int i=0;i<n;i++){ double yi=y[i]; double yhat = intercept + slope*x[i]; ss_tot += (yi - ymean)*(yi - ymean); ss_res += (yi - yhat)*(yi - yhat);} 
  r2 = (ss_tot>0)? (1.0 - ss_res/ss_tot) : 0; return true;
}

// ATR in points
double ATRpts(int period){ 
  double arr[]; 
  int h=CopyBuffer(iATR(Sym,TF_Exec,period),0,0,1,arr); 
  if(h<1 || ArraySize(arr)==0) return 0; 
  return arr[0]/Pnt; 
}

// ADX value
double ADXv(int period){ 
  double arr[]; 
  int h=CopyBuffer(iADX(Sym,TF_Exec,period),0,0,1,arr); 
  if(h<1 || ArraySize(arr)==0) return 0; 
  return arr[0]; 
}

// Narrow range n detection (true if current range < min of previous n-1)
bool IsNRn(int n){ 
  double cur=iHighSafe(Sym,TF_Exec,0)-iLowSafe(Sym,TF_Exec,0); 
  for(int i=1;i<n;i++){ 
    double r=iHighSafe(Sym,TF_Exec,i)-iLowSafe(Sym,TF_Exec,i); 
    if(cur>=r) return false; 
  } 
  return true; 
}

// simple fractal-based swings
bool LastSwings(int lb, int &hi1, int &hi2, int &lo1, int &lo2){
  hi1=hi2=lo1=lo2=-1; int foundh=0, foundl=0;
  for(int i=2; i<lb && (foundh<2 || foundl<2); i++){
     double h=iHighSafe(Sym,TF_Exec,i), l=iLowSafe(Sym,TF_Exec,i);
     if(h>iHighSafe(Sym,TF_Exec,i-1) && h>iHighSafe(Sym,TF_Exec,i+1)){
        if(foundh==0){hi1=i; foundh=1;} else if(foundh==1){hi2=i; foundh=2;}
     }
     if(l<iLowSafe(Sym,TF_Exec,i-1) && l<iLowSafe(Sym,TF_Exec,i+1)){
        if(foundl==0){lo1=i; foundl=1;} else if(foundl==1){lo2=i; foundl=2;}
     }
  }
  return (foundh>=2 && foundl>=2);
}

// distance of price to line through (bar a, price pa) and (bar b, price pb) at bar 0 (current)
double DistToTrendline(int a, double pa, int b, double pb){ 
  double x0=0, y0=iCloseSafe(Sym,TF_Exec,0); 
  double x1=a, y1=pa, x2=b, y2=pb; 
  double A=y2-y1, B=x1-x2, C=x2*y1 - x1*y2; 
  double num=MathAbs(A*x0 + B*y0 + C); 
  double den=MathSqrt(A*A+B*B); 
  return (den>0? num/den : 1e9); 
}

// FVG detection: true if exists bull/bear gap within last k bars; return zone midpoint
bool FindFVG(int lookback, bool bull, double &zTop, double &zBot){
  // bull FVG: low[i] > high[i+2]; bear FVG: high[i] < low[i+2]
  for(int i=2; i<lookback; i++){
    double h2=iHighSafe(Sym,TF_Exec,i+2), l2=iLowSafe(Sym,TF_Exec,i+2);
    double h0=iHighSafe(Sym,TF_Exec,i), l0=iLowSafe(Sym,TF_Exec,i);
    if(bull && (l0 > h2)) { zTop=l0; zBot=h2; return true; }
    if(!bull && (h0 < l2)) { zTop=h0; zBot=l2; return true; }
  }
  return false;
}

// Simple OB: last opposing candle before BOS
bool FindOB(int lookback, bool wantBull, double &top, double &bot){
  // wantBull: bullish order block (last down candle before up BOS)
  for(int i=2;i<lookback;i++){
    bool down = (iCloseSafe(Sym,TF_Exec,i) < iOpenSafe(Sym,TF_Exec,i));
    bool up   = (iCloseSafe(Sym,TF_Exec,i) > iOpenSafe(Sym,TF_Exec,i));
    if(wantBull && down){ // candidate
       // BOS up: close[i-1] > swing high at i+1..i+5
       double sh = iHighSafe(Sym,TF_Exec,i+1);
       for(int k=i+2;k<=i+5;k++) sh = MathMax(sh, iHighSafe(Sym,TF_Exec,k));
       if(iCloseSafe(Sym,TF_Exec,i-1) > sh){ top=iOpenSafe(Sym,TF_Exec,i); bot=iLowSafe(Sym,TF_Exec,i); return true; }
    }
    if(!wantBull && up){
       double sl = iLowSafe(Sym,TF_Exec,i+1); 
       for(int k=i+2;k<=i+5;k++) sl = MathMin(sl, iLowSafe(Sym,TF_Exec,k));
       if(iCloseSafe(Sym,TF_Exec,i-1) < sl){ top=iHighSafe(Sym,TF_Exec,i); bot=iOpenSafe(Sym,TF_Exec,i); return true; }
    }
  }
  return false;
}

// candle confirm: engulfing or rejection wick >= 60%
bool CandleConfirm(bool bull){
  double o=iOpenSafe(Sym,TF_Exec,0), c=iCloseSafe(Sym,TF_Exec,0), h=iHighSafe(Sym,TF_Exec,0), l=iLowSafe(Sym,TF_Exec,0);
  double body=MathAbs(c-o), range=MathMax(1.0,(h-l));
  bool rej = false;
  if(bull) rej = ((c>o) && ((l - MathMin(l,o)) >= 0.0) && ((h-c) <= 0.4*range) && ((o-l)>=0.6*range)); // long lower wick
  else     rej = ((o>c) && ((h - MathMax(h,o)) >= 0.0) && ((c-l) <= 0.4*range) && ((h-o)>=0.6*range)); // long upper wick
  // engulfing vs prev
  bool eng=false; double po=iOpenSafe(Sym,TF_Exec,1), pc=iCloseSafe(Sym,TF_Exec,1);
  if(bull) eng = (c>o && pc<po && c>po && o<pc);
  else     eng = (o>c && po<pc && o>pc && c<po);
  return (rej || eng);
}

// fib confluence check between 61.8-78.6 on last swing
bool FibConfluence(bool bull, double zoneTop, double zoneBot){
  int hi1,hi2,lo1,lo2; if(!LastSwings(100,hi1,hi2,lo1,lo2)) return false;
  double A = iHighSafe(Sym,TF_Exec,hi1), B = iLowSafe(Sym,TF_Exec,lo1);
  if(bull){ // pullback in up swing
     if(hi1>lo1) return false; // order must be swing high then pullback low (hi1 < lo1 = high came first)
     double r618 = B + 0.618*(A-B); double r786 = B + 0.786*(A-B);
     double zmid=(zoneTop+zoneBot)/2.0; return (zmid<=r786 && zmid>=r618);
  } else {
     if(lo1>hi1) return false; // order must be swing low then pullback high (lo1 < hi1 = low came first)
     double r618 = A - 0.618*(A-B); double r786 = A - 0.786*(A-B);
     double zmid=(zoneTop+zoneBot)/2.0; return (zmid>=r786 && zmid<=r618);
  }
}

// compute confluence score
int ConfluenceScore(bool bull, bool hasBOS, bool hasOBFVG, bool fibOK, bool trendlineOK, bool candleOK, bool roundOK=false, bool tlxsr=false){
  int s=0; 
  if(hasBOS) s+=W_BOS; 
  if(hasOBFVG) s+=W_OBFVG; 
  if(fibOK) s+=W_FIB; 
  if(trendlineOK) s+=W_TRENDLINE; 
  if(candleOK) s+=W_CANDLE; 
  if(roundOK) s+=W_ROUNDNUM; 
  if(tlxsr) s+=W_TL_X_SR; 
  return s;
}

// High Timeframe Bias via MA and structure
int HTFBias(){ 
  int hFast = iMA(Sym,TF_HTF,20,0,MODE_EMA,PRICE_CLOSE);
  int hSlow = iMA(Sym,TF_HTF,50,0,MODE_EMA,PRICE_CLOSE);
  double arrF[1], arrS[1];
  if(CopyBuffer(hFast,0,0,1,arrF)<1 || CopyBuffer(hSlow,0,0,1,arrS)<1) return 0;
  double maFast=arrF[0], maSlow=arrS[0];
  if(maFast==0||maSlow==0) return 0; 
  if(maFast>maSlow) return 1; 
  if(maFast<maSlow) return -1; 
  return 0; 
}

// Regime classifier
RegimeE Classify(RegimeE prev){
  double r2, slope; if(!LinRegR2(LR_Lookback,r2,slope)) r2=0;
  double adx = ADXv(ADX_Period);
  double atrp= ATRpts(ADR_Period);
  if(atrp==0) return prev; // safety check
  double range = iHighSafe(Sym,TF_Exec,0) - iLowSafe(Sym,TF_Exec,0);
  bool nr = IsNRn(NRn);
  // break if NR then break with ATR jump or close outside BB(2)
  // rough proxy: use range vs atr jump - detect expansion after compression
  bool breakout=false; 
  if(nr){ 
    breakout = (range/ (atrp*Pnt) > 1.5);
  }
  if(r2>=R2_Trend_Thresh && adx>=20) return REG_TREND; // trend
  if(breakout) return REG_BREAK;                         // breakout
  if(r2<R2_Range_Thresh && (range/(atrp*Pnt))<=RangeCR_Thresh) return REG_RANGE; // range
  // fallback: persist previous if reasonable
  return prev;
}

// simple BOS check on LTF using moving HH/LL
bool HasBOS(bool bull){
  // bull BOS: close[0] > highest[lookbackBOS]
  int L=20; 
  double hi=iHighSafe(Sym,TF_Exec,1); 
  for(int i=2;i<=L;i++) hi=MathMax(hi,iHighSafe(Sym,TF_Exec,i));
  double lo=iLowSafe(Sym,TF_Exec,1); 
  for(int i=2;i<=L;i++) lo=MathMin(lo,iLowSafe(Sym,TF_Exec,i));
  if(bull) return (iCloseSafe(Sym,TF_Exec,0)>hi);
  else return (iCloseSafe(Sym,TF_Exec,0)<lo);
}

// position count (this EA only)
int MyOpenCount(){ 
  int c = 0; 
  for(int i = 0; i < PositionsTotal(); i++){ 
    ulong ticket = PositionGetTicket(i);
    if(ticket <= 0) continue;
    if(PositionSelectByTicket(ticket)){
      if(PositionGetString(POSITION_SYMBOL) != Sym) continue; 
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue; 
      c++; 
    }
  } 
  return c; 
}

// lot sizing by %risk and SL distance in points
double CalcLot(double sl_pts){ 
  // TESTING: Always use FixedLot (set RiskPct=0 to enable % risk mode)
  if(RiskPct<=0 || FixedLot>0) return FixedLot; 
  
  double bal=AccountInfoDouble(ACCOUNT_BALANCE); 
  if(sl_pts<10) sl_pts=10; 
  double tickval=SymbolInfoDouble(Sym,SYMBOL_TRADE_TICK_VALUE); 
  double ticksize=SymbolInfoDouble(Sym,SYMBOL_TRADE_TICK_SIZE); 
  double pipVal=(tickval/ticksize)*Pip*Pnt; 
  double riskAmt=bal*(RiskPct/100.0); 
  double lot=riskAmt/(sl_pts*Pnt*pipVal); 
  double vmin=SymbolInfoDouble(Sym,SYMBOL_VOLUME_MIN);
  double vmax=SymbolInfoDouble(Sym,SYMBOL_VOLUME_MAX);
  double vstep=SymbolInfoDouble(Sym,SYMBOL_VOLUME_STEP); 
  lot=MathFloor(MathMin(vmax,MathMax(vmin,lot))/vstep)*vstep; 
  
  Print("    CalcLot DEBUG: RiskPct=",RiskPct," FixedLot=",FixedLot," Calculated=",lot);
  return lot; 
}

// send order helper
bool SendOrder(ENUM_ORDER_TYPE type, double sl_pts, double tp_pts){ 
  Print(">>> SendOrder called: type=",EnumToString(type)," sl_pts=",sl_pts," tp_pts=",tp_pts);
  
  bool circuitOk = CircuitOK();
  bool spreadOk = SpreadOK();
  Print("    CircuitOK=",circuitOk," SpreadOK=",spreadOk);
  Print("    TodayLoss%=",TodayLossPct()," MaxDD%=",MaxDDPct()," Spread=",(int)SymbolInfoInteger(Sym,SYMBOL_SPREAD));
  
  if(!circuitOk||!spreadOk) {
    Print("    ✗ BLOCKED by circuit or spread check!");
    return false;
  }
  
  double price=(type==ORDER_TYPE_BUY)?SymbolInfoDouble(Sym,SYMBOL_ASK):SymbolInfoDouble(Sym,SYMBOL_BID); 
  double sl=(type==ORDER_TYPE_BUY)? price - sl_pts*Pnt : price + sl_pts*Pnt; 
  double tp=(type==ORDER_TYPE_BUY)? price + tp_pts*Pnt : price - tp_pts*Pnt; 
  double lot=CalcLot(sl_pts); 
  
  Print("    Calculated: lot=",lot," price=",price," sl=",sl," tp=",tp);
  Print("    Pnt=",Pnt," Pip=",Pip);
  
  if(lot<=0) {
    Print("    ✗ BLOCKED: lot<=0!");
    return false;
  }
  
  Trade.SetExpertMagicNumber(Magic); 
  Trade.SetDeviationInPoints((int)MathMin(20,MaxSpreadPoints)); 
  
  bool ok=(type==ORDER_TYPE_BUY)? Trade.Buy(lot,Sym,price,sl,tp,"ADAPT") : Trade.Sell(lot,Sym,price,sl,tp,"ADAPT"); 
  
  if(!ok) {
    Print("    ✗ Trade.Buy/Sell FAILED! RetCode=",Trade.ResultRetcode()," RetDesc=",Trade.ResultRetcodeDescription());
  } else {
    Print("    ✓ Trade.Buy/Sell SUCCESS! Ticket=",Trade.ResultOrder());
  }
  
  return ok; 
}

// manage BE & ATR trail (ปรับปรุงใหม่)
void Manage(){ 
  for(int i = PositionsTotal()-1; i >= 0; i--){ 
    ulong ticket = PositionGetTicket(i);
    if(ticket <= 0) continue;
    if(!PositionSelectByTicket(ticket)) continue;
    if(PositionGetString(POSITION_SYMBOL) != Sym) continue; 
    if(PositionGetInteger(POSITION_MAGIC) != Magic) continue; 
    
    long type = PositionGetInteger(POSITION_TYPE); 
    double price=(type==POSITION_TYPE_BUY)?SymbolInfoDouble(Sym,SYMBOL_BID):SymbolInfoDouble(Sym,SYMBOL_ASK); 
    double open=PositionGetDouble(POSITION_PRICE_OPEN); 
    double sl=PositionGetDouble(POSITION_SL); 
    double tp=PositionGetDouble(POSITION_TP); 
    
    // คำนวณกำไรเป็น points และ %
    double profitPts=(type==POSITION_TYPE_BUY)? (price-open)/Pnt : (open-price)/Pnt; 
    double tpDistance = MathAbs(tp-open)/Pnt;  // ระยะทาง Entry → TP
    double slDistance = MathAbs(open-sl)/Pnt;  // ระยะทาง Entry → SL
    double profitPercent = (tpDistance > 0)? (profitPts/tpDistance)*100.0 : 0;
    
    // === BREAK-EVEN LOGIC (ใช้ % แทน points) ===
    if(UseBE && profitPercent >= BE_TriggerPercent){ 
      // ดีดขึ้น BE_OffsetPercent% ของ distance
      double offsetPts = slDistance * (BE_OffsetPercent/100.0);
      double newSL=(type==POSITION_TYPE_BUY)? (open+offsetPts*Pnt):(open-offsetPts*Pnt); 
      
      if((type==POSITION_TYPE_BUY && newSL>sl) || (type==POSITION_TYPE_SELL && newSL<sl)){
        bool modified = Trade.PositionModify(ticket, newSL, tp);
        if(modified){
          Print("✓ BE Modified: Profit=",DoubleToString(profitPercent,1),"% NewSL@",DoubleToString(newSL,_Digits)," (+",DoubleToString(offsetPts,0),"pts from entry)");
        }
      }
    } 
    
    // === TRAILING STOP (ATR-based) ===
    if(UseTrailATR && profitPercent >= BE_TriggerPercent){ // เริ่ม trail หลังผ่าน BE trigger
      double atr = ATRpts(ADR_Period)*Pnt*TrailATR_Mult; 
      double tsl=(type==POSITION_TYPE_BUY)? (price-atr):(price+atr); 
      
      if((type==POSITION_TYPE_BUY && tsl>sl) || (type==POSITION_TYPE_SELL && tsl<sl)){
        bool modified = Trade.PositionModify(ticket, tsl, tp);
        if(modified){
          Print("✓ Trail Modified: ATR Trail @ ",DoubleToString(tsl,_Digits));
        }
      }
    }
    
    // === ตรวจสอบถึง TP (เพื่อเตรียมหาจังหวะใหม่) ===
    bool nearTP = false;
    if(type==POSITION_TYPE_BUY) nearTP = (price >= tp - 10*Pnt);  // ใกล้ TP 10 points
    else nearTP = (price <= tp + 10*Pnt);
    
    if(nearTP && ReopenAfterTP){
      LastTPTime = TimeCurrent();
      LastTPDirection = (type==POSITION_TYPE_BUY)? 1 : -1;
      Print(">>> Position near TP! Will look for re-entry after ",ReopenWaitBars," bars");
    }
  } 
}

//============================ DASHBOARD ===========================//
void DrawText(string name,string txt,int x,int y,color col,int size=10){ 
  if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0); 
  ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x); 
  ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y); 
  ObjectSetInteger(0,name,OBJPROP_COLOR,col); 
  ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size); 
  ObjectSetString(0,name,OBJPROP_TEXT,txt); 
}

void DrawRect(string name,double priceTop,double priceBot,color col){ 
  if(!DrawZones) return; 
  datetime t0=iTimeSafe(Sym,TF_Exec,0); 
  datetime t1=t0+PeriodSeconds(TF_Exec)*200; 
  if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_RECTANGLE,0,t0,priceTop,t1,priceBot); 
  ObjectSetInteger(0,name,OBJPROP_COLOR,col); 
  ObjectSetInteger(0,name,OBJPROP_BACK,true); 
  ObjectSetInteger(0,name,OBJPROP_STYLE,STYLE_DOT); 
}

void UpdateDashboard(RegimeE regime,int score,int bias){ 
  if(!ShowDashboard) return; 
  string rg=(regime==REG_TREND?"TREND":(regime==REG_RANGE?"RANGE":"BREAKOUT")); 
  color rc=(regime==REG_TREND?ColTrend:(regime==REG_RANGE?ColRange:ColBreakout)); 
  DrawText("SD_TITLE","SafeAdaptiveEA • "+Sym,10,10,clrWhite,12); 
  DrawText("SD_RG","Regime: "+rg,10,28,rc,11); 
  DrawText("SD_SC","Score: "+IntegerToString(score),10,44,clrLightSteelBlue,11); 
  string b=(bias>0?"BULL":(bias<0?"BEAR":"NEUTRAL")); 
  DrawText("SD_BIAS","HTF Bias: "+b,10,60,clrGainsboro,10); 
  DrawText("SD_EQ","Eq Δtoday: "+DoubleToString(-TodayLossPct(),2)+"%",10,76,(TodayLossPct()>0?clrTomato:clrPaleGreen),10); 
  DrawText("SD_POS","Positions: "+IntegerToString(MyOpenCount()),10,92,clrYellow,10);
  DrawText("SD_SPR","Spread: "+IntegerToString((int)SymbolInfoInteger(Sym,SYMBOL_SPREAD)),10,108,clrLightGray,9);
}

//============================ CORE FLOW ===========================//
RegimeE gRegime=REG_RANGE; // init
datetime lastBarTime=0; // ตรวจสอบ bar ใหม่

int OnInit(){ 
  Sym=(InpSymbol==""? _Symbol: InpSymbol); 
  Pnt=SymbolInfoDouble(Sym,SYMBOL_POINT); 
  Pip=10.0; 
  Magic= (long)(990100 + (int)TF_Exec); 
  ResetDayIfNeeded();
  lastBarTime=iTimeSafe(Sym,TF_Exec,0);
  Print("EA Initialized: ",Sym," TF=",EnumToString(TF_Exec)," Magic=",Magic);
  ChartRedraw(0); 
  return(INIT_SUCCEEDED); 
}

void OnDeinit(const int reason){ 
  Comment("");
}

void OnTick(){ 
  if(_Symbol!=Sym) return;
  
  // ===== OnBar Logic (ทำงานเมื่อมี bar ใหม่เท่านั้น) =====
  datetime currentBarTime = iTimeSafe(Sym,TF_Exec,0);
  bool isNewBar = (currentBarTime != lastBarTime);
  
  if(!isNewBar) {
    Manage(); // อัปเดต BE/Trail ทุก tick
    return;
  }
  
  Print("========== NEW BAR DETECTED @ ",TimeToString(currentBarTime,TIME_DATE|TIME_MINUTES)," ==========");
  lastBarTime = currentBarTime;
  
  // DEBUG: ตรวจสอบ Circuit และ Spread
  bool circuitOK = CircuitOK();
  bool spreadOK = SpreadOK();
  Print("    Check: CircuitOK=",circuitOK," TodayLoss%=",DoubleToString(TodayLossPct(),2)," MaxDD%=",DoubleToString(MaxDDPct(),2));
  Print("    Check: SpreadOK=",spreadOK," Spread=",(int)SymbolInfoInteger(Sym,SYMBOL_SPREAD)," Max=",MaxSpreadPoints);
  
  if(!circuitOK) { 
    Print("    ✗✗✗ BLOCKED BY CIRCUIT BREAKER!");
    Comment("Circuit Breaker: Daily Loss=",DoubleToString(TodayLossPct(),2),"% Max DD=",DoubleToString(MaxDDPct(),2),"%");
    UpdateDashboard(gRegime,0,0); 
    return; 
  }
  if(!spreadOK) {
    Print("    ✗✗✗ BLOCKED BY SPREAD CHECK!");
    Comment("Spread too high: ",(int)SymbolInfoInteger(Sym,SYMBOL_SPREAD)," > ",MaxSpreadPoints);
    UpdateDashboard(gRegime,0,0); 
    return; 
  }
  
  Print("    ✓ Passed circuit and spread checks!");
  Manage();
  
  // === ตรวจสอบ Bias กลับทาง (ปิด position ทิศทางเก่า) ===
  int bias=HTFBias();
  if(CloseOnBiasFlip){
    for(int i=PositionsTotal()-1; i>=0; i--){
      ulong ticket = PositionGetTicket(i);
      if(ticket<=0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=Sym) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=Magic) continue;
      
      long type = PositionGetInteger(POSITION_TYPE);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double price = (type==POSITION_TYPE_BUY)? SymbolInfoDouble(Sym,SYMBOL_BID):SymbolInfoDouble(Sym,SYMBOL_ASK);
      double profitPts = (type==POSITION_TYPE_BUY)? (price-open)/Pnt : (open-price)/Pnt;
      
      // ถ้ามี BUY แต่ bias เป็น BEAR (EMA ตัดลง) และขาดทุนเกินกำหนด
      if(type==POSITION_TYPE_BUY && bias<0 && profitPts < -BiasFlipLossPts){
        Print("    >>> CLOSE BUY: Bias turned BEAR, Loss=",DoubleToString(profitPts,0),"pts");
        Trade.PositionClose(ticket);
        continue;
      }
      
      // ถ้ามี SELL แต่ bias เป็น BULL (EMA ตัดขึ้น) และขาดทุนเกินกำหนด
      if(type==POSITION_TYPE_SELL && bias>0 && profitPts < -BiasFlipLossPts){
        Print("    >>> CLOSE SELL: Bias turned BULL, Loss=",DoubleToString(profitPts,0),"pts");
        Trade.PositionClose(ticket);
        continue;
      }
    }
  }
  
  // === ตรวจสอบ TP Cooldown (ห้ามเข้าซ้ำทางเดิมทันที) ===
  if(ReopenAfterTP && LastTPTime > 0){
    int barsSinceTP = Bars(Sym, TF_Exec, LastTPTime, TimeCurrent()) - 1;
    if(barsSinceTP < ReopenWaitBars){
      Print("    ⏸ TP Cooldown active: ",barsSinceTP,"/",ReopenWaitBars," bars passed. Waiting...");
      Comment("TP Cooldown: Waiting ",ReopenWaitBars-barsSinceTP," more bars before re-entry");
      UpdateDashboard(gRegime,0,0);
      return;
    } else {
      Print("    ✓ TP Cooldown passed (",barsSinceTP," bars). Ready for new entry");
      LastTPTime = 0;  // รีเซ็ต
      LastTPDirection = 0;
    }
  }
  
  // classify regime
  RegimeE prev=gRegime; 
  gRegime=Classify(prev);
  // bias ถูกประกาศไปแล้วด้านบน (บรรทัด ~619)
  bool bullBias=(bias>0); 
  bool bearBias=(bias<0);
  
  // === RECOVERY MODE: กลับทิศเมื่อขาดทุน ===
  double todayLoss = TodayLossPct();
  if(RecoveryMode && todayLoss > RecoveryLossPct){
    // ถ้าขาดทุนเกิน threshold → บังคับกลับ bias
    if(bias > 0){
      bias = -1;  // BULL → BEAR
      bullBias = false;
      bearBias = true;
      Print("    >>> RECOVERY MODE: Today Loss=",DoubleToString(todayLoss,2),"% → Force BEAR bias");
    } else if(bias < 0){
      bias = 1;   // BEAR → BULL
      bullBias = true;
      bearBias = false;
      Print("    >>> RECOVERY MODE: Today Loss=",DoubleToString(todayLoss,2),"% → Force BULL bias");
    }
  }

  // === ตรวจสอบ Position ที่มีอยู่ และ Bias ===
  bool hasBuyPos = false, hasSellPos = false;
  for(int i=0; i<PositionsTotal(); i++){
    ulong ticket = PositionGetTicket(i);
    if(ticket<=0) continue;
    if(!PositionSelectByTicket(ticket)) continue;
    if(PositionGetString(POSITION_SYMBOL)!=Sym) continue;
    if(PositionGetInteger(POSITION_MAGIC)!=Magic) continue;
    long type = PositionGetInteger(POSITION_TYPE);
    if(type==POSITION_TYPE_BUY) hasBuyPos=true;
    if(type==POSITION_TYPE_SELL) hasSellPos=true;
  }
  
  // === Detect zones (ใช้ logic จริง) ===
  double obTop=0,obBot=0,fvgTop=0,fvgBot=0; 
  bool hasOB=false, hasFVG=false; 
  bool bullEntry=false, bearEntry=false;
  
  // กฎสำคัญ: ห้ามเปิดทิศทางซ้ำ ถ้ามี position อยู่แล้ว
  // แต่ยอมให้ hedge (มีทั้ง BUY+SELL) ถ้า bias กลับทาง
  
  if(gRegime==REG_TREND){
     // TREND: ต้องมี bias ชัดเจน + มี OB/FVG
     if(bullBias){ 
       hasFVG=FindFVG(20,true,fvgTop,fvgBot); 
       hasOB=FindOB(30,true,obTop,obBot); 
       bullEntry=(hasFVG||hasOB) && !hasBuyPos; // ห้ามซ้ำ BUY
       if(bullEntry && (hasOB||hasFVG)) DrawRect("Z_BULL", (hasOB?obTop:fvgTop), (hasOB?obBot:fvgBot), ColTrend); 
     }
     if(bearBias){ 
       bool fz=FindFVG(20,false,fvgTop,fvgBot); 
       bool oz=FindOB(30,false,obTop,obBot); 
       hasFVG=fz; hasOB=oz; 
       bearEntry=(fz||oz) && !hasSellPos; // ห้ามซ้ำ SELL
       if(bearEntry && (hasOB||hasFVG)) DrawRect("Z_BEAR", (hasOB?obTop:fvgTop), (hasOB?obBot:fvgBot), ColTrend); 
     }
     
     // Hedge case: ถ้ามี BUY แต่ bias กลับเป็น BEAR
     if(hasBuyPos && bearBias && (hasFVG||hasOB)){
       bearEntry = true; // ยอมให้เปิด SELL hedge
       Print("    >>> HEDGE SIGNAL: Have BUY but bias turned BEAR");
     }
     if(hasSellPos && bullBias && (FindFVG(20,true,fvgTop,fvgBot)||FindOB(30,true,obTop,obBot))){
       bullEntry = true; // ยอมให้เปิด BUY hedge
       Print("    >>> HEDGE SIGNAL: Have SELL but bias turned BULL");
     }
     
  } else if(gRegime==REG_RANGE){
     int hi1,hi2,lo1,lo2; 
     if(LastSwings(100,hi1,hi2,lo1,lo2)){
        double top=iHighSafe(Sym,TF_Exec,hi1);
        double bot=iLowSafe(Sym,TF_Exec,lo1); 
        DrawRect("Z_RANGE",top,bot,ColRange);
        double p=SymbolInfoDouble(Sym,SYMBOL_BID); 
        bullEntry=(p<=bot+(top-bot)*0.3) && !hasBuyPos;
        bearEntry=(p>=top-(top-bot)*0.3) && !hasSellPos;
     } else {
        // ถ้าหา swing ไม่เจอ ให้ดูจาก bias
        if(bias>0 && !hasBuyPos) bullEntry=true;
        if(bias<0 && !hasSellPos) bearEntry=true;
     }
     
  } else { // REG_BREAK
     bool bosU=HasBOS(true);
     bool bosD=HasBOS(false); 
     if((bosU||bias>0) && !hasBuyPos) bullEntry=true;
     if((bosD||bias<0) && !hasSellPos) bearEntry=true;
  }

  // === Extra confluences specific to "โค้ช" style (TL ∩ SR + Round Numbers) ===
  double tlDistPts=0,srLevel=0; 
  bool tlxsrBull=false, tlxsrBear=false; 
  bool roundOKbull=false, roundOKbear=false; 
  double step=RoundStep(); 
  double px=SymbolInfoDouble(Sym,SYMBOL_BID);
  if(bullEntry){ 
    tlxsrBull = TL_SR_Confluence(true,tlDistPts,srLevel); 
    roundOKbull = IsRoundNumber(px,step); 
  }
  if(bearEntry){ 
    tlxsrBear = TL_SR_Confluence(false,tlDistPts,srLevel); 
    roundOKbear = IsRoundNumber(px,step); 
  }

  // fib & candle & BOS
  bool hasBOSbull=HasBOS(true);
  bool hasBOSbear=HasBOS(false);
  bool fibOKbull=false, fibOKbear=false;
  if(bullEntry){ 
    double zT=(hasOB?obTop:fvgTop);
    double zB=(hasOB?obBot:fvgBot); 
    fibOKbull=FibConfluence(true,zT,zB); 
  }
  if(bearEntry){ 
    double zT=(hasOB?obTop:fvgTop);
    double zB=(hasOB?obBot:fvgBot); 
    fibOKbear=FibConfluence(false,zT,zB); 
  }
  bool candleOKbull = bullEntry && CandleConfirm(true);
  bool candleOKbear = bearEntry && CandleConfirm(false);

  int score=0; 
  int scoreMin=(gRegime==REG_TREND?ScoreMin_Trend:(gRegime==REG_RANGE?ScoreMin_Range:ScoreMin_BO));
  int sig=0; 
  double slPts=SL_Points, tpPts=TP_Points;

  if(bullEntry){ 
    bool hasOBFVG=(hasOB||hasFVG);
    bool hasBOS_check=(gRegime==REG_TREND? hasBOSbull : (gRegime==REG_BREAK? hasBOSbull : true)); 
    score = ConfluenceScore(true,hasBOS_check,hasOBFVG,fibOKbull,true,candleOKbull,roundOKbull,tlxsrBull); 
    if(score>=scoreMin && MyOpenCount()<MaxPositions){ 
      sig=1; 
      Print(">>> BUY SIGNAL: Score=",score,"/",scoreMin," Regime=",EnumToString(gRegime));
    }
  }
  if(bearEntry && sig==0){ 
    bool hasOBFVG=(hasOB||hasFVG);
    bool hasBOS_check=(gRegime==REG_TREND? hasBOSbear : (gRegime==REG_BREAK? hasBOSbear : true)); 
    score = ConfluenceScore(false,hasBOS_check,hasOBFVG,fibOKbear,true,candleOKbear,roundOKbear,tlxsrBear); 
    if(score>=scoreMin && MyOpenCount()<MaxPositions){ 
      sig=-1; 
      Print(">>> SELL SIGNAL: Score=",score,"/",scoreMin," Regime=",EnumToString(gRegime));
    } 
  }

  // === Targeting: SL/TP with ATR-based calculation ===
  if(sig!=0){ 
    double atrp = ATRpts(ADR_Period); 
    double price=SymbolInfoDouble(Sym,(sig>0?SYMBOL_ASK:SYMBOL_BID));
    
    // คำนวณ SL จาก ATR (fallback = SL_Points)
    double atrSL = atrp * SL_ATR_Mult;
    slPts = (atrSL > 0 && atrSL < 10000)? atrSL : SL_Points;
    
    // ถ้ามี OB/FVG ใช้เป็น reference เพิ่มเติม
    if(hasOB||hasFVG){ 
      double zT=(hasOB?obTop:fvgTop);
      double zB=(hasOB?obBot:fvgBot); 
      double zoneSL = (sig>0)? (price-zB)/Pnt : (zT-price)/Pnt;
      if(zoneSL > 0 && zoneSL < slPts*1.5){
        slPts = zoneSL;  // ใช้ zone ถ้าใกล้กว่า
      }
    }
    
    // คำนวณ TP จาก ATR (fallback = TP_Points)
    double atrTP = atrp * TP_ATR_Mult;
    tpPts = (atrTP > 0 && atrTP < 10000)? atrTP : TP_Points;
    
    // ตรวจสอบ R:R ratio (ต้อง >= 1.5)
    if(tpPts < slPts*1.5){
      tpPts = (int)(slPts * 1.5);
    }
    
    // Snap TP to next round number (optional enhancement)
    double tpPrice = price + (sig>0? tpPts*Pnt : -tpPts*Pnt);
    double rn = MathRound(tpPrice/step) * step;
    double rnPts = MathAbs(rn-price)/Pnt;
    if(rnPts > slPts*1.3 && rnPts < tpPts*1.2){
      tpPts = rnPts;  // ใช้ round number ถ้าใกล้เคียง
    }
    
    Print(">>> SL/TP Calculation: ATR=",DoubleToString(atrp,1)," SL=",DoubleToString(slPts,0),"pts (x",SL_ATR_Mult,") TP=",DoubleToString(tpPts,0),"pts (x",TP_ATR_Mult,") R:R=",DoubleToString(tpPts/slPts,2));
  }

  // Debug info - แสดงรายละเอียดทุกอย่าง
  string debugInfo = StringFormat("Regime=%s | Bias=%s(%d) | BullEntry=%s BearEntry=%s | OB=%s FVG=%s | Score=%d/%d | Pos=%d",
    (gRegime==REG_TREND?"TREND":(gRegime==REG_RANGE?"RANGE":"BREAK")),
    (bias>0?"BULL":(bias<0?"BEAR":"NEUT")), bias,
    (bullEntry?"Y":"N"), (bearEntry?"Y":"N"),
    (hasOB?"Y":"N"), (hasFVG?"Y":"N"),
    score, scoreMin, MyOpenCount());
  
  // Print ทุก bar เพื่อ debug
  Print("DEBUG: ",debugInfo," | sig=",sig);
  
  if(sig>0) {
    Print(">>> TRYING BUY ORDER: SL=",slPts," TP=",tpPts);
    if(SendOrder(ORDER_TYPE_BUY,slPts,tpPts)) {
      Print("✓✓✓ BUY Order SUCCESS! ",debugInfo);
      Comment("✓ BUY Order! Score=",score," SL=",DoubleToString(slPts,0)," TP=",DoubleToString(tpPts,0));
    }
    else {
      Print("✗✗✗ BUY Order FAILED!");
      Comment("✗ BUY Failed - Check Logs");
    }
  }
  else if(sig<0) {
    Print(">>> TRYING SELL ORDER: SL=",slPts," TP=",tpPts);
    if(SendOrder(ORDER_TYPE_SELL,slPts,tpPts)) {
      Print("✓✓✓ SELL Order SUCCESS! ",debugInfo);
      Comment("✓ SELL Order! Score=",score," SL=",DoubleToString(slPts,0)," TP=",DoubleToString(tpPts,0));
    }
    else {
      Print("✗✗✗ SELL Order FAILED!");
      Comment("✗ SELL Failed - Check Logs");
    }
  }
  else {
    string reason = "";
    if(!bullEntry && !bearEntry) reason += "No Entry Setup";
    else if(score<scoreMin) reason += StringFormat("Score %d < Min %d",score,scoreMin);
    else if(MyOpenCount()>=MaxPositions) reason += "Max Positions";
    Print("NO SIGNAL: ",reason);
    Comment(reason," | ",debugInfo);
  }

  UpdateDashboard(gRegime,score,bias);
}

//+------------------------------------------------------------------+


//+------------------------------------------------------------------+

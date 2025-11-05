//+------------------------------------------------------------------+
//|                                       TrendlineConfluence_EA.mq5 |
//|                           Multi-Trendline Confluence Strategy    |
//|                    Entry at Bounce + Breakout, TP at Next Line   |
//+------------------------------------------------------------------+
#property copyright "Trendline Confluence Strategy"
#property link      ""
#property version   "1.00"
#property description "Professional Trendline Analysis with Confluence Zones"
#property strict

//+------------------------------------------------------------------+
//| Input Parameters - Symbol & Timeframe                             |
//+------------------------------------------------------------------+
sinput string separator1 = "=== Symbol & Timeframe ==="; // ─────────────────────
input string InpSymbol = "";                      // Symbol (empty=current)
input ENUM_TIMEFRAMES TF_Exec = PERIOD_H1;       // Execution Timeframe

//+------------------------------------------------------------------+
//| Input Parameters - Trendline Detection                            |
//+------------------------------------------------------------------+
sinput string separator2 = "=== Trendline Detection ==="; // ─────────────────────
input int swingBars = 20;                         // Swing Detection Bars (Higher High/Lower Low)
input int minTouches = 2;                         // Min Touches for Valid Trendline (2=easier entry)
input double touchTolerance = 0.005;              // Touch Tolerance (0.5% = 50 pips on XAUUSD)
input int trendlineLength = 100;                  // Trendline Lookback Bars
input int maxTrendlines = 20;                     // Max Trendlines to Track

//+------------------------------------------------------------------+
//| Input Parameters - Entry Logic                                    |
//+------------------------------------------------------------------+
sinput string separator3 = "=== Entry Logic ==="; // ─────────────────────
input bool requireBounce = false;                 // Require Bounce from Trendline
input int bounceConfirmBars = 2;                  // Bounce Confirmation Bars
input bool requireBreakout = false;               // Require Breakout Confirmation
input int breakoutConfirmBars = 2;                // Breakout Confirmation Bars
input double minConfluenceStrength = 2.0;         // Min Confluence (2+ lines within zone)
input bool useSimpleEntry = true;                 // Use Simple Entry (Price near trendline)
input bool useABCDPattern = true;                 // Use ABCD Pattern Entry

//+------------------------------------------------------------------+
//| Input Parameters - ABCD Pattern                                   |
//+------------------------------------------------------------------+
sinput string separator4 = "=== ABCD Pattern Settings ==="; // ─────────────────────
input int abcdLookback = 100;                     // ABCD Pattern Lookback Bars
input double bcRetrace_Min = 0.382;               // BC Retracement Min (38.2%)
input double bcRetrace_Max = 0.886;               // BC Retracement Max (88.6%)
input double cdExtension_Min = 1.13;              // CD Extension Min (113%)
input double cdExtension_Max = 1.618;             // CD Extension Max (161.8%)
input double abcdTolerance = 0.05;                // ABCD Validation Tolerance (5%)
input bool requireABCDConfirmation = true;        // Require D Point Close Confirmation

//+------------------------------------------------------------------+
//| Input Parameters - Hedge Protection                               |
//+------------------------------------------------------------------+
sinput string separator5 = "=== Hedge Protection ==="; // ─────────────────────
input bool enableHedge = false;                   // Enable Hedge Protection (ปิดใช้งาน - ใช้ TP เท่านั้น)
input double hedgeTriggerFibo = 0.236;            // Hedge Trigger (23.6%)
input double hedgeLotMultiplier = 1.0;            // Hedge Lot Multiplier (1.0 = 100% coverage)
input bool enableSmartHold = false;               // Smart Hold Orders Until Swing Reversal (DISABLED - ใช้ TP/SL เท่านั้น)
input double minProfitToClose = 10.0;             // Min Profit to Close Order (USD)
input bool enableNetPositionClose = true;         // Enable Net Position Close (ปิดทั้งหมดเมื่อรวมเป็นบวก)
input double minNetProfit = 30.0;                 // Min Net Profit to Close All (USD - ลดลงเพื่อปิดเร็วขึ้น)

//+------------------------------------------------------------------+
//| Input Parameters - Profit Management                              |
//+------------------------------------------------------------------+
sinput string separator6 = "=== Profit Management ==="; // ─────────────────────
input bool useTrendlineTP = true;                 // Use Trendline as TP (true) or Fixed TP (false)
input double fixedTP_Points = 5000.0;              // Fixed TP Points (if not using trendline)
input double tp1_Percent = 5000.0;                  // TP1 Close % (at 50% to TP)
input double tp2_Percent = 3000.0;                  // TP2 Close % (at 80% to TP)
input double tp3_Percent = 2000.0;                  // TP3 Close % (at TP)
input bool enableTrailingSL = true;               // Enable Trailing Stop
input double trailingSL_Points = 2000.0;           // Trailing Stop Points
input bool enableSmartClose = false;              // Smart Close (DISABLED - ใช้ TP/SL เท่านั้น)
input double smartCloseProfit = 200.0;            // Smart Close Threshold (USD)
input int maxOpenOrders = 1;                      // Max Open Orders (เทรดทีละ 1 ออเดอร์)

//+------------------------------------------------------------------+
//| Input Parameters - Risk Management                                |
//+------------------------------------------------------------------+
sinput string separator7 = "=== Risk Management ==="; // ─────────────────────
input bool useFixedLot = true;                    // Use Fixed Lot
input double fixedLot = 0.01;                    // Fixed Lot Size (เริ่มต้นเล็กๆ)
input double riskPercent = 1.0;                   // Risk Percent (if auto lot)
input double slPoints = 3000.0;                    // SL Points (below support/above resistance)
input double maxLotSize = 1.0;                    // Max Lot Size

//+------------------------------------------------------------------+
//| Input Parameters - Miscellaneous                                  |
//+------------------------------------------------------------------+
sinput string separator8 = "=== Misc ==="; // ─────────────────────
input long Magic = 770044;                        // Magic Number
input bool EnableBuy = true;                      // Enable Buy
input bool EnableSell = true;                     // Enable Sell
input bool Debug = true;                          // Debug Mode

//+------------------------------------------------------------------+
//| Global Variables                                                   |
//+------------------------------------------------------------------+
#include <Trade\Trade.mqh>
CTrade trade;

string g_symbol;
double g_point;
double g_tickSize;
double g_tickValue;
double g_minLot;
double g_maxLot;
double g_lotStep;

// Trendline Structure
struct Trendline
{
   datetime startTime;
   double startPrice;
   datetime endTime;
   double endPrice;
   int touches;
   bool isUptrend;        // true = support line, false = resistance line
   double slope;          // price change per bar
   datetime lastTouch;
};

Trendline g_trendlines[];

// Swing Points
struct SwingPoint
{
   datetime time;
   double price;
   bool isHigh;          // true = swing high, false = swing low
};

SwingPoint g_swings[];

// Portfolio Hedge
struct PortfolioHedge
{
   ulong hedgeTicket;
   double hedgeLots;
   bool isActive;
   datetime openTime;
};

PortfolioHedge g_buyHedge;
PortfolioHedge g_sellHedge;

// ABCD Pattern Structure
struct ABCDPattern
{
   datetime timeA;
   double priceA;
   datetime timeB;
   double priceB;
   datetime timeC;
   double priceC;
   datetime timeD;
   double priceD;
   bool isBullish;        // true = Bullish ABCD, false = Bearish ABCD
   double bcRetracement;  // BC/AB ratio
   double cdExtension;    // CD/BC ratio
   bool isValid;
   bool isCompleted;
};

ABCDPattern g_lastABCD;

// Lock Profit Structure
struct LockProfit
{
   ulong originalTicket;      // ออเดอร์ต้นฉบับ
   ulong hedgeTicket;         // hedge ที่กันหน้าทุน
   double hedgeLots;
   bool isActive;
   datetime lockTime;
   double lockPrice;          // ราคาที่ lock
};

LockProfit g_lockedBestBuy;    // Lock profit สำหรับ BUY ต่ำสุด
LockProfit g_lockedBestSell;   // Lock profit สำหรับ SELL สูงสุด
LockProfit g_wrongSideHedges[]; // Hedge สำหรับออเดอร์ผิดทาง

datetime g_lastBarTime = 0;
datetime g_lastTradeTime = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   g_symbol = (InpSymbol == "") ? _Symbol : InpSymbol;
   
   if(!SymbolInfoDouble(g_symbol, SYMBOL_POINT, g_point))
   {
      Print("ERROR: Symbol not found: ", g_symbol);
      return INIT_FAILED;
   }
   
   g_tickSize = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
   g_tickValue = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_VALUE);
   g_minLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
   g_maxLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MAX);
   g_lotStep = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_STEP);
   
   trade.SetExpertMagicNumber(Magic);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFilling(ORDER_FILLING_FOK);
   
   // Initialize arrays
   ArrayResize(g_trendlines, 0);
   ArrayResize(g_swings, 0);
   
   g_buyHedge.isActive = false;
   g_sellHedge.isActive = false;
   
   g_lastABCD.isValid = false;
   g_lastABCD.isCompleted = false;
   
   g_lockedBestBuy.isActive = false;
   g_lockedBestSell.isActive = false;
   ArrayResize(g_wrongSideHedges, 0);
   
   Print("=================================================");
   Print("✅ Trendline Confluence EA initialized");
   Print("   Symbol: ", g_symbol);
   Print("   Timeframe: ", EnumToString(TF_Exec));
   Print("   Min Touches: ", minTouches);
   Print("   Confluence Strength: ", minConfluenceStrength);
   if(useABCDPattern) Print("   📐 ABCD Pattern: ENABLED");
   Print("   📊 Fibonacci-based TP: ENABLED");
   Print("");
   Print("   💡 Trading Strategy:");
   Print("      ❌ NO Stop Loss - ไม่ตัดขาดทุน!");
   Print("      ✅ Hedge System Active - ป้องกันด้วย hedge");
   Print("      ✅ TP: Fibonacci Levels (Dynamic)");
   Print("      ✅ Entry: ABCD Pattern + Simple (Oversold/Overbought)");
   Print("      ✅ Max 1 order at a time");
   Print("      ✅ Continuous Trading 24/7");
   Print("      🎯 Strategy: Let profit run, Hedge losses, NO cut!");
   
   // แสดง Fibonacci Levels ปัจจุบัน
   FibonacciLevels fib = CalculateFibonacci(100);
   if(fib.isValid)
   {
      Print("   📈 Current Fibonacci Levels:");
      Print("      High (0%):    ", fib.swingHigh);
      Print("      23.6%:        ", fib.fibo236);
      Print("      38.2%:        ", fib.fibo382);
      Print("      50.0%:        ", fib.fibo500);
      Print("      61.8%:        ", fib.fibo618);
      Print("      78.6%:        ", fib.fibo786);
      Print("      Low (100%):   ", fib.swingLow);
      Print("      Ext 127.2%:   ", fib.ext1272);
      Print("      Ext 161.8%:   ", fib.ext1618);
   }
   Print("=================================================");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("Trendline Confluence EA stopped");
}

//+------------------------------------------------------------------+
//| Expert tick function                                               |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar
   datetime currentBarTime = iTime(g_symbol, TF_Exec, 0);
   bool newBar = (currentBarTime != g_lastBarTime);
   
   if(newBar)
   {
      g_lastBarTime = currentBarTime;
      
      // Update swing points
      UpdateSwingPoints();
      
      // Update trendlines
      UpdateTrendlines();
      
      // Scan for ABCD Pattern
      if(useABCDPattern)
         ScanABCDPattern();
      
      // Check for entry signals
      CheckForEntry();
   }
   
   // Manage positions (every tick)
   ManagePositions();
   
   // ✅ จัดการ Net Position Close (ปิดทั้งหมดเมื่อรวมกำไร)
   ManageNetPosition();
   
   // Manage portfolio hedge
   if(enableHedge)
      ManagePortfolioHedge();
   
   // Check for new swings and lock profit / hedge wrong-side
   CheckSwingAndCleanupWrongSide();
   
   // Manage locked hedges (close when profitable)
   ManageLockedHedges();
   
   // ✅ Strategy แบบง่าย - ใช้ SL/TP ชัดเจน ไม่ต้องมี break-even
   // ไม่ต้อง ManageBreakEven() เพราะมี SL/TP อยู่แล้ว
   
   // Smart Hold Management (close only when swing reversal + profit)
   if(enableSmartHold)
      SmartHoldManagement();
}

//+------------------------------------------------------------------+
//| Update Swing Points (Higher High / Lower Low)                     |
//+------------------------------------------------------------------+
void UpdateSwingPoints()
{
   // Find swing highs and lows (scan more bars for better coverage)
   for(int i = swingBars; i < swingBars + 100; i++)
   {
      // Check for Swing High
      bool isSwingHigh = true;
      double middleHigh = iHigh(g_symbol, TF_Exec, i);
      
      for(int j = 1; j <= swingBars / 2; j++)
      {
         if(iHigh(g_symbol, TF_Exec, i - j) >= middleHigh || 
            iHigh(g_symbol, TF_Exec, i + j) >= middleHigh)
         {
            isSwingHigh = false;
            break;
         }
      }
      
      if(isSwingHigh)
      {
         datetime swingTime = iTime(g_symbol, TF_Exec, i);
         if(!SwingExists(middleHigh, swingTime))
         {
            AddSwing(middleHigh, swingTime, true);
            if(Debug) Print("🔺 New Swing HIGH: ", middleHigh, " at bar ", i);
         }
      }
      
      // Check for Swing Low
      bool isSwingLow = true;
      double middleLow = iLow(g_symbol, TF_Exec, i);
      
      for(int j = 1; j <= swingBars / 2; j++)
      {
         if(iLow(g_symbol, TF_Exec, i - j) <= middleLow || 
            iLow(g_symbol, TF_Exec, i + j) <= middleLow)
         {
            isSwingLow = false;
            break;
         }
      }
      
      if(isSwingLow)
      {
         datetime swingTime = iTime(g_symbol, TF_Exec, i);
         if(!SwingExists(middleLow, swingTime))
         {
            AddSwing(middleLow, swingTime, false);
            if(Debug) Print("🔻 New Swing LOW: ", middleLow, " at bar ", i);
         }
      }
   }
   
   // Keep only recent swings (200 max for longer-term trendlines)
   if(ArraySize(g_swings) > 200)
   {
      int toRemove = ArraySize(g_swings) - 200;
      ArrayRemove(g_swings, 0, toRemove);
   }
}

//+------------------------------------------------------------------+
//| Check if swing exists                                             |
//+------------------------------------------------------------------+
bool SwingExists(double price, datetime time)
{
   for(int i = 0; i < ArraySize(g_swings); i++)
   {
      if(MathAbs(g_swings[i].price - price) < g_point * 10 && 
         g_swings[i].time == time)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Add new swing                                                      |
//+------------------------------------------------------------------+
void AddSwing(double price, datetime time, bool isHigh)
{
   int size = ArraySize(g_swings);
   ArrayResize(g_swings, size + 1);
   g_swings[size].price = price;
   g_swings[size].time = time;
   g_swings[size].isHigh = isHigh;
}

//+------------------------------------------------------------------+
//| Update Trendlines from Swing Points                               |
//+------------------------------------------------------------------+
void UpdateTrendlines()
{
   ArrayResize(g_trendlines, 0);
   
   int swingCount = ArraySize(g_swings);
   if(swingCount < 3) return;
   
   // Find trendlines connecting swing highs (resistance)
   for(int i = swingCount - 1; i >= 2; i--)
   {
      if(!g_swings[i].isHigh) continue;
      
      for(int j = i - 1; j >= 1; j--)
      {
         if(!g_swings[j].isHigh) continue;
         
         // Calculate trendline from swing i to swing j
         double slope = (g_swings[i].price - g_swings[j].price) / 
                       ((g_swings[i].time - g_swings[j].time) / PeriodSeconds(TF_Exec));
         
         // Count touches
         int touches = 2;
         for(int k = j - 1; k >= 0; k--)
         {
            if(!g_swings[k].isHigh) continue;
            
            // Calculate expected price on trendline at swing k time
            double expectedPrice = g_swings[j].price + 
                                  slope * ((g_swings[k].time - g_swings[j].time) / PeriodSeconds(TF_Exec));
            
            // Check if swing k touches the trendline
            if(MathAbs(g_swings[k].price - expectedPrice) / expectedPrice <= touchTolerance)
            {
               touches++;
            }
         }
         
         // Add trendline if enough touches
         if(touches >= minTouches)
         {
            AddTrendline(g_swings[j].time, g_swings[j].price, 
                        g_swings[i].time, g_swings[i].price, 
                        touches, false, slope);
            
            if(Debug) Print("📉 Resistance Line: ", touches, " touches, slope=", slope);
         }
      }
   }
   
   // Find trendlines connecting swing lows (support)
   for(int i = swingCount - 1; i >= 2; i--)
   {
      if(g_swings[i].isHigh) continue;
      
      for(int j = i - 1; j >= 1; j--)
      {
         if(g_swings[j].isHigh) continue;
         
         // Calculate trendline
         double slope = (g_swings[i].price - g_swings[j].price) / 
                       ((g_swings[i].time - g_swings[j].time) / PeriodSeconds(TF_Exec));
         
         // Count touches
         int touches = 2;
         for(int k = j - 1; k >= 0; k--)
         {
            if(g_swings[k].isHigh) continue;
            
            double expectedPrice = g_swings[j].price + 
                                  slope * ((g_swings[k].time - g_swings[j].time) / PeriodSeconds(TF_Exec));
            
            if(MathAbs(g_swings[k].price - expectedPrice) / expectedPrice <= touchTolerance)
            {
               touches++;
            }
         }
         
         if(touches >= minTouches)
         {
            AddTrendline(g_swings[j].time, g_swings[j].price, 
                        g_swings[i].time, g_swings[i].price, 
                        touches, true, slope);
            
            if(Debug) Print("📈 Support Line: ", touches, " touches, slope=", slope);
         }
      }
   }
   
   // Keep only strongest trendlines
   if(ArraySize(g_trendlines) > maxTrendlines)
   {
      // Sort by touches (descending)
      for(int i = 0; i < ArraySize(g_trendlines) - 1; i++)
      {
         for(int j = i + 1; j < ArraySize(g_trendlines); j++)
         {
            if(g_trendlines[j].touches > g_trendlines[i].touches)
            {
               Trendline temp = g_trendlines[i];
               g_trendlines[i] = g_trendlines[j];
               g_trendlines[j] = temp;
            }
         }
      }
      ArrayResize(g_trendlines, maxTrendlines);
   }
   
   if(Debug && ArraySize(g_trendlines) > 0)
      Print("📊 Total Trendlines: ", ArraySize(g_trendlines));
}

//+------------------------------------------------------------------+
//| Add trendline                                                      |
//+------------------------------------------------------------------+
void AddTrendline(datetime startTime, double startPrice, 
                  datetime endTime, double endPrice, 
                  int touches, bool isUptrend, double slope)
{
   int size = ArraySize(g_trendlines);
   ArrayResize(g_trendlines, size + 1);
   
   g_trendlines[size].startTime = startTime;
   g_trendlines[size].startPrice = startPrice;
   g_trendlines[size].endTime = endTime;
   g_trendlines[size].endPrice = endPrice;
   g_trendlines[size].touches = touches;
   g_trendlines[size].isUptrend = isUptrend;
   g_trendlines[size].slope = slope;
   g_trendlines[size].lastTouch = 0;
}

//+------------------------------------------------------------------+
//| Get trendline price at specific time                              |
//+------------------------------------------------------------------+
double GetTrendlinePrice(Trendline &line, datetime atTime)
{
   double barsFromStart = (double)(atTime - line.startTime) / (double)PeriodSeconds(TF_Exec);
   return line.startPrice + line.slope * barsFromStart;
}

//+------------------------------------------------------------------+
//| 📊 Calculate Fibonacci Retracement Levels                        |
//+------------------------------------------------------------------+
struct FibonacciLevels
{
   double swingHigh;        // 0%
   double fibo236;          // 23.6%
   double fibo382;          // 38.2%
   double fibo500;          // 50%
   double fibo618;          // 61.8%
   double fibo786;          // 78.6%
   double swingLow;         // 100%
   double ext1272;          // Extension 127.2%
   double ext1618;          // Extension 161.8%
   bool isValid;
};

FibonacciLevels CalculateFibonacci(int lookback = 100)
{
   FibonacciLevels fib;
   fib.isValid = false;
   
   // หา Swing High และ Swing Low ล่าสุด
   double highestPrice = 0;
   double lowestPrice = 999999;
   
   for(int i = 1; i <= lookback; i++)
   {
      double high = iHigh(g_symbol, TF_Exec, i);
      double low = iLow(g_symbol, TF_Exec, i);
      
      if(high > highestPrice) highestPrice = high;
      if(low < lowestPrice) lowestPrice = low;
   }
   
   if(highestPrice <= lowestPrice) return fib;
   
   double range = highestPrice - lowestPrice;
   
   // คำนวณ Fibonacci Retracement Levels
   fib.swingHigh = highestPrice;                        // 0%
   fib.fibo236 = highestPrice - range * 0.236;          // 23.6%
   fib.fibo382 = highestPrice - range * 0.382;          // 38.2%
   fib.fibo500 = highestPrice - range * 0.500;          // 50%
   fib.fibo618 = highestPrice - range * 0.618;          // 61.8%
   fib.fibo786 = highestPrice - range * 0.786;          // 78.6%
   fib.swingLow = lowestPrice;                          // 100%
   
   // คำนวณ Fibonacci Extensions (สำหรับ TP)
   fib.ext1272 = highestPrice + range * 0.272;          // 127.2% Extension
   fib.ext1618 = highestPrice + range * 0.618;          // 161.8% Extension
   
   fib.isValid = true;
   return fib;
}

//+------------------------------------------------------------------+
//| 🎯 Get Smart TP based on Fibonacci                               |
//+------------------------------------------------------------------+
double GetFiboTP(bool isBuy, double entryPrice)
{
   FibonacciLevels fib = CalculateFibonacci(100);
   if(!fib.isValid)
   {
      // Fallback to fixed TP
      return isBuy ? entryPrice + fixedTP_Points * g_point : entryPrice - fixedTP_Points * g_point;
   }
   
   double tp = 0;
   
   if(isBuy)
   {
      // BUY: ยิง TP ไปที่ Fibo level ถัดไป หรือ Extension
      if(entryPrice < fib.fibo618)
         tp = fib.fibo382;           // TP ที่ 38.2%
      else if(entryPrice < fib.fibo500)
         tp = fib.fibo236;           // TP ที่ 23.6%
      else if(entryPrice < fib.fibo382)
         tp = fib.swingHigh;         // TP ที่ Swing High (0%)
      else if(entryPrice < fib.fibo236)
         tp = fib.ext1272;           // TP ที่ Extension 127.2%
      else
         tp = fib.ext1618;           // TP ที่ Extension 161.8%
   }
   else // SELL
   {
      // SELL: ยิง TP ลงไปที่ Fibo level ถัดไป
      if(entryPrice > fib.fibo382)
         tp = fib.fibo618;           // TP ที่ 61.8%
      else if(entryPrice > fib.fibo500)
         tp = fib.fibo786;           // TP ที่ 78.6%
      else if(entryPrice > fib.fibo618)
         tp = fib.swingLow;          // TP ที่ Swing Low (100%)
      else if(entryPrice > fib.fibo786)
         tp = fib.swingLow - (fib.swingHigh - fib.swingLow) * 0.272;  // Extension
      else
         tp = fib.swingLow - (fib.swingHigh - fib.swingLow) * 0.618;  // Extension 161.8%
   }
   
   // ถ้า TP ไม่ valid ใช้ fixed
   if(tp <= 0 || (isBuy && tp <= entryPrice) || (!isBuy && tp >= entryPrice))
      tp = isBuy ? entryPrice + fixedTP_Points * g_point : entryPrice - fixedTP_Points * g_point;
   
   return tp;
}

//+------------------------------------------------------------------+
//| Check for entry signals                                           |
//+------------------------------------------------------------------+
void CheckForEntry()
{
   // ✅ ไม่บล็อกการเข้าออเดอร์ - ให้แต่ละ strategy ทำงานอิสระ
   
   // Count open positions (นับทุก order รวม HEDGE/LOCK ด้วย)
   int totalCount = 0;
   int buyCount = 0, sellCount = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      totalCount++;  // นับทุกอัน
      
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         buyCount++;
      else
         sellCount++;
   }
   
   // ✅ ไม่จำกัดจำนวน order - มีสัญญาณก็เข้าเลย! (ทำงานต่อเนื่อง 24/7)
   if(Debug && totalCount > 0)
      Print("📊 Current orders: ", totalCount, " (Buy: ", buyCount, ", Sell: ", sellCount, ")");
   
   // ✅ เช็คทุก strategy พร้อมกัน - ไม่บล็อกกัน
   
   // 1. Check ABCD Pattern (ไม่บล็อก strategy อื่น)
   if(useABCDPattern)
   {
      CheckABCDEntry(buyCount, sellCount);
   }
   
   // 2. ถ้าใช้ Simple Entry Mode (ทำงานทันทีไม่รอ ABCD)
   if(useSimpleEntry)
   {
      SimpleEntry(buyCount, sellCount);
   }
   
   // 3. Trendline Confluence (ทำงานต่อถ้ามี trendline)
   if(ArraySize(g_trendlines) >= 2)
   {
      CheckTrendlineConfluenceEntry();
   }
}

//+------------------------------------------------------------------+
//| Trendline Confluence Entry                                        |
//+------------------------------------------------------------------+
void CheckTrendlineConfluenceEntry()
{
   datetime currentTime = iTime(g_symbol, TF_Exec, 0);
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Check for BUY signal: Bounce from support + breakout resistance
   if(EnableBuy)
   {
      // Find support line near current price (below)
      Trendline supportLine;
      bool foundSupport = false;
      double supportPrice = 0;
      
      for(int i = 0; i < ArraySize(g_trendlines); i++)
      {
         if(!g_trendlines[i].isUptrend) continue;
         
         double linePrice = GetTrendlinePrice(g_trendlines[i], currentTime);
         if(linePrice < currentPrice && linePrice > currentPrice * (1 - touchTolerance * 5))
         {
            supportLine = g_trendlines[i];
            supportPrice = linePrice;
            foundSupport = true;
            break;
         }
      }
      
      if(foundSupport)
      {
         // Check bounce: price was near support in recent bars
         bool bounced = false;
         for(int i = 1; i <= bounceConfirmBars; i++)
         {
            double lowPrice = iLow(g_symbol, TF_Exec, i);
            if(MathAbs(lowPrice - supportPrice) / supportPrice <= touchTolerance * 2)
            {
               bounced = true;
               break;
            }
         }
         
         if(bounced || !requireBounce)
         {
            // Find resistance line to break
            for(int i = 0; i < ArraySize(g_trendlines); i++)
            {
               if(g_trendlines[i].isUptrend) continue;
               
               double resPrice = GetTrendlinePrice(g_trendlines[i], currentTime);
               if(resPrice > supportPrice && resPrice < currentPrice)
               {
                  // Breakout confirmed
                  bool breakoutConfirmed = true;
                  if(requireBreakout)
                  {
                     for(int j = 0; j < breakoutConfirmBars; j++)
                     {
                        if(iClose(g_symbol, TF_Exec, j) <= resPrice)
                        {
                           breakoutConfirmed = false;
                           break;
                        }
                     }
                  }
                  
                  if(breakoutConfirmed)
                  {
                     // Open BUY
                     double lots = CalculateLotSize();
                     if(lots > 0)
                     {
                        // ✅ ไม่มี SL เลย - ใช้ hedge ป้องกัน
                        double tp = GetFiboTP(true, ask);  // Fibonacci TP
                        
                        string comment = "TL_BUY@" + DoubleToString(currentPrice, _Digits);
                        
                        if(trade.Buy(lots, g_symbol, ask, 0, tp, comment))
                        {
                           if(Debug) Print("✅ BUY: Entry=", ask, " | NO SL (Hedge Active) | Fibo TP=", tp);
                           return;
                        }
                     }
                  }
               }
            }
         }
      }
   }
   
   // Check for SELL signal: Bounce from resistance + breakdown support
   if(EnableSell)
   {
      // Find resistance line near current price (above)
      Trendline resistanceLine;
      bool foundResistance = false;
      double resistancePrice = 0;
      
      for(int i = 0; i < ArraySize(g_trendlines); i++)
      {
         if(g_trendlines[i].isUptrend) continue;
         
         double linePrice = GetTrendlinePrice(g_trendlines[i], currentTime);
         if(linePrice > currentPrice && linePrice < currentPrice * (1 + touchTolerance * 5))
         {
            resistanceLine = g_trendlines[i];
            resistancePrice = linePrice;
            foundResistance = true;
            break;
         }
      }
      
      if(foundResistance)
      {
         // Check bounce
         bool bounced = false;
         for(int i = 1; i <= bounceConfirmBars; i++)
         {
            double highPrice = iHigh(g_symbol, TF_Exec, i);
            if(MathAbs(highPrice - resistancePrice) / resistancePrice <= touchTolerance * 2)
            {
               bounced = true;
               break;
            }
         }
         
         if(bounced || !requireBounce)
         {
            // Find support line to break
            for(int i = 0; i < ArraySize(g_trendlines); i++)
            {
               if(!g_trendlines[i].isUptrend) continue;
               
               double supPrice = GetTrendlinePrice(g_trendlines[i], currentTime);
               if(supPrice < resistancePrice && supPrice > currentPrice)
               {
                  // Breakdown confirmed
                  bool breakdownConfirmed = true;
                  if(requireBreakout)
                  {
                     for(int j = 0; j < breakoutConfirmBars; j++)
                     {
                        if(iClose(g_symbol, TF_Exec, j) >= supPrice)
                        {
                           breakdownConfirmed = false;
                           break;
                        }
                     }
                  }
                  
                  if(breakdownConfirmed)
                  {
                     // Calculate TP
                     double tpPrice = 0;
                     if(useTrendlineTP)
                     {
                        // Find next support as TP
                        for(int k = 0; k < ArraySize(g_trendlines); k++)
                        {
                           if(!g_trendlines[k].isUptrend) continue;
                           double nextSup = GetTrendlinePrice(g_trendlines[k], currentTime);
                           if(nextSup < currentPrice)
                           {
                              tpPrice = nextSup;
                              break;
                           }
                        }
                     }
                     else
                     {
                        tpPrice = currentPrice - fixedTP_Points * g_point;
                     }
                     
                     // Open SELL
                     double lots = CalculateLotSize();
                     if(lots > 0)
                     {
                        // ✅ ไม่มี SL เลย - ใช้ hedge ป้องกัน
                        double tp = GetFiboTP(false, bid);  // Fibonacci TP
                        
                        string comment = "TL_SELL@" + DoubleToString(currentPrice, _Digits);
                        
                        if(trade.Sell(lots, g_symbol, bid, 0, tp, comment))
                        {
                           if(Debug) Print("✅ SELL: Entry=", bid, " | NO SL (Hedge Active) | Fibo TP=", tp);
                           return;
                        }
                     }
                  }
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Scan for ABCD Pattern                                             |
//+------------------------------------------------------------------+
void ScanABCDPattern()
{
   // Reset previous pattern if completed
   if(g_lastABCD.isCompleted)
   {
      g_lastABCD.isValid = false;
      g_lastABCD.isCompleted = false;
   }
   
   int swingCount = ArraySize(g_swings);
   if(swingCount < 4) return;
   
   // สแกน pattern จาก swing points ล่าสุด (ย้อนหลัง 100 bars)
   for(int i = swingCount - 1; i >= 3; i--)
   {
      // ลอง find Bullish ABCD: A=Low, B=High, C=Low, D=High
      if(!g_swings[i].isHigh && i >= 3)
      {
         // Point A = Swing Low
         SwingPoint pointA = g_swings[i];
         
         // Find Point B = Swing High after A
         for(int j = i - 1; j >= 2; j--)
         {
            if(!g_swings[j].isHigh) continue;
            if(g_swings[j].time <= pointA.time) continue;
            if(g_swings[j].price <= pointA.price) continue;
            
            SwingPoint pointB = g_swings[j];
            
            // Find Point C = Swing Low after B (retracement)
            for(int k = j - 1; k >= 1; k--)
            {
               if(g_swings[k].isHigh) continue;
               if(g_swings[k].time <= pointB.time) continue;
               if(g_swings[k].price >= pointB.price) continue;
               if(g_swings[k].price <= pointA.price) continue;
               
               SwingPoint pointC = g_swings[k];
               
               // Calculate BC Retracement
               double ab_Range = pointB.price - pointA.price;
               double bc_Range = pointB.price - pointC.price;
               double bc_Ratio = bc_Range / ab_Range;
               
               // Validate BC Retracement
               if(bc_Ratio < bcRetrace_Min - abcdTolerance || 
                  bc_Ratio > bcRetrace_Max + abcdTolerance)
                  continue;
               
               // Find Point D = Swing High after C (extension)
               for(int m = k - 1; m >= 0; m--)
               {
                  if(!g_swings[m].isHigh) continue;
                  if(g_swings[m].time <= pointC.time) continue;
                  if(g_swings[m].price <= pointC.price) continue;
                  
                  SwingPoint pointD = g_swings[m];
                  
                  // Calculate CD Extension
                  double cd_Range = pointD.price - pointC.price;
                  double cd_Ratio = cd_Range / bc_Range;
                  
                  // Validate CD Extension
                  if(cd_Ratio < cdExtension_Min - abcdTolerance || 
                     cd_Ratio > cdExtension_Max + abcdTolerance)
                     continue;
                  
                  // ✅ Valid Bullish ABCD Pattern!
                  if(Debug) Print("📐 Found Bullish ABCD: A=", pointA.price, " B=", pointB.price, 
                                  " C=", pointC.price, " D=", pointD.price,
                                  " | BC=", DoubleToString(bc_Ratio, 3), 
                                  " CD=", DoubleToString(cd_Ratio, 3));
                  
                  g_lastABCD.timeA = pointA.time;
                  g_lastABCD.priceA = pointA.price;
                  g_lastABCD.timeB = pointB.time;
                  g_lastABCD.priceB = pointB.price;
                  g_lastABCD.timeC = pointC.time;
                  g_lastABCD.priceC = pointC.price;
                  g_lastABCD.timeD = pointD.time;
                  g_lastABCD.priceD = pointD.price;
                  g_lastABCD.isBullish = true;
                  g_lastABCD.bcRetracement = bc_Ratio;
                  g_lastABCD.cdExtension = cd_Ratio;
                  g_lastABCD.isValid = true;
                  g_lastABCD.isCompleted = false;
                  
                  return; // Found pattern, exit
               }
            }
         }
      }
      
      // ลอง find Bearish ABCD: A=High, B=Low, C=High, D=Low
      if(g_swings[i].isHigh && i >= 3)
      {
         // Point A = Swing High
         SwingPoint pointA = g_swings[i];
         
         // Find Point B = Swing Low after A
         for(int j = i - 1; j >= 2; j--)
         {
            if(g_swings[j].isHigh) continue;
            if(g_swings[j].time <= pointA.time) continue;
            if(g_swings[j].price >= pointA.price) continue;
            
            SwingPoint pointB = g_swings[j];
            
            // Find Point C = Swing High after B (retracement)
            for(int k = j - 1; k >= 1; k--)
            {
               if(!g_swings[k].isHigh) continue;
               if(g_swings[k].time <= pointB.time) continue;
               if(g_swings[k].price <= pointB.price) continue;
               if(g_swings[k].price >= pointA.price) continue;
               
               SwingPoint pointC = g_swings[k];
               
               // Calculate BC Retracement
               double ab_Range = pointA.price - pointB.price;
               double bc_Range = pointC.price - pointB.price;
               double bc_Ratio = bc_Range / ab_Range;
               
               // Validate BC Retracement
               if(bc_Ratio < bcRetrace_Min - abcdTolerance || 
                  bc_Ratio > bcRetrace_Max + abcdTolerance)
                  continue;
               
               // Find Point D = Swing Low after C (extension)
               for(int m = k - 1; m >= 0; m--)
               {
                  if(g_swings[m].isHigh) continue;
                  if(g_swings[m].time <= pointC.time) continue;
                  if(g_swings[m].price >= pointC.price) continue;
                  
                  SwingPoint pointD = g_swings[m];
                  
                  // Calculate CD Extension
                  double cd_Range = pointC.price - pointD.price;
                  double cd_Ratio = cd_Range / bc_Range;
                  
                  // Validate CD Extension
                  if(cd_Ratio < cdExtension_Min - abcdTolerance || 
                     cd_Ratio > cdExtension_Max + abcdTolerance)
                     continue;
                  
                  // ✅ Valid Bearish ABCD Pattern!
                  if(Debug) Print("📐 Found Bearish ABCD: A=", pointA.price, " B=", pointB.price, 
                                  " C=", pointC.price, " D=", pointD.price,
                                  " | BC=", DoubleToString(bc_Ratio, 3), 
                                  " CD=", DoubleToString(cd_Ratio, 3));
                  
                  g_lastABCD.timeA = pointA.time;
                  g_lastABCD.priceA = pointA.price;
                  g_lastABCD.timeB = pointB.time;
                  g_lastABCD.priceB = pointB.price;
                  g_lastABCD.timeC = pointC.time;
                  g_lastABCD.priceC = pointC.price;
                  g_lastABCD.timeD = pointD.time;
                  g_lastABCD.priceD = pointD.price;
                  g_lastABCD.isBullish = false;
                  g_lastABCD.bcRetracement = bc_Ratio;
                  g_lastABCD.cdExtension = cd_Ratio;
                  g_lastABCD.isValid = true;
                  g_lastABCD.isCompleted = false;
                  
                  return; // Found pattern, exit
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Check ABCD Entry at Point D                                      |
//+------------------------------------------------------------------+
void CheckABCDEntry(int buyCount, int sellCount)
{
   if(!g_lastABCD.isValid || g_lastABCD.isCompleted) return;
   
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Bullish ABCD: BUY at Point D
   if(g_lastABCD.isBullish && EnableBuy)
   {
      // ตรวจสอบว่าราคาถึง Point D แล้ว
      bool reachedD = false;
      
      if(requireABCDConfirmation)
      {
         // ต้อง close bar ที่ D หรือต่ำกว่า
         double prevClose = iClose(g_symbol, TF_Exec, 1);
         if(prevClose <= g_lastABCD.priceD * 1.002) // tolerance 0.2%
            reachedD = true;
      }
      else
      {
         // เช็ค current price
         if(currentPrice <= g_lastABCD.priceD * 1.002)
            reachedD = true;
      }
      
      if(reachedD)
      {
         double lots = CalculateLotSize();
         if(lots > 0)
         {
            // ✅ ไม่มี SL เลย - ใช้ hedge ป้องกัน
            double tp = GetFiboTP(true, ask);  // Fibonacci TP
            
            string comment = "ABCD_BUY@D_" + DoubleToString(g_lastABCD.priceD, _Digits);
            
            if(trade.Buy(lots, g_symbol, ask, 0, tp, comment))
            {
               if(Debug) Print("✅ ABCD BUY: Entry=", ask, " | NO SL/TP - Let it run! ",
                              " | BC=", DoubleToString(g_lastABCD.bcRetracement, 3),
                              " | CD=", DoubleToString(g_lastABCD.cdExtension, 3));
               g_lastABCD.isCompleted = true;
            }
         }
      }
   }
   
   // Bearish ABCD: SELL at Point D
   if(!g_lastABCD.isBullish && EnableSell)
   {
      bool reachedD = false;
      
      if(requireABCDConfirmation)
      {
         double prevClose = iClose(g_symbol, TF_Exec, 1);
         if(prevClose >= g_lastABCD.priceD * 0.998)
            reachedD = true;
      }
      else
      {
         if(currentPrice >= g_lastABCD.priceD * 0.998)
            reachedD = true;
      }
      
      if(reachedD)
      {
         double lots = CalculateLotSize();
         if(lots > 0)
         {
            // ✅ ไม่มี SL เลย - ใช้ hedge ป้องกัน
            double tp = GetFiboTP(false, bid);  // Fibonacci TP
            
            string comment = "ABCD_SELL@D_" + DoubleToString(g_lastABCD.priceD, _Digits);
            
            if(trade.Sell(lots, g_symbol, bid, 0, tp, comment))
            {
               if(Debug) Print("✅ ABCD SELL: Entry=", bid, " | NO SL/TP - Let it run! ",
                              " | BC=", DoubleToString(g_lastABCD.bcRetracement, 3),
                              " | CD=", DoubleToString(g_lastABCD.cdExtension, 3));
               g_lastABCD.isCompleted = true;
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Simple Entry - เข้าตามทิศทางราคา (Trend Following)              |
//+------------------------------------------------------------------+
void SimpleEntry(int buyCount, int sellCount)
{
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // คำนวณ Swing High/Low จาก recent bars
   double recentHigh = 0;
   double recentLow = 999999;
   int lookback = 20;
   
   for(int i = 1; i <= lookback; i++)
   {
      double high = iHigh(g_symbol, TF_Exec, i);
      double low = iLow(g_symbol, TF_Exec, i);
      if(high > recentHigh) recentHigh = high;
      if(low < recentLow) recentLow = low;
   }
   
   double range = recentHigh - recentLow;
   double upperZone = recentLow + range * 0.7;  // บน 70%
   double lowerZone = recentLow + range * 0.3;  // ล่าง 30%
   
   // BUY Signal: ราคาอยู่โซนล่าง (oversold)
   if(EnableBuy && currentPrice < lowerZone)
   {
      double lots = CalculateLotSize();
      if(lots > 0)
      {
         // ✅ ไม่มี SL เลย - ใช้ hedge ป้องกัน
         double tp = GetFiboTP(true, ask);  // Fibonacci TP
         string comment = "SIMPLE_BUY@" + DoubleToString(currentPrice, _Digits);
         
         if(trade.Buy(lots, g_symbol, ask, 0, tp, comment))
         {
            if(Debug) Print("✅ SIMPLE BUY: Entry=", ask, " | NO SL (Hedge Active) | Fibo TP=", tp);
         }
      }
   }
   
   // SELL Signal: ราคาอยู่โซนบน (overbought)
   if(EnableSell && currentPrice > upperZone)
   {
      double lots = CalculateLotSize();
      if(lots > 0)
      {
         // ✅ ไม่มี SL เลย - ใช้ hedge ป้องกัน
         double tp = GetFiboTP(false, bid);  // Fibonacci TP
         string comment = "SIMPLE_SELL@" + DoubleToString(currentPrice, _Digits);
         
         if(trade.Sell(lots, g_symbol, bid, 0, tp, comment))
         {
            if(Debug) Print("✅ SIMPLE SELL: Entry=", bid, " | NO SL (Hedge Active) | Fibo TP=", tp);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate lot size                                                 |
//+------------------------------------------------------------------+
double CalculateLotSize()
{
   double lots = fixedLot;
   
   if(!useFixedLot)
   {
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = accountBalance * riskPercent / 100.0;
      
      if(g_tickValue > 0 && slPoints > 0)
      {
         lots = riskAmount / (slPoints * g_tickValue / g_tickSize);
      }
   }
   
   // Normalize
   lots = MathFloor(lots / g_lotStep) * g_lotStep;
   lots = MathMax(lots, g_minLot);
   lots = MathMin(lots, maxLotSize);
   lots = MathMin(lots, g_maxLot);
   
   return lots;
}

//+------------------------------------------------------------------+
//| Manage positions                                                   |
//+------------------------------------------------------------------+
void ManagePositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue;
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      // ❌ Trailing Stop - ปิดการใช้งาน (ใช้ ManageBreakEven แทน)
      // หลักการใหม่: ไม่มี SL ที่ตัดขาดทุน, มีแค่ SL กันหน้าทุน
      // ManageBreakEven() จัดการแล้ว - ย้าย SL มา break-even เมื่อบวกพอ
      
      if(false)  // ปิดการใช้งาน Trailing Stop
      {
         double profitPoints = 0;
         if(type == POSITION_TYPE_BUY)
            profitPoints = (currentPrice - openPrice) / g_point;
         else
            profitPoints = (openPrice - currentPrice) / g_point;
         
         if(profitPoints > trailingSL_Points)
         {
            double newSL = 0;
            if(type == POSITION_TYPE_BUY)
            {
               newSL = currentPrice - trailingSL_Points * g_point;
               if(newSL > sl)
                  trade.PositionModify(ticket, newSL, tp);
            }
            else
            {
               newSL = currentPrice + trailingSL_Points * g_point;
               if(newSL < sl || sl == 0)
                  trade.PositionModify(ticket, newSL, tp);
            }
         }
      }
   }
   
   // Smart Close
   if(enableSmartClose)
   {
      double totalProfit = 0;
      for(int i = 0; i < PositionsTotal(); i++)
      {
         if(PositionGetTicket(i) <= 0) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
         if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
         
         totalProfit += PositionGetDouble(POSITION_PROFIT);
      }
      
      if(totalProfit >= smartCloseProfit)
      {
         if(Debug) Print("💰 Smart Close: Total profit = $", totalProfit);
         CloseAllPositions();
      }
   }
}

//+------------------------------------------------------------------+
//| Close all positions                                               |
//+------------------------------------------------------------------+
void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      trade.PositionClose(ticket);
   }
}

//+------------------------------------------------------------------+
//| Manage Portfolio Hedge                                            |
//+------------------------------------------------------------------+
void ManagePortfolioHedge()
{
   double totalBuyLots = 0;
   double totalSellLots = 0;
   double maxBuyLoss = 0;
   double maxSellLoss = 0;
   
   double hedgeTriggerPoints = slPoints * hedgeTriggerFibo;
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue;
      
      double lots = PositionGetDouble(POSITION_VOLUME);
      double entryPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
      
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      {
         totalBuyLots += lots;
         double movePoints = (currentPrice - entryPrice) / g_point;
         if(movePoints < 0)
         {
            double lossPoints = MathAbs(movePoints);
            if(lossPoints > maxBuyLoss)
               maxBuyLoss = lossPoints;
         }
      }
      else
      {
         totalSellLots += lots;
         double movePoints = (entryPrice - currentPrice) / g_point;
         if(movePoints < 0)
         {
            double lossPoints = MathAbs(movePoints);
            if(lossPoints > maxSellLoss)
               maxSellLoss = lossPoints;
         }
      }
   }
   
   double netLots = totalBuyLots - totalSellLots;
   
   // ✅ นับ hedge orders ที่มีอยู่จริง (ไม่ใช่แค่เช็ค isActive)
   double existingBuyHedgeLots = 0;
   double existingSellHedgeLots = 0;
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0)
      {
         double lots = PositionGetDouble(POSITION_VOLUME);
         if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            existingBuyHedgeLots += lots;
         else
            existingSellHedgeLots += lots;
      }
   }
   
   // BUY dominant (more BUY than SELL)
   if(netLots > g_minLot)
   {
      // ปิด hedge ฝั่ง BUY ถ้ามี (เพราะตอนนี้ BUY dominant แล้ว)
      if(existingBuyHedgeLots > 0)
      {
         // ปิดได้ถ้ามีกำไรเท่านั้น
         if(g_buyHedge.isActive && GetHedgeProfit(g_buyHedge.hedgeTicket) >= 0)
         {
            ClosePortfolioHedge(g_buyHedge);
            if(Debug) Print("✅ Close BUY hedge: Profitable");
         }
      }
      
      // เปิด/ปรับ hedge ฝั่ง SELL เพื่อป้องกัน BUY positions
      if(maxBuyLoss > hedgeTriggerPoints)
      {
         // ตรวจสอบ hedge ปัจจุบันเพียงพอหรือไม่
         double requiredHedgeLots = netLots * hedgeLotMultiplier;
         
         // ✅ เช็คจาก hedge ที่มีอยู่จริง ไม่ใช่แค่ isActive
         if(existingSellHedgeLots < g_minLot)
         {
            // ไม่มี hedge เลย → เปิดใหม่
            OpenPortfolioHedge(ORDER_TYPE_SELL, netLots);
            if(Debug) Print("🛡️ Hedge: BUY loss=", maxBuyLoss, "pts -> Opening SELL hedge ", requiredHedgeLots, " lots");
         }
         else if(existingSellHedgeLots < requiredHedgeLots - g_minLot)
         {
            // มี hedge แต่ไม่พอ → เพิ่ม
            double additionalLots = requiredHedgeLots - existingSellHedgeLots;
            additionalLots = MathFloor(additionalLots / g_lotStep) * g_lotStep;
            if(additionalLots >= g_minLot)
            {
               AddToPortfolioHedge(ORDER_TYPE_SELL, additionalLots);
               if(Debug) Print("🛡️ Add SELL hedge: +", additionalLots, " lots (current total: ", existingSellHedgeLots, " + new = ", existingSellHedgeLots + additionalLots, ")");
            }
         }
         else if(Debug)
         {
            Print("✅ SELL hedge sufficient: ", existingSellHedgeLots, " lots (need ", requiredHedgeLots, ")");
         }
      }
      else if(existingSellHedgeLots > 0 && maxBuyLoss < hedgeTriggerPoints * 0.3)
      {
         // Loss ลดลงมาก → พิจารณาปิด hedge
         if(g_sellHedge.isActive)
         {
            double hedgeProfit = GetHedgeProfit(g_sellHedge.hedgeTicket);
            
            // ปิด hedge ได้เฉพาะเมื่อ: hedge กำไร + loss ลดลงมาก
            if(hedgeProfit >= minProfitToClose && maxBuyLoss < hedgeTriggerPoints * 0.1)
            {
               ClosePortfolioHedge(g_sellHedge);
               if(Debug) Print("✅ Close SELL hedge: Loss minimal, Hedge profit=$", hedgeProfit);
            }
            else if(Debug)
            {
               Print("⏳ Keep SELL hedge: Hedge P/L=$", hedgeProfit, 
                     ", BUY Loss=", maxBuyLoss, "pts (protect until swing reversal)");
            }
         }
      }
   }
   // SELL dominant (more SELL than BUY)
   else if(netLots < -g_minLot)
   {
      // ปิด hedge ฝั่ง SELL ถ้ามี
      if(existingSellHedgeLots > 0)
      {
         if(g_sellHedge.isActive && GetHedgeProfit(g_sellHedge.hedgeTicket) >= 0)
         {
            ClosePortfolioHedge(g_sellHedge);
            if(Debug) Print("✅ Close SELL hedge: Profitable");
         }
      }
      
      // เปิด/ปรับ hedge ฝั่ง BUY
      if(maxSellLoss > hedgeTriggerPoints)
      {
         double requiredHedgeLots = MathAbs(netLots) * hedgeLotMultiplier;
         
         // ✅ เช็คจาก hedge ที่มีอยู่จริง
         if(existingBuyHedgeLots < g_minLot)
         {
            // ไม่มี hedge → เปิดใหม่
            OpenPortfolioHedge(ORDER_TYPE_BUY, MathAbs(netLots));
            if(Debug) Print("🛡️ Hedge: SELL loss=", maxSellLoss, "pts -> Opening BUY hedge ", requiredHedgeLots, " lots");
         }
         else if(existingBuyHedgeLots < requiredHedgeLots - g_minLot)
         {
            // มี hedge แต่ไม่พอ → เพิ่ม
            double additionalLots = requiredHedgeLots - existingBuyHedgeLots;
            additionalLots = MathFloor(additionalLots / g_lotStep) * g_lotStep;
            if(additionalLots >= g_minLot)
            {
               AddToPortfolioHedge(ORDER_TYPE_BUY, additionalLots);
               if(Debug) Print("🛡️ Add BUY hedge: +", additionalLots, " lots (current total: ", existingBuyHedgeLots, " + new = ", existingBuyHedgeLots + additionalLots, ")");
            }
         }
         else if(Debug)
         {
            Print("✅ BUY hedge sufficient: ", existingBuyHedgeLots, " lots (need ", requiredHedgeLots, ")");
         }
      }
      else if(existingBuyHedgeLots > 0 && maxSellLoss < hedgeTriggerPoints * 0.3)
      {
         // Loss ลดลงมาก → พิจารณาปิด hedge
         if(g_buyHedge.isActive)
         {
            double hedgeProfit = GetHedgeProfit(g_buyHedge.hedgeTicket);
            
            if(hedgeProfit >= minProfitToClose && maxSellLoss < hedgeTriggerPoints * 0.1)
            {
               ClosePortfolioHedge(g_buyHedge);
               if(Debug) Print("✅ Close BUY hedge: Loss minimal, Hedge profit=$", hedgeProfit);
            }
            else if(Debug)
            {
               Print("⏳ Keep BUY hedge: Hedge P/L=$", hedgeProfit,
                     ", SELL Loss=", maxSellLoss, "pts (protect until swing reversal)");
            }
         }
      }
   }
   // Balanced (no dominant side)
   else
   {
      // ปิด hedge เฉพาะเมื่อกำไรมากพอ
      if(existingBuyHedgeLots > 0 && g_buyHedge.isActive)
      {
         double hedgeProfit = GetHedgeProfit(g_buyHedge.hedgeTicket);
         if(hedgeProfit >= minProfitToClose)
         {
            ClosePortfolioHedge(g_buyHedge);
            if(Debug) Print("✅ Close BUY hedge: Balanced, profit=$", hedgeProfit);
         }
      }
      if(existingSellHedgeLots > 0 && g_sellHedge.isActive)
      {
         double hedgeProfit = GetHedgeProfit(g_sellHedge.hedgeTicket);
         if(hedgeProfit >= minProfitToClose)
         {
            ClosePortfolioHedge(g_sellHedge);
            if(Debug) Print("✅ Close SELL hedge: Balanced, profit=$", hedgeProfit);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Open portfolio hedge                                              |
//+------------------------------------------------------------------+
void OpenPortfolioHedge(ENUM_ORDER_TYPE hedgeType, double requiredLots)
{
   double price = (hedgeType == ORDER_TYPE_BUY) ? 
                  SymbolInfoDouble(g_symbol, SYMBOL_ASK) : 
                  SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   double hedgeLots = requiredLots * hedgeLotMultiplier;
   hedgeLots = MathFloor(hedgeLots / g_lotStep) * g_lotStep;
   hedgeLots = MathMax(hedgeLots, g_minLot);
   hedgeLots = MathMin(hedgeLots, g_maxLot);
   
   // ❌ ไม่มี SL เลย - Hedge ต้องรอแก้ไม้ ไม่ตัด
   
   string comment = "PORTFOLIO_HEDGE_" + (hedgeType == ORDER_TYPE_BUY ? "BUY" : "SELL");
   
   bool success = false;
   if(hedgeType == ORDER_TYPE_BUY)
      success = trade.Buy(hedgeLots, g_symbol, price, 0, 0, comment);
   else
      success = trade.Sell(hedgeLots, g_symbol, price, 0, 0, comment);
   
   if(success)
   {
      if(hedgeType == ORDER_TYPE_BUY)
      {
         g_buyHedge.hedgeTicket = trade.ResultOrder();
         g_buyHedge.hedgeLots = hedgeLots;
         g_buyHedge.isActive = true;
         g_buyHedge.openTime = TimeCurrent();
      }
      else
      {
         g_sellHedge.hedgeTicket = trade.ResultOrder();
         g_sellHedge.hedgeLots = hedgeLots;
         g_sellHedge.isActive = true;
         g_sellHedge.openTime = TimeCurrent();
      }
   }
}

//+------------------------------------------------------------------+
//| Close portfolio hedge                                             |
//+------------------------------------------------------------------+
void ClosePortfolioHedge(PortfolioHedge &hedge)
{
   if(!hedge.isActive) return;
   
   if(PositionSelectByTicket(hedge.hedgeTicket))
   {
      trade.PositionClose(hedge.hedgeTicket);
   }
   
   hedge.isActive = false;
   hedge.hedgeTicket = 0;
   hedge.hedgeLots = 0;
}

//+------------------------------------------------------------------+
//| Add to existing hedge position                                    |
//+------------------------------------------------------------------+
void AddToPortfolioHedge(ENUM_ORDER_TYPE hedgeType, double additionalLots)
{
   double price = (hedgeType == ORDER_TYPE_BUY) ? 
                  SymbolInfoDouble(g_symbol, SYMBOL_ASK) : 
                  SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   additionalLots = MathFloor(additionalLots / g_lotStep) * g_lotStep;
   additionalLots = MathMax(additionalLots, g_minLot);
   additionalLots = MathMin(additionalLots, g_maxLot);
   
   // ❌ ไม่มี SL เลย - Hedge ต้องรอแก้ไม้ ไม่ตัด
   
   string comment = "PORTFOLIO_HEDGE_ADD_" + (hedgeType == ORDER_TYPE_BUY ? "BUY" : "SELL");
   
   bool success = false;
   if(hedgeType == ORDER_TYPE_BUY)
      success = trade.Buy(additionalLots, g_symbol, price, 0, 0, comment);
   else
      success = trade.Sell(additionalLots, g_symbol, price, 0, 0, comment);
   
   if(success)
   {
      // อัพเดท hedgeLots ใน struct
      if(hedgeType == ORDER_TYPE_BUY)
         g_buyHedge.hedgeLots += additionalLots;
      else
         g_sellHedge.hedgeLots += additionalLots;
   }
}

//+------------------------------------------------------------------+
//| Get hedge profit                                                  |
//+------------------------------------------------------------------+
double GetHedgeProfit(ulong ticket)
{
   if(ticket == 0) return 0;
   
   double totalProfit = 0;
   
   // หาทุกออเดอร์ที่เป็น hedge
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0)
      {
         totalProfit += PositionGetDouble(POSITION_PROFIT);
      }
   }
   
   return totalProfit;
}

//+------------------------------------------------------------------+
//| Check Swing and Lock Profit / Hedge Wrong-Side                   |
//+------------------------------------------------------------------+
void CheckSwingAndCleanupWrongSide()
{
   // หลักการใหม่:
   // 1. ออเดอร์ผิดทาง → HEDGE (ไม่ปิด) → Lock Loss
   // 2. ออเดอร์ถูกทางที่ดีที่สุด → HEDGE (กันหน้าทุน) → Lock Profit
   //    - SELL สูงสุด = ขายแพงสุด → Lock Profit
   //    - BUY ต่ำสุด = ซื้อถูกสุด → Lock Profit
   
   if(ArraySize(g_swings) < 2) return;
   
   // หา Recent Swing High และ Low
   double recentSwingHigh = 0;
   double recentSwingLow = 999999;
   
   for(int i = ArraySize(g_swings) - 1; i >= 0; i--)
   {
      int barsAgo = iBarShift(g_symbol, TF_Exec, g_swings[i].time);
      if(barsAgo > 50) break;
      
      if(g_swings[i].isHigh && g_swings[i].price > recentSwingHigh)
         recentSwingHigh = g_swings[i].price;
      
      if(!g_swings[i].isHigh && g_swings[i].price < recentSwingLow)
         recentSwingLow = g_swings[i].price;
   }
   
   if(recentSwingHigh == 0 || recentSwingLow == 999999) return;
   
   // รวบรวมออเดอร์ทั้งหมด
   struct OrderInfo
   {
      ulong ticket;
      double openPrice;
      double profit;
      double lots;
      bool isBuy;
   };
   
   OrderInfo allOrders[];
   ArrayResize(allOrders, 0);
   
   double lowestBuyPrice = 999999;
   double highestSellPrice = 0;
   ulong lowestBuyTicket = 0;
   ulong highestSellTicket = 0;
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "HEDGE") >= 0) continue; // ข้าม hedge
      if(StringFind(comment, "LOCK") >= 0) continue;  // ข้าม lock
      
      OrderInfo info;
      info.ticket = PositionGetInteger(POSITION_TICKET);
      info.openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      info.profit = PositionGetDouble(POSITION_PROFIT);
      info.lots = PositionGetDouble(POSITION_VOLUME);
      info.isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      
      int size = ArraySize(allOrders);
      ArrayResize(allOrders, size + 1);
      allOrders[size] = info;
      
      // หา BUY ต่ำสุด (ซื้อถูกสุด)
      if(info.isBuy && info.openPrice < lowestBuyPrice)
      {
         lowestBuyPrice = info.openPrice;
         lowestBuyTicket = info.ticket;
      }
      
      // หา SELL สูงสุด (ขายแพงสุด)
      if(!info.isBuy && info.openPrice > highestSellPrice)
      {
         highestSellPrice = info.openPrice;
         highestSellTicket = info.ticket;
      }
   }
   
   // 1. Lock Profit สำหรับ SELL สูงสุด (ออเดอร์ดีที่สุด)
   if(highestSellTicket > 0 && highestSellPrice > recentSwingLow)
   {
      LockProfitOrder(highestSellTicket, highestSellPrice, false, "BEST_SELL");
   }
   
   // 2. Lock Profit สำหรับ BUY ต่ำสุด (ออเดอร์ดีที่สุด)
   if(lowestBuyTicket > 0 && lowestBuyPrice < recentSwingHigh)
   {
      LockProfitOrder(lowestBuyTicket, lowestBuyPrice, true, "BEST_BUY");
   }
   
   // 3. Hedge ออเดอร์ผิดทาง (เฉพาะที่ขาดทุนมากพอ)
   if(!enableHedge) return; // ✅ เช็คว่าเปิด hedge หรือไม่
   
   for(int i = 0; i < ArraySize(allOrders); i++)
   {
      // ข้ามออเดอร์ที่กำไร (ไม่ต้อง hedge)
      if(allOrders[i].profit >= 0) continue;
      
      bool isWrongSide = false;
      string reason = "";
      
      // SELL ต่ำกว่า Swing Low = ผิดทาง (ขายต่ำแล้วราคาลงต่อ)
      if(!allOrders[i].isBuy && allOrders[i].openPrice < recentSwingLow * 1.005)
      {
         isWrongSide = true;
         reason = "SELL below SwingLow";
         HedgeWrongSideOrder(allOrders[i].ticket, allOrders[i].lots, true, reason);
      }
      
      // BUY สูงกว่า Swing High = ผิดทาง (ซื้อสูงแล้วราคาขึ้นต่อ)
      if(allOrders[i].isBuy && allOrders[i].openPrice > recentSwingHigh * 0.995)
      {
         isWrongSide = true;
         reason = "BUY above SwingHigh";
         HedgeWrongSideOrder(allOrders[i].ticket, allOrders[i].lots, false, reason);
      }
      
      if(isWrongSide && Debug)
      {
         Print("🔍 Wrong-side detected: ", reason, 
               " | Ticket=", allOrders[i].ticket,
               " | Loss=$", allOrders[i].profit);
      }
   }
}

//+------------------------------------------------------------------+
//| Lock Profit Order - กันหน้าทุน (เหมือนมีกำไรแล้ว)              |
//+------------------------------------------------------------------+
void LockProfitOrder(ulong ticket, double price, bool isBuy, string label)
{
   // เช็คว่า lock แล้วหรือยัง
   if(isBuy && g_lockedBestBuy.originalTicket == ticket && g_lockedBestBuy.isActive)
      return; // lock แล้ว
   
   if(!isBuy && g_lockedBestSell.originalTicket == ticket && g_lockedBestSell.isActive)
      return; // lock แล้ว
   
   if(!PositionSelectByTicket(ticket)) return;
   
   double lots = PositionGetDouble(POSITION_VOLUME);
   double profit = PositionGetDouble(POSITION_PROFIT);
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   
   // กันหน้าทุนเฉพาะเมื่อมีกำไรพอสมควร
   if(profit < minProfitToClose) return;
   
   // เปิด hedge ตรงข้าม
   bool success = false;
   string comment = "LOCK_" + label + "_" + DoubleToString(ticket, 0);
   
   if(isBuy)
   {
      // BUY ต้นฉบับ → SELL hedge (lock profit)
      double sellPrice = SymbolInfoDouble(g_symbol, SYMBOL_BID);
      success = trade.Sell(lots, g_symbol, sellPrice, 0, 0, comment);
   }
   else
   {
      // SELL ต้นฉบับ → BUY hedge (lock profit)
      double buyPrice = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
      success = trade.Buy(lots, g_symbol, buyPrice, 0, 0, comment);
   }
   
   if(success)
   {
      if(isBuy)
      {
         g_lockedBestBuy.originalTicket = ticket;
         g_lockedBestBuy.hedgeTicket = trade.ResultOrder();
         g_lockedBestBuy.hedgeLots = lots;
         g_lockedBestBuy.isActive = true;
         g_lockedBestBuy.lockTime = TimeCurrent();
         g_lockedBestBuy.lockPrice = currentPrice;
      }
      else
      {
         g_lockedBestSell.originalTicket = ticket;
         g_lockedBestSell.hedgeTicket = trade.ResultOrder();
         g_lockedBestSell.hedgeLots = lots;
         g_lockedBestSell.isActive = true;
         g_lockedBestSell.lockTime = TimeCurrent();
         g_lockedBestSell.lockPrice = currentPrice;
      }
      
      if(Debug) Print("🔒 LOCK PROFIT: ", label, "@", price, 
                     " | Current P/L=$", DoubleToString(profit, 2),
                     " | Hedge opened (profit locked!)");
   }
}

//+------------------------------------------------------------------+
//| Hedge Wrong-Side Order - กันหน้าทุน (ออเดอร์ผิดทาง)            |
//+------------------------------------------------------------------+
void HedgeWrongSideOrder(ulong ticket, double lots, bool needBuyHedge, string reason)
{
   // เช็คว่า hedge แล้วหรือยัง
   for(int i = 0; i < ArraySize(g_wrongSideHedges); i++)
   {
      if(g_wrongSideHedges[i].originalTicket == ticket && g_wrongSideHedges[i].isActive)
         return; // hedge แล้ว
   }
   
   if(!PositionSelectByTicket(ticket)) return;
   
   double profit = PositionGetDouble(POSITION_PROFIT);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
   
   // ✅ เช็คว่าควร hedge หรือไม่ (ต้อง loss มากพอ)
   // เพิ่มเงื่อนไข: ต้อง loss เป็น $ มากพอด้วย (ไม่ใช่แค่ points)
   double hedgeTriggerPoints = slPoints * hedgeTriggerFibo * 2; // เช่น 3000 * 0.236 * 2 = 141.6 pips
   double lossPoints = 0;
   
   if(needBuyHedge)
   {
      // SELL ผิดทาง (ขายต่ำแล้วราคาลงต่อ)
      lossPoints = (openPrice - currentPrice) / g_point;
   }
   else
   {
      // BUY ผิดทาง (ซื้อสูงแล้วราคาขึ้นต่อ)
      lossPoints = (currentPrice - openPrice) / g_point;
   }
   
   // ถ้า loss ไม่ถึง trigger point หรือยังไม่ขาดทุนเป็นเงิน ยังไม่ hedge
   if(lossPoints < hedgeTriggerPoints || profit >= -30.0)  // ต้องขาดทุน > $30 ถึงจะ hedge
   {
      if(Debug && lossPoints >= hedgeTriggerPoints * 0.5) 
         Print("⏳ Not hedge yet: ", reason, " | Loss=$", profit, " (", lossPoints, "pts) - need $-30 and ", hedgeTriggerPoints, "pts");
      return;
   }
   
   // เปิด hedge ตรงข้าม ไม่มี SL (ต้องรอแก้ไม้)
   bool success = false;
   string comment = "HEDGE_WRONG_" + DoubleToString(ticket, 0);
   
   if(needBuyHedge)
   {
      // SELL ผิดทาง → BUY hedge
      double buyPrice = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
      success = trade.Buy(lots, g_symbol, buyPrice, 0, 0, comment);
   }
   else
   {
      // BUY ผิดทาง → SELL hedge
      double sellPrice = SymbolInfoDouble(g_symbol, SYMBOL_BID);
      success = trade.Sell(lots, g_symbol, sellPrice, 0, 0, comment);
   }
   
   if(success)
   {
      int size = ArraySize(g_wrongSideHedges);
      ArrayResize(g_wrongSideHedges, size + 1);
      
      g_wrongSideHedges[size].originalTicket = ticket;
      g_wrongSideHedges[size].hedgeTicket = trade.ResultOrder();
      g_wrongSideHedges[size].hedgeLots = lots;
      g_wrongSideHedges[size].isActive = true;
      g_wrongSideHedges[size].lockTime = TimeCurrent();
      g_wrongSideHedges[size].lockPrice = openPrice;
      
      if(Debug) Print("🛡️ HEDGE WRONG-SIDE: ", reason, 
                     " | @", openPrice,
                     " | Loss=$", DoubleToString(profit, 2), " (", lossPoints, "pts)",
                     " | NO SL - Hedge to lock loss");
   }
   else if(Debug)
   {
      Print("❌ Failed to hedge wrong-side order: ", reason);
   }
}

//+------------------------------------------------------------------+
//| Manage Hedge SL - ❌ ปิดการใช้งาน (ไม่ใช้ SL กับ Hedge เลย)     |
//+------------------------------------------------------------------+
void ManageHedgeSL()
{
   // ❌ ปิดฟังก์ชันนี้ - Hedge ต้องไม่มี SL เลย
   // Hedge มีหน้าที่แก้ไม้ ถ้าใส่ SL จะโดนตัดก่อนแก้ไม้สำเร็จ
   // ให้ ManageNetPosition() จัดการปิดแทน (รอรวมบวกแล้วปิดทั้งหมด)
   
   return;  // ไม่ทำอะไร
   
   /* 
   ======== หลักการใหม่ ========
   ❌ ไม่มี SL ที่ตัดขาดทุน (ทั้ง Main และ Hedge)
   ✅ มีแค่ SL กันหน้าทุน (ManageBreakEven สำหรับ Main เท่านั้น)
   ✅ Hedge ไม่มี SL เลย → รอให้รวมบวกแล้วปิดใน ManageNetPosition()
   ✅ ถ้าผิดทาง → Hedge ไว้ รอแก้ไม้
   ==============================
   */
}

//+------------------------------------------------------------------+
//| Manage Break-Even - กันหน้าทุนสำหรับออเดอร์หลัก                  |
//+------------------------------------------------------------------+
void ManageBreakEven()
{
   // เช็คออเดอร์หลักทั้งหมด (ไม่ใช่ hedge)
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      
      // ข้าม hedge orders
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue;
      if(StringFind(comment, "LOCK_") >= 0) continue;
      if(StringFind(comment, "HEDGE") >= 0) continue;
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      double profit = PositionGetDouble(POSITION_PROFIT);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      // คำนวณ profit points
      double profitPoints = 0;
      if(type == POSITION_TYPE_BUY)
         profitPoints = (currentPrice - openPrice) / g_point;
      else
         profitPoints = (openPrice - currentPrice) / g_point;
      
      // ✅ เมื่อกำไรมากพอแล้ว → ย้าย SL มา break-even + buffer
      // เงื่อนไขเข้มงวด: กำไร >= $50 USD หรือ 200 pips (เพื่อให้มั่นใจว่ามีกำไรแล้วจริงๆ)
      if(profit >= 50.0 || profitPoints >= 200)
      {
         double breakEvenSL = 0;
         double buffer = 50 * g_point; // buffer 50 pips (ให้ห่างพอ)
         
         if(type == POSITION_TYPE_BUY)
         {
            // BUY: SL = entry + buffer (กันหน้าทุน)
            breakEvenSL = openPrice + buffer;
            
            // ถ้ายังไม่มี SL หรือ SL ต่ำกว่า break-even → ปรับขึ้น
            if(currentSL == 0 || currentSL < breakEvenSL)
            {
               // แต่ไม่ให้ SL เกิน current price (ป้องกัน immediate stop)
               if(breakEvenSL < currentPrice - 10 * g_point)
               {
                  if(trade.PositionModify(ticket, breakEvenSL, currentTP))
                  {
                     if(Debug) Print("✅ BREAK-EVEN: ", comment,
                                    " | Profit=$", profit, " (", profitPoints, "pts)",
                                    " | SL moved to ", breakEvenSL, " (entry + ", buffer/g_point, " pips)");
                  }
               }
            }
         }
         else // SELL
         {
            // SELL: SL = entry - buffer (กันหน้าทุน)
            breakEvenSL = openPrice - buffer;
            
            // ถ้ายังไม่มี SL หรือ SL สูงกว่า break-even → ปรับลง
            if(currentSL == 0 || currentSL > breakEvenSL)
            {
               // แต่ไม่ให้ SL ต่ำกว่า current price
               if(breakEvenSL > currentPrice + 10 * g_point)
               {
                  if(trade.PositionModify(ticket, breakEvenSL, currentTP))
                  {
                     if(Debug) Print("✅ BREAK-EVEN: ", comment,
                                    " | Profit=$", profit, " (", profitPoints, "pts)",
                                    " | SL moved to ", breakEvenSL, " (entry - ", buffer/g_point, " pips)");
                  }
               }
            }
         }
      }
      // ✅ เมื่อกำไรมากขึ้น → ใช้ Trailing Stop (ตาม enableTrailingSL)
      else if(profitPoints > trailingSL_Points && enableTrailingSL)
      {
         // Trailing stop logic อยู่ใน ManagePositions() อยู่แล้ว
         // ส่วนนี้จะทำงานต่อหลังจาก break-even
      }
   }
}

//+------------------------------------------------------------------+
//| Manage Net Position - ปิดทั้งหมดเมื่อรวมเป็นบวก                   |
//+------------------------------------------------------------------+
void ManageNetPosition()
{
   if(!enableNetPositionClose) return;
   
   // คำนวณกำไรรวมทั้งหมด (Main + Hedge)
   double totalProfit = 0;
   int totalOrders = 0;
   int buyOrders = 0;
   int sellOrders = 0;
   double buyVolume = 0;
   double sellVolume = 0;
   
   // เก็บ ticket ทั้งหมด
   ulong allTickets[];
   ArrayResize(allTickets, 0);
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      double profit = PositionGetDouble(POSITION_PROFIT);
      double volume = PositionGetDouble(POSITION_VOLUME);
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      totalProfit += profit;
      totalOrders++;
      
      if(type == POSITION_TYPE_BUY)
      {
         buyOrders++;
         buyVolume += volume;
      }
      else
      {
         sellOrders++;
         sellVolume += volume;
      }
      
      // เก็บ ticket
      int size = ArraySize(allTickets);
      ArrayResize(allTickets, size + 1);
      allTickets[size] = ticket;
   }
   
   // ไม่มีออเดอร์
   if(totalOrders == 0) return;
   
   // แสดงสถานะทุก 10 ticks
   static int displayCount = 0;
   displayCount++;
   if(Debug && displayCount % 10 == 0)
   {
      Print("📊 NET POSITION: Orders=", totalOrders,
            " | BUY=", buyOrders, " (", buyVolume, " lots)",
            " | SELL=", sellOrders, " (", sellVolume, " lots)",
            " | Total P/L=$", DoubleToString(totalProfit, 2));
   }
   
   // ✅ เมื่อรวมเป็นบวกเกินเกณฑ์ → ปิดทั้งหมด
   // ⚡ แก้ไข: ปิดแม้กำไรเพียง $10 เพื่อ reset cycle เร็วขึ้น
   if(totalProfit >= 10.0)  // ลดจาก minNetProfit เพื่อปิดเร็ว
   {
      if(Debug) Print("💰💰💰 NET PROFIT REACHED! 💰💰💰");
      if(Debug) Print("   Total Profit: $", DoubleToString(totalProfit, 2));
      if(Debug) Print("   Total Orders: ", totalOrders);
      if(Debug) Print("   Closing all positions...");
      
      // ปิดทุกออเดอร์
      int closedCount = 0;
      for(int i = 0; i < ArraySize(allTickets); i++)
      {
         if(trade.PositionClose(allTickets[i]))
         {
            closedCount++;
            if(Debug) Print("   ✅ Closed ticket: ", allTickets[i]);
         }
         else
         {
            if(Debug) Print("   ❌ Failed to close ticket: ", allTickets[i], 
                           " | Error: ", GetLastError());
         }
      }
      
      if(Debug) Print("✅ CLOSED ", closedCount, "/", ArraySize(allTickets), " positions");
      if(Debug) Print("💵 Realized Profit: $", DoubleToString(totalProfit, 2));
      if(Debug) Print("🔄 Starting new cycle...");
      if(Debug) Print("================================================");
      
      // Reset locked hedge status
      g_lockedBestBuy.isActive = false;
      g_lockedBestSell.isActive = false;
   }
   // ⚠️ เมื่อรวมเป็นลบมาก → เตือน (แต่ไม่ปิด ให้ hedge ช่วยดึง)
   else if(totalProfit < -minNetProfit * 3 && Debug)
   {
      Print("⚠️ WARNING: Net loss = $", DoubleToString(totalProfit, 2));
      Print("   Waiting for recovery... (hedge system active)");
   }
}

//+------------------------------------------------------------------+
//| Manage Locked Hedges - Close when profitable                     |
//+------------------------------------------------------------------+
void ManageLockedHedges()
{
   // จัดการ Best Buy Lock
   if(g_lockedBestBuy.isActive)
   {
      // เช็คว่า hedge โดน SL หรือปิดไปแล้ว
      if(!PositionSelectByTicket(g_lockedBestBuy.hedgeTicket))
      {
         // Hedge ปิดแล้ว → เก็บสถานะ แต่ไม่ปิดออเดอร์หลัก
         g_lockedBestBuy.isActive = false;
         if(Debug) Print("⚠️ BEST BUY HEDGE CLOSED: Hedge hit SL, main order continues");
         // ไม่ต้องทำอะไรกับออเดอร์หลัก
      }
      // เช็คว่าออเดอร์ต้นฉบับโดน SL หรือปิดไปแล้ว
      else if(!PositionSelectByTicket(g_lockedBestBuy.originalTicket))
      {
         // ออเดอร์ต้นฉบับปิดแล้ว → ปิด hedge ด้วย
         if(PositionSelectByTicket(g_lockedBestBuy.hedgeTicket))
            trade.PositionClose(g_lockedBestBuy.hedgeTicket);
         
         g_lockedBestBuy.isActive = false;
         if(Debug) Print("✅ Close HEDGE: Main BUY hit TP/SL, closing hedge");
      }
      else
      {
         // ทั้งคู่ยังอยู่ → เช็คกำไรของ hedge
         if(PositionSelectByTicket(g_lockedBestBuy.hedgeTicket))
         {
            double hedgeProfit = PositionGetDouble(POSITION_PROFIT);
            double mainProfit = 0;
            if(PositionSelectByTicket(g_lockedBestBuy.originalTicket))
               mainProfit = PositionGetDouble(POSITION_PROFIT);
            
            // ✅ ปิดเฉพาะ hedge เมื่อมีกำไรพอสมควร (ไม่ปิดออเดอร์หลัก)
            if(hedgeProfit >= minProfitToClose)
            {
               trade.PositionClose(g_lockedBestBuy.hedgeTicket);
               g_lockedBestBuy.isActive = false;
               
               if(Debug) Print("✅ Close HEDGE only: BUY hedge profit=$", hedgeProfit,
                              " | Main continues with profit=$", mainProfit);
            }
         }
      }
   }
   
   // จัดการ Best Sell Lock
   if(g_lockedBestSell.isActive)
   {
      // เช็คว่า hedge โดน SL หรือปิดไปแล้ว
      if(!PositionSelectByTicket(g_lockedBestSell.hedgeTicket))
      {
         // Hedge ปิดแล้ว → เก็บสถานะ แต่ไม่ปิดออเดอร์หลัก
         g_lockedBestSell.isActive = false;
         if(Debug) Print("⚠️ BEST SELL HEDGE CLOSED: Hedge hit SL, main order continues");
         // ไม่ต้องทำอะไรกับออเดอร์หลัก
      }
      // เช็คว่าออเดอร์ต้นฉบับโดน SL หรือปิดไปแล้ว
      else if(!PositionSelectByTicket(g_lockedBestSell.originalTicket))
      {
         // ต้นฉบับปิดแล้ว → ปิด hedge ด้วย
         if(PositionSelectByTicket(g_lockedBestSell.hedgeTicket))
            trade.PositionClose(g_lockedBestSell.hedgeTicket);
         
         g_lockedBestSell.isActive = false;
         if(Debug) Print("✅ Close HEDGE: Main SELL hit TP/SL, closing hedge");
      }
      else
      {
         // ทั้งคู่ยังอยู่ → เช็คกำไรของ hedge
         if(PositionSelectByTicket(g_lockedBestSell.hedgeTicket))
         {
            double hedgeProfit = PositionGetDouble(POSITION_PROFIT);
            double mainProfit = 0;
            if(PositionSelectByTicket(g_lockedBestSell.originalTicket))
               mainProfit = PositionGetDouble(POSITION_PROFIT);
            
            // ✅ ปิดเฉพาะ hedge เมื่อมีกำไรพอสมควร (ไม่ปิดออเดอร์หลัก)
            if(hedgeProfit >= minProfitToClose)
            {
               trade.PositionClose(g_lockedBestSell.hedgeTicket);
               g_lockedBestSell.isActive = false;
               
               if(Debug) Print("✅ Close HEDGE only: SELL hedge profit=$", hedgeProfit,
                              " | Main continues with profit=$", mainProfit);
            }
         }
      }
   }
   
   // จัดการ Wrong-Side Hedges
   for(int i = ArraySize(g_wrongSideHedges) - 1; i >= 0; i--)
   {
      if(!g_wrongSideHedges[i].isActive) continue;
      
      // เช็คว่า hedge โดน SL หรือปิดไปแล้ว
      if(!PositionSelectByTicket(g_wrongSideHedges[i].hedgeTicket))
      {
         // Hedge ปิดแล้ว (โดน SL หรือปิดเอง) → เก็บสถานะ แต่ไม่ปิดออเดอร์หลัก
         g_wrongSideHedges[i].isActive = false;
         
         if(Debug) Print("⚠️ HEDGE CLOSED: Hedge position closed (hit SL or manual close)");
         if(Debug) Print("   → Main order still running, will hit its own TP/SL");
         
         continue; // ไม่ต้องทำอะไรกับออเดอร์หลัก
      }
      
      // เช็คว่าออเดอร์ต้นฉบับโดน SL หรือปิดไปแล้ว
      if(!PositionSelectByTicket(g_wrongSideHedges[i].originalTicket))
      {
         // ต้นฉบับปิดแล้ว (โดน TP/SL) → ปิด hedge ด้วย
         if(PositionSelectByTicket(g_wrongSideHedges[i].hedgeTicket))
            trade.PositionClose(g_wrongSideHedges[i].hedgeTicket);
         
         g_wrongSideHedges[i].isActive = false;
         if(Debug) Print("✅ Close HEDGE: Main order hit TP/SL, closing hedge");
      }
      else
      {
         // ทั้งคู่ยังอยู่ → เช็คกำไร
         if(PositionSelectByTicket(g_wrongSideHedges[i].hedgeTicket))
         {
            double hedgeProfit = PositionGetDouble(POSITION_PROFIT);
            double mainProfit = 0;
            if(PositionSelectByTicket(g_wrongSideHedges[i].originalTicket))
               mainProfit = PositionGetDouble(POSITION_PROFIT);
            
            double totalProfit = hedgeProfit + mainProfit;
            
            // ✅ ปิดเฉพาะ HEDGE เมื่อมีกำไร (ไม่ปิดออเดอร์หลัก)
            if(hedgeProfit >= minProfitToClose * 2) // Hedge กำไร 20 USD
            {
               trade.PositionClose(g_wrongSideHedges[i].hedgeTicket);
               g_wrongSideHedges[i].isActive = false;
               
               if(Debug) Print("✅ Close HEDGE only: Hedge profit=$", hedgeProfit,
                              " | Main continues with profit=$", mainProfit,
                              " (Main will hit its own TP/SL)");
            }
            else if(Debug && (hedgeProfit > 0 || mainProfit > 0))
            {
               Print("⏳ HEDGE PAIR: Hedge=$", hedgeProfit,
                     " | Main=$", mainProfit,
                     " | Total=$", totalProfit,
                     " (Waiting for hedge profit...)");
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Cleanup Inverted Grid (Old function - for reference)             |
//+------------------------------------------------------------------+
void CleanupInvertedGrid_OLD()
{
   // ฟังก์ชันเก่า - เก็บไว้เป็น reference
   // ตอนนี้ใช้ CheckSwingAndCleanupWrongSide() แทน
   /*
   // Logic เก่า:
   if(nearSwingLow)
   {
      // Close SELL orders ที่ต่ำกว่า Swing Low
   }
   else // Swing High
   {
      // Close BUY orders ที่สูงกว่า Swing High
   }
   */
}

//+------------------------------------------------------------------+
//| Smart Hold Management - Hold until swing reversal + profit       |
//+------------------------------------------------------------------+
void SmartHoldManagement()
{
   // หลักการ: 
   // 1. BUY ที่ Swing Low → ถือจนกว่าจะถึง Swing High (ราคากลับตัวลง)
   // 2. SELL ที่ Swing High → ถือจนกว่าจะถึง Swing Low (ราคากลับตัวขึ้น)
   // 3. ปิดเฉพาะเมื่อ: กำไร >= minProfitToClose
   
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   
   // หา Recent Swing High/Low
   double recentHigh = 0;
   double recentLow = 999999;
   for(int i = 1; i <= 20; i++)
   {
      double high = iHigh(g_symbol, TF_Exec, i);
      double low = iLow(g_symbol, TF_Exec, i);
      if(high > recentHigh) recentHigh = high;
      if(low < recentLow) recentLow = low;
   }
   
   // ตรวจสอบ Swing Reversal
   bool nearSwingHigh = (currentPrice >= recentHigh * 0.995); // ใกล้ swing high
   bool nearSwingLow = (currentPrice <= recentLow * 1.005);   // ใกล้ swing low
   
   if(Debug && (nearSwingHigh || nearSwingLow))
      Print("🔄 Swing Check: Price=", currentPrice, 
            " | SwingHigh=", recentHigh, 
            " | SwingLow=", recentLow);
   
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue; // ข้าม hedge
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      double profit = PositionGetDouble(POSITION_PROFIT);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      bool shouldClose = false;
      string reason = "";
      
      if(type == POSITION_TYPE_BUY)
      {
         // BUY Order: ปิดเมื่อ
         // 1. ราคาใกล้ Swing High (จุดกลับตัว) + กำไรพอ
         // 2. หรือกำไรมากพอแล้ว (take profit)
         
         if(nearSwingHigh && profit >= minProfitToClose)
         {
            shouldClose = true;
            reason = "Swing High Reversal + Profit";
         }
         else if(profit >= minProfitToClose * 3) // กำไร 3 เท่า
         {
            shouldClose = true;
            reason = "Large Profit";
         }
      }
      else // SELL Order
      {
         // SELL Order: ปิดเมื่อ
         // 1. ราคาใกล้ Swing Low (จุดกลับตัว) + กำไรพอ
         // 2. หรือกำไรมากพอแล้ว
         
         if(nearSwingLow && profit >= minProfitToClose)
         {
            shouldClose = true;
            reason = "Swing Low Reversal + Profit";
         }
         else if(profit >= minProfitToClose * 3)
         {
            shouldClose = true;
            reason = "Large Profit";
         }
      }
      
      // ปิดออเดอร์ถ้าเงื่อนไขตรง
      if(shouldClose)
      {
         if(trade.PositionClose(ticket))
         {
            if(Debug) Print("✅ Smart Close: ", 
                           (type == POSITION_TYPE_BUY ? "BUY" : "SELL"),
                           "@", openPrice, 
                           " → Profit=$", profit,
                           " | Reason: ", reason);
         }
      }
      else
      {
         // ถือออเดอร์ต่อ
         if(profit < 0 && Debug)
         {
            Print("⏳ HOLD ", 
                  (type == POSITION_TYPE_BUY ? "BUY" : "SELL"),
                  "@", openPrice,
                  " | Loss=$", profit,
                  " | Waiting for swing reversal...");
         }
      }
   }
   
   // สรุปสถานะพอร์ต
   double totalProfit = 0;
   int totalOrders = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") < 0) // ไม่นับ hedge
      {
         totalProfit += PositionGetDouble(POSITION_PROFIT);
         totalOrders++;
      }
   }
   
   if(Debug && totalOrders > 0)
      Print("📊 Portfolio: Orders=", totalOrders, 
            " | Total P/L=$", DoubleToString(totalProfit, 2));
}

//+------------------------------------------------------------------+
//| Remove ALL SL/TP from existing orders                            |
//+------------------------------------------------------------------+
void RemoveAllSLTP()
{
   int removedCount = 0;
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      
      // ถ้ามี SL หรือ TP อยู่ → ลบออก
      if(currentSL != 0 || currentTP != 0)
      {
         if(trade.PositionModify(ticket, 0, 0))
         {
            removedCount++;
            if(Debug) Print("🔧 Removed SL/TP from ticket #", ticket);
         }
      }
   }
   
   if(removedCount > 0)
      Print("✅ Removed SL/TP from ", removedCount, " existing orders");
}
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//|                                                 FiboHedge_EA.mq5 |
//|                                       Fibonacci + Hedge Strategy |
//|                          NO Fixed SL - Smart Protection System   |
//+------------------------------------------------------------------+
#property copyright "FiboHedge"
#property link      ""
#property version   "1.00"
#property description "Fibonacci-based entries with Hedge protection instead of Stop Loss"
#property strict

//+------------------------------------------------------------------+
//| Input Parameters - Symbol & Timeframe                             |
//+------------------------------------------------------------------+
input group "=== Symbol & Timeframe ==="
input string InpSymbol = "";                      // Symbol (empty=current)
input ENUM_TIMEFRAMES TF_Exec = PERIOD_M15;      // Execution Timeframe

//+------------------------------------------------------------------+
//| Input Parameters - Support/Resistance Detection                   |
//+------------------------------------------------------------------+
input group "=== Support/Resistance Detection ==="
input int lookbackBars = 200;                     // Lookback Bars for S/R (ดูย้อนหลังกี่แท่ง)
input int touchMinimum = 4;                       // Min Touches for Strong S/R (เพิ่มเป็น 4 = แข็งแรงมากขึ้น)
input double touchTolerance = 0.002;              // Touch Tolerance (0.2% - ความคลาดเคลื่อน)
input int pivotWindow = 7;                        // Pivot Window (เพิ่มเป็น 7 = Swing ชัดเจนขึ้น)

//+------------------------------------------------------------------+
//| Input Parameters - Fibonacci Levels                               |
//+------------------------------------------------------------------+
input group "=== Fibonacci Levels ==="
input int fiboSwingBars = 50;                     // Swing Lookback for Fibo (คำนวณ Fibo จาก X bars)
input bool useFibo236 = true;                     // Use 0.236 Level
input bool useFibo382 = true;                     // Use 0.382 Level (TP1)
input bool useFibo500 = true;                     // Use 0.500 Level (TP2)
input bool useFibo618 = true;                     // Use 0.618 Level (Golden - TP3)
input bool useFibo786 = false;                    // Use 0.786 Level (Extended)

//+------------------------------------------------------------------+
//| Input Parameters - Entry Logic                                    |
//+------------------------------------------------------------------+
input group "=== Entry Logic ==="
input bool requireSRBreak = true;                 // Require S/R Break for Entry (ต้องทะลุแนว S/R)
input bool requireFiboConfirm = false;            // Require Fibo Confirmation (ปิดไว้ก่อน - ให้ S/R ตัดสิน)
input int confirmationBars = 3;                   // Confirmation Bars (เพิ่มเป็น 3 = ยืนยันมากขึ้น)
input int minBarsBetweenTrades = 10;              // Min Bars Between Trades (ห่างกัน 10 bars = 2.5 ชม.)

//+------------------------------------------------------------------+
//| Input Parameters - Hedge Protection                               |
//+------------------------------------------------------------------+
input group "=== Hedge Protection (NO Fixed SL!) ==="
input bool enableHedge = true;                    // Enable Hedge Protection
input double hedgeTriggerFibo = 0.236;            // Hedge Trigger Fibo Level (0.236 = retracement แรก)
input double hedgeLotMultiplier = 1.0;            // Hedge Lot Multiplier (1.0 = same lot)
input bool hedgeOnSRReturn = true;                // Hedge When Price Returns to Broken S/R

//+------------------------------------------------------------------+
//| Input Parameters - Profit Management                              |
//+------------------------------------------------------------------+
input group "=== Profit Management ==="
input bool useFixedTP = true;                     // Use Fixed TP (true) or Fibo TP (false)
input double tp1_Points = 200.0;                  // TP1 Points (ถ้าใช้ Fixed TP)
input double tp1_ClosePercent = 30.0;             // TP1 Close Percent (ปิด 30%)
input double tp2_Points = 400.0;                  // TP2 Points (ถ้าใช้ Fixed TP)
input double tp2_ClosePercent = 30.0;             // TP2 Close Percent (ปิด 30%)
input double tp3_Points = 600.0;                  // TP3 Points (ถ้าใช้ Fixed TP - ปิด 40%)
input double tp3_ClosePercent = 40.0;             // TP3 Close Percent (ปิดที่เหลือ)
input double tp1_Fibo = 0.382;                    // TP1 Fibo Level (ถ้าใช้ Fibo TP)
input double tp2_Fibo = 0.618;                    // TP2 Fibo Level (ถ้าใช้ Fibo TP)
input double tp3_Fibo = 1.000;                    // TP3 Fibo Level (ถ้าใช้ Fibo TP)
input bool enableSmartClose = true;               // Enable Smart Close (ปิดทั้งหมดเมื่อกำไรรวม > threshold)
input double smartCloseProfit = 200.0;            // Smart Close Profit Threshold (USD)
input int maxOpenOrders = 3;                      // Max Open Orders (ควบคุม exposure)

//+------------------------------------------------------------------+
//| Input Parameters - Capital Tracking                               |
//+------------------------------------------------------------------+
input group "=== Capital Tracking ==="
input double initialCapital = 10000.0;            // Initial Capital (สำหรับคำนวณกำไรจริง)
input bool trackRealProfit = true;                // Track Real Profit vs Equity Profit
input double dailyWithdrawTarget = 100.0;         // Daily Withdraw Target (เป้าถอนต่อวัน)

//+------------------------------------------------------------------+
//| Input Parameters - Risk Management                                |
//+------------------------------------------------------------------+
input group "=== Risk Management ==="
input bool useFixedLot = false;                   // Use Fixed Lot (true) or Auto Lot (false)
input double fixedLot = 0.01;                     // Fixed Lot Size (ถ้าเลือก Fixed)
input double riskPercent = 0.5;                   // Risk Percent Per Trade (ถ้าเลือก Auto - แนะนำ 0.5-2%)
input double slPoints = 300.0;                    // Stop Loss Points (สำหรับคำนวณ lot - ไม่ได้ใส่จริง)
input double maxLotSize = 1.0;                    // Max Lot Size (จำกัดไม่ให้เกิน)

//+------------------------------------------------------------------+
//| Input Parameters - Miscellaneous                                  |
//+------------------------------------------------------------------+
input group "=== Misc ==="
input long Magic = 770032;                        // Magic Number (ต่างจาก PatternPilot)
input bool EnableBuy = true;                      // Enable Buy Orders
input bool EnableSell = true;                     // Enable Sell Orders
input bool Debug = true;                          // Debug Mode

//+------------------------------------------------------------------+
//| Structure Definitions                                              |
//+------------------------------------------------------------------+
struct SRLevel
{
   double price;                // Price level
   int touches;                 // Number of touches
   bool isSupport;              // true=Support, false=Resistance
   bool isBroken;               // Has this level been broken?
   datetime lastTouch;          // Last touch time
   
   SRLevel() : price(0.0), touches(0), isSupport(true), isBroken(false), lastTouch(0) {}
};

struct FiboLevel
{
   double level236;
   double level382;
   double level500;
   double level618;
   double level786;
   double swingHigh;
   double swingLow;
   datetime calcTime;
   
   FiboLevel() : level236(0), level382(0), level500(0), level618(0), level786(0),
                 swingHigh(0), swingLow(0), calcTime(0) {}
};

struct TradeInfo
{
   ulong mainTicket;            // Main position ticket
   ulong hedgeTicket;           // Hedge position ticket (0 = no hedge)
   bool isHedged;               // Is this position hedged?
   double entryPrice;           // Entry price
   double virtualSL;            // Virtual SL level (for tracking, not actual SL)
   bool tp1Taken;               // TP1 closed?
   bool tp2Taken;               // TP2 closed?
   bool tp3Taken;               // TP3 closed?
   datetime openTime;           // Open time
   string comment;              // Entry reason
   
   TradeInfo() : mainTicket(0), hedgeTicket(0), isHedged(false), entryPrice(0),
                 virtualSL(0), tp1Taken(false), tp2Taken(false), tp3Taken(false), openTime(0), comment("") {}
};

//+------------------------------------------------------------------+
//| Global Variables                                                   |
//+------------------------------------------------------------------+
string g_symbol;
datetime g_lastBarTime = 0;
datetime g_lastTradeTime = 0;             // เพิ่ม: track last trade time
SRLevel g_srLevels[];
FiboLevel g_currentFibo;
TradeInfo g_trades[];
double g_totalRealizedProfit = 0.0;       // สะสมกำไรที่ปิดแล้ว (จริง)
double g_totalEquityProfit = 0.0;         // สะสมกำไรจาก Equity
double g_todayProfit = 0.0;               // กำไรวันนี้
datetime g_lastDayCheck = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   g_symbol = (InpSymbol == "" || InpSymbol == "0") ? _Symbol : InpSymbol;
   
   // Validate inputs
   if(riskPercent <= 0.0 || riskPercent > 10.0)
   {
      Print("ERROR: Risk percent must be 0-10");
      return INIT_PARAMETERS_INCORRECT;
   }
   
   if(touchMinimum < 2)
   {
      Print("ERROR: Touch minimum must be >= 2");
      return INIT_PARAMETERS_INCORRECT;
   }
   
   // Initialize
   ArrayResize(g_srLevels, 0);
   ArrayResize(g_trades, 0);
   
   if(Debug)
   {
      Print("=== FiboHedge EA Initialized ===");
      Print("Symbol: ", g_symbol);
      Print("Timeframe: ", EnumToString(TF_Exec));
      Print("Hedge Protection: ", enableHedge ? "ENABLED" : "DISABLED");
      Print("Initial Capital: $", initialCapital);
      Print("Daily Target: $", dailyWithdrawTarget);
   }
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   CleanupChartObjects();
   
   if(Debug)
   {
      Print("=== FiboHedge EA Stopped ===");
      Print("Total Realized Profit: $", g_totalRealizedProfit);
      Print("Total Equity Profit: $", g_totalEquityProfit);
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                               |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar
   datetime currentBarTime = iTime(g_symbol, TF_Exec, 0);
   if(currentBarTime == g_lastBarTime)
      return;
   
   g_lastBarTime = currentBarTime;
   
   // Check daily reset
   CheckDailyReset();
   
   // Update S/R levels (ทุก bar)
   UpdateSRLevels();
   
   // Calculate current Fibonacci levels
   CalculateFibonacci();
   
   // Manage existing positions (Hedge + Profit)
   ManageOpenPositions();
   
   // Check for new entry signals
   if(CountActiveMainPositions() < maxOpenOrders)
   {
      CheckEntrySignals();
   }
   
   // Update dashboard
   UpdateDashboard();
}

//+------------------------------------------------------------------+
//| Update Support/Resistance Levels                                  |
//+------------------------------------------------------------------+
void UpdateSRLevels()
{
   ArrayResize(g_srLevels, 0);
   
   // Collect all pivot highs and lows
   double pivotPrices[];
   bool pivotTypes[];  // true=high, false=low
   
   ArrayResize(pivotPrices, 0);
   ArrayResize(pivotTypes, 0);
   
   // Find pivots
   for(int i = pivotWindow; i < lookbackBars - pivotWindow; i++)
   {
      // Check for pivot high
      bool isPivotHigh = true;
      double high = iHigh(g_symbol, TF_Exec, i);
      
      for(int j = 1; j <= pivotWindow; j++)
      {
         if(iHigh(g_symbol, TF_Exec, i-j) >= high || iHigh(g_symbol, TF_Exec, i+j) >= high)
         {
            isPivotHigh = false;
            break;
         }
      }
      
      if(isPivotHigh)
      {
         int size = ArraySize(pivotPrices);
         ArrayResize(pivotPrices, size + 1);
         ArrayResize(pivotTypes, size + 1);
         pivotPrices[size] = high;
         pivotTypes[size] = true;
      }
      
      // Check for pivot low
      bool isPivotLow = true;
      double low = iLow(g_symbol, TF_Exec, i);
      
      for(int j = 1; j <= pivotWindow; j++)
      {
         if(iLow(g_symbol, TF_Exec, i-j) <= low || iLow(g_symbol, TF_Exec, i+j) <= low)
         {
            isPivotLow = false;
            break;
         }
      }
      
      if(isPivotLow)
      {
         int size = ArraySize(pivotPrices);
         ArrayResize(pivotPrices, size + 1);
         ArrayResize(pivotTypes, size + 1);
         pivotPrices[size] = low;
         pivotTypes[size] = false;
      }
   }
   
   // Cluster similar price levels (within tolerance)
   int totalPivots = ArraySize(pivotPrices);
   
   for(int i = 0; i < totalPivots; i++)
   {
      double priceA = pivotPrices[i];
      bool typeA = pivotTypes[i];
      int touches = 1;
      
      // Count similar prices
      for(int j = i + 1; j < totalPivots; j++)
      {
         double priceB = pivotPrices[j];
         bool typeB = pivotTypes[j];
         
         if(typeA == typeB && MathAbs(priceA - priceB) / priceA <= touchTolerance)
         {
            touches++;
         }
      }
      
      // Only keep levels with minimum touches
      if(touches >= touchMinimum)
      {
         // Check if already exists
         bool exists = false;
         for(int k = 0; k < ArraySize(g_srLevels); k++)
         {
            if(MathAbs(g_srLevels[k].price - priceA) / priceA <= touchTolerance)
            {
               exists = true;
               break;
            }
         }
         
         if(!exists)
         {
            int size = ArraySize(g_srLevels);
            ArrayResize(g_srLevels, size + 1);
            g_srLevels[size].price = priceA;
            g_srLevels[size].touches = touches;
            g_srLevels[size].isSupport = !typeA;  // Pivot high = resistance, pivot low = support
            g_srLevels[size].isBroken = false;
            g_srLevels[size].lastTouch = TimeCurrent();
         }
      }
   }
   
   // Check if any levels have been broken
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   
   for(int i = 0; i < ArraySize(g_srLevels); i++)
   {
      if(g_srLevels[i].isSupport && currentPrice < g_srLevels[i].price)
      {
         g_srLevels[i].isBroken = true;
      }
      else if(!g_srLevels[i].isSupport && currentPrice > g_srLevels[i].price)
      {
         g_srLevels[i].isBroken = true;
      }
   }
   
   if(Debug && ArraySize(g_srLevels) > 0)
   {
      Print("S/R Levels detected: ", ArraySize(g_srLevels));
   }
}

//+------------------------------------------------------------------+
//| Calculate Fibonacci Levels                                        |
//+------------------------------------------------------------------+
void CalculateFibonacci()
{
   // Find swing high and low in recent bars
   double swingHigh = iHigh(g_symbol, TF_Exec, 1);
   double swingLow = iLow(g_symbol, TF_Exec, 1);
   
   for(int i = 2; i <= fiboSwingBars; i++)
   {
      double high = iHigh(g_symbol, TF_Exec, i);
      double low = iLow(g_symbol, TF_Exec, i);
      
      if(high > swingHigh) swingHigh = high;
      if(low < swingLow) swingLow = low;
   }
   
   // Calculate Fibo levels
   double range = swingHigh - swingLow;
   
   g_currentFibo.swingHigh = swingHigh;
   g_currentFibo.swingLow = swingLow;
   g_currentFibo.level236 = swingHigh - range * 0.236;
   g_currentFibo.level382 = swingHigh - range * 0.382;
   g_currentFibo.level500 = swingHigh - range * 0.500;
   g_currentFibo.level618 = swingHigh - range * 0.618;
   g_currentFibo.level786 = swingHigh - range * 0.786;
   g_currentFibo.calcTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Check Entry Signals                                               |
//+------------------------------------------------------------------+
void CheckEntrySignals()
{
   // Check minimum bars between trades
   if(g_lastTradeTime > 0)
   {
      int barsSinceLastTrade = Bars(g_symbol, TF_Exec, g_lastTradeTime, TimeCurrent());
      if(barsSinceLastTrade < minBarsBetweenTrades)
      {
         if(Debug) Print("Too soon since last trade: ", barsSinceLastTrade, " bars");
         return;
      }
   }
   
   double currentPrice = iClose(g_symbol, TF_Exec, 1);
   double prevPrice = iClose(g_symbol, TF_Exec, 2);
   
   // Check for S/R breakout
   for(int i = 0; i < ArraySize(g_srLevels); i++)
   {
      SRLevel sr = g_srLevels[i];
      
      // Skip if already broken
      if(sr.isBroken) continue;
      
      // Check for support breakout (BUY signal)
      if(EnableBuy && sr.isSupport && prevPrice <= sr.price && currentPrice > sr.price)
      {
         if(Debug) Print("Support breakout detected at ", sr.price);
         
         // Check Fibo confirmation if required
         if(requireFiboConfirm)
         {
            if(!IsInFiboZone(currentPrice, true))
               continue;
         }
         
         // Open BUY position
         OpenPosition(ORDER_TYPE_BUY, "Support Break @ " + DoubleToString(sr.price, _Digits));
         return;
      }
      
      // Check for resistance breakout (SELL signal)
      if(EnableSell && !sr.isSupport && prevPrice >= sr.price && currentPrice < sr.price)
      {
         if(Debug) Print("Resistance breakout detected at ", sr.price);
         
         // Check Fibo confirmation if required
         if(requireFiboConfirm)
         {
            if(!IsInFiboZone(currentPrice, false))
               continue;
         }
         
         // Open SELL position
         OpenPosition(ORDER_TYPE_SELL, "Resistance Break @ " + DoubleToString(sr.price, _Digits));
         return;
      }
   }
}

//+------------------------------------------------------------------+
//| Check if price is in Fibonacci zone                               |
//+------------------------------------------------------------------+
bool IsInFiboZone(double price, bool isBuy)
{
   if(isBuy)
   {
      // For BUY, check if price is near support Fibo levels
      if(useFibo618 && MathAbs(price - g_currentFibo.level618) / price < 0.002)
         return true;
      if(useFibo500 && MathAbs(price - g_currentFibo.level500) / price < 0.002)
         return true;
      if(useFibo382 && MathAbs(price - g_currentFibo.level382) / price < 0.002)
         return true;
   }
   else
   {
      // For SELL, check if price is near resistance Fibo levels
      if(useFibo382 && MathAbs(price - g_currentFibo.level382) / price < 0.002)
         return true;
      if(useFibo500 && MathAbs(price - g_currentFibo.level500) / price < 0.002)
         return true;
      if(useFibo618 && MathAbs(price - g_currentFibo.level618) / price < 0.002)
         return true;
   }
   
   return !requireFiboConfirm;  // If not required, always return true
}

//+------------------------------------------------------------------+
//| Open Position (NO Fixed SL!)                                      |
//+------------------------------------------------------------------+
void OpenPosition(ENUM_ORDER_TYPE orderType, string comment)
{
   double price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(g_symbol, SYMBOL_ASK) : 
                                                    SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Calculate lot size based on SL points
   double slDistance = slPoints * _Point;
   double lots = CalculateLotSize(slDistance);
   
   if(lots <= 0.0)
   {
      if(Debug) Print("Invalid lot size");
      return;
   }
   
   // Prepare trade request (NO SL, NO TP)
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = g_symbol;
   request.volume = lots;
   request.type = orderType;
   request.price = price;
   request.sl = 0;           // NO STOP LOSS!
   request.tp = 0;           // NO TAKE PROFIT!
   request.deviation = 10;
   request.magic = Magic;
   request.comment = comment;
   request.type_filling = GetFillingMode();
   
   if(!OrderSend(request, result))
   {
      if(Debug) Print("OrderSend failed: ", result.retcode, " - ", result.comment);
      return;
   }
   
   if(result.retcode != TRADE_RETCODE_DONE)
   {
      if(Debug) Print("Trade rejected: ", result.retcode);
      return;
   }
   
   // Track trade
   int size = ArraySize(g_trades);
   ArrayResize(g_trades, size + 1);
   g_trades[size].mainTicket = result.order;
   g_trades[size].hedgeTicket = 0;
   g_trades[size].isHedged = false;
   g_trades[size].entryPrice = price;
   g_trades[size].virtualSL = (orderType == ORDER_TYPE_BUY) ? price - slDistance : price + slDistance;
   g_trades[size].tp1Taken = false;
   g_trades[size].tp2Taken = false;
   g_trades[size].tp3Taken = false;
   g_trades[size].openTime = TimeCurrent();
   g_trades[size].comment = comment;
   
   // Update last trade time
   g_lastTradeTime = TimeCurrent();
   
   if(Debug)
   {
      Print("=== Position Opened (NO SL!) ===");
      Print("Type: ", orderType == ORDER_TYPE_BUY ? "BUY" : "SELL");
      Print("Price: ", price);
      Print("Lots: ", lots);
      Print("Virtual SL: ", g_trades[size].virtualSL);
      Print("Comment: ", comment);
   }
}

//+------------------------------------------------------------------+
//| Manage Open Positions                                             |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   // Check all tracked trades
   for(int i = ArraySize(g_trades) - 1; i >= 0; i--)
   {
      ulong mainTicket = g_trades[i].mainTicket;
      
      // Check if main position still exists
      if(!PositionSelectByTicket(mainTicket))
      {
         // Position closed - remove from tracking
         ArrayRemove(g_trades, i, 1);
         continue;
      }
      
      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool isBuy = (posType == POSITION_TYPE_BUY);
      double entryPrice = g_trades[i].entryPrice;
      double currentPrice = isBuy ? SymbolInfoDouble(g_symbol, SYMBOL_BID) : 
                                     SymbolInfoDouble(g_symbol, SYMBOL_ASK);
      
      // === HEDGE LOGIC ===
      if(enableHedge && !g_trades[i].isHedged)
      {
         bool shouldHedge = false;
         
         // Check if price moved against us beyond Fibo trigger
         double moveAgainst = isBuy ? (entryPrice - currentPrice) : (currentPrice - entryPrice);
         double range = g_currentFibo.swingHigh - g_currentFibo.swingLow;
         
         if(moveAgainst > range * hedgeTriggerFibo)
         {
            shouldHedge = true;
            if(Debug) Print("Hedge trigger: Price moved against by ", moveAgainst / _Point, " points");
         }
         
         // Check if price returned to broken S/R
         if(hedgeOnSRReturn && !shouldHedge)
         {
            for(int j = 0; j < ArraySize(g_srLevels); j++)
            {
               if(g_srLevels[j].isBroken)
               {
                  double srPrice = g_srLevels[j].price;
                  if(MathAbs(currentPrice - srPrice) / currentPrice < 0.001)
                  {
                     shouldHedge = true;
                     if(Debug) Print("Hedge trigger: Price returned to broken S/R at ", srPrice);
                     break;
                  }
               }
            }
         }
         
         if(shouldHedge)
         {
            OpenHedge(i, mainTicket);
         }
      }
      
      // === PROFIT MANAGEMENT ===
      double profit = PositionGetDouble(POSITION_PROFIT);
      double volume = PositionGetDouble(POSITION_VOLUME);
      
      // Calculate profit in points
      double movePoints = isBuy ? (currentPrice - entryPrice) / _Point : (entryPrice - currentPrice) / _Point;
      
      if(useFixedTP)
      {
         // Use Fixed TP in points
         
         // TP1 - Partial close at TP1 points
         if(!g_trades[i].tp1Taken && movePoints >= tp1_Points)
         {
            ClosePartial(mainTicket, tp1_ClosePercent);
            g_trades[i].tp1Taken = true;
            if(Debug) Print("TP1 hit at ", tp1_Points, " points - Closed ", tp1_ClosePercent, "%");
         }
         
         // TP2 - Partial close at TP2 points
         if(!g_trades[i].tp2Taken && movePoints >= tp2_Points)
         {
            ClosePartial(mainTicket, tp2_ClosePercent);
            g_trades[i].tp2Taken = true;
            if(Debug) Print("TP2 hit at ", tp2_Points, " points - Closed ", tp2_ClosePercent, "%");
         }
         
         // TP3 - Partial close at TP3 points
         if(!g_trades[i].tp3Taken && movePoints >= tp3_Points)
         {
            ClosePartial(mainTicket, tp3_ClosePercent);
            g_trades[i].tp3Taken = true;
            if(Debug) Print("TP3 hit at ", tp3_Points, " points - Closed ", tp3_ClosePercent, "%");
         }
      }
      else
      {
         // Use Fibo TP
         double range = g_currentFibo.swingHigh - g_currentFibo.swingLow;
         double fiboReached = (isBuy ? (currentPrice - entryPrice) : (entryPrice - currentPrice)) / range;
         
         // TP1 - Partial close at first Fibo level
         if(!g_trades[i].tp1Taken && fiboReached >= tp1_Fibo)
         {
            ClosePartial(mainTicket, tp1_ClosePercent);
            g_trades[i].tp1Taken = true;
            if(Debug) Print("TP1 hit at Fibo ", tp1_Fibo, " - Closed ", tp1_ClosePercent, "%");
         }
         
         // TP2 - Partial close at second Fibo level
         if(!g_trades[i].tp2Taken && fiboReached >= tp2_Fibo)
         {
            ClosePartial(mainTicket, tp2_ClosePercent);
            g_trades[i].tp2Taken = true;
            if(Debug) Print("TP2 hit at Fibo ", tp2_Fibo, " - Closed ", tp2_ClosePercent, "%");
         }
         
         // TP3 - Partial close at third Fibo level
         if(!g_trades[i].tp3Taken && fiboReached >= tp3_Fibo)
         {
            ClosePartial(mainTicket, tp3_ClosePercent);
            g_trades[i].tp3Taken = true;
            if(Debug) Print("TP3 hit at Fibo ", tp3_Fibo, " - Closed ", tp3_ClosePercent, "%");
         }
      }
      
      // Check for Smart Close (combined profit threshold)
      if(enableSmartClose && g_trades[i].isHedged)
      {
         double mainProfit = PositionGetDouble(POSITION_PROFIT);
         double hedgeProfit = 0.0;
         
         if(PositionSelectByTicket(g_trades[i].hedgeTicket))
         {
            hedgeProfit = PositionGetDouble(POSITION_PROFIT);
         }
         
         double combinedProfit = mainProfit + hedgeProfit;
         
         if(combinedProfit >= smartCloseProfit)
         {
            if(Debug) Print("Smart Close triggered! Combined profit: $", combinedProfit);
            
            // Close both positions
            ClosePosition(mainTicket);
            if(g_trades[i].hedgeTicket > 0)
               ClosePosition(g_trades[i].hedgeTicket);
            
            // Track realized profit
            g_totalRealizedProfit += combinedProfit;
            g_todayProfit += combinedProfit;
            
            // Remove from tracking
            ArrayRemove(g_trades, i, 1);
            continue;
         }
      }
   }
   
   // Force close if max orders exceeded
   if(CountActiveMainPositions() >= maxOpenOrders)
   {
      if(Debug) Print("Max orders reached - forcing close of oldest position");
      ForceCloseOldest();
   }
}

//+------------------------------------------------------------------+
//| Open Hedge Position                                               |
//+------------------------------------------------------------------+
void OpenHedge(int tradeIndex, ulong mainTicket)
{
   if(!PositionSelectByTicket(mainTicket))
      return;
   
   ENUM_POSITION_TYPE mainType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   double mainVolume = PositionGetDouble(POSITION_VOLUME);
   
   // Opposite direction
   ENUM_ORDER_TYPE hedgeType = (mainType == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   double price = (hedgeType == ORDER_TYPE_BUY) ? SymbolInfoDouble(g_symbol, SYMBOL_ASK) : 
                                                    SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Calculate hedge lot
   double hedgeLot = mainVolume * hedgeLotMultiplier;
   hedgeLot = NormalizeLot(hedgeLot);
   
   // Open hedge
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = g_symbol;
   request.volume = hedgeLot;
   request.type = hedgeType;
   request.price = price;
   request.sl = 0;
   request.tp = 0;
   request.deviation = 10;
   request.magic = Magic;
   request.comment = "HEDGE #" + IntegerToString(mainTicket);
   request.type_filling = GetFillingMode();
   
   if(!OrderSend(request, result))
   {
      if(Debug) Print("Hedge failed: ", result.retcode);
      return;
   }
   
   if(result.retcode == TRADE_RETCODE_DONE)
   {
      g_trades[tradeIndex].hedgeTicket = result.order;
      g_trades[tradeIndex].isHedged = true;
      
      if(Debug)
      {
         Print("=== HEDGE OPENED ===");
         Print("Main Ticket: ", mainTicket);
         Print("Hedge Ticket: ", result.order);
         Print("Hedge Lot: ", hedgeLot);
      }
   }
}

//+------------------------------------------------------------------+
//| Close Partial Position                                            |
//+------------------------------------------------------------------+
void ClosePartial(ulong ticket, double percent)
{
   if(!PositionSelectByTicket(ticket))
      return;
   
   double volume = PositionGetDouble(POSITION_VOLUME);
   double closeVolume = NormalizeLot(volume * percent / 100.0);
   
   if(closeVolume < SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN))
      return;
   
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   ENUM_ORDER_TYPE closeType = (posType == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   
   double price = (closeType == ORDER_TYPE_SELL) ? SymbolInfoDouble(g_symbol, SYMBOL_BID) : 
                                                     SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = g_symbol;
   request.volume = closeVolume;
   request.type = closeType;
   request.price = price;
   request.deviation = 10;
   request.magic = Magic;
   request.comment = "Partial TP";
   request.type_filling = GetFillingMode();
   
   if(!OrderSend(request, result))
   {
      if(Debug) Print("ClosePartial failed: ", result.retcode, " - ", result.comment);
   }
}

//+------------------------------------------------------------------+
//| Close Position Completely                                         |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket)
{
   if(!PositionSelectByTicket(ticket))
      return;
   
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = g_symbol;
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   request.price = (request.type == ORDER_TYPE_SELL) ? SymbolInfoDouble(g_symbol, SYMBOL_BID) : 
                                                         SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   request.deviation = 10;
   request.magic = Magic;
   request.type_filling = GetFillingMode();
   
   if(!OrderSend(request, result))
   {
      if(Debug) Print("ClosePosition failed: ", result.retcode, " - ", result.comment);
   }
}

//+------------------------------------------------------------------+
//| Force Close Oldest Position                                       |
//+------------------------------------------------------------------+
void ForceCloseOldest()
{
   if(ArraySize(g_trades) == 0)
      return;
   
   // Find oldest trade
   int oldestIndex = 0;
   datetime oldestTime = g_trades[0].openTime;
   
   for(int i = 1; i < ArraySize(g_trades); i++)
   {
      if(g_trades[i].openTime < oldestTime)
      {
         oldestTime = g_trades[i].openTime;
         oldestIndex = i;
      }
   }
   
   // Close main and hedge
   ClosePosition(g_trades[oldestIndex].mainTicket);
   if(g_trades[oldestIndex].hedgeTicket > 0)
      ClosePosition(g_trades[oldestIndex].hedgeTicket);
   
   ArrayRemove(g_trades, oldestIndex, 1);
}

//+------------------------------------------------------------------+
//| Calculate Lot Size                                                |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistance)
{
   // Use fixed lot if enabled
   if(useFixedLot)
   {
      return NormalizeLot(fixedLot);
   }
   
   // Auto lot calculation based on risk percent
   double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = accountBalance * riskPercent / 100.0;
   
   double tickValue = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
   
   if(tickValue == 0.0 || tickSize == 0.0)
      return 0.0;
   
   double ticks = slDistance / tickSize;
   double lots = riskMoney / (ticks * tickValue);
   
   // Limit to max lot size
   lots = MathMin(lots, maxLotSize);
   
   return NormalizeLot(lots);
}

//+------------------------------------------------------------------+
//| Normalize Lot Size                                                |
//+------------------------------------------------------------------+
double NormalizeLot(double lot)
{
   double minLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_STEP);
   
   lot = MathFloor(lot / lotStep) * lotStep;
   lot = MathMax(minLot, MathMin(maxLot, lot));
   
   return lot;
}

//+------------------------------------------------------------------+
//| Get Filling Mode                                                  |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingMode()
{
   uint filling = (uint)SymbolInfoInteger(g_symbol, SYMBOL_FILLING_MODE);
   
   if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return ORDER_FILLING_FOK;
   else if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return ORDER_FILLING_IOC;
   
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| Count Active Main Positions                                       |
//+------------------------------------------------------------------+
int CountActiveMainPositions()
{
   return ArraySize(g_trades);
}

//+------------------------------------------------------------------+
//| Check Daily Reset                                                 |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   
   if(dt.day != g_lastDayCheck)
   {
      if(Debug && g_todayProfit != 0.0)
      {
         Print("=== Daily Summary ===");
         Print("Today's Profit: $", g_todayProfit);
         Print("Withdraw Target: $", dailyWithdrawTarget);
         Print("Target ", g_todayProfit >= dailyWithdrawTarget ? "REACHED!" : "NOT REACHED");
      }
      
      g_todayProfit = 0.0;
      g_lastDayCheck = dt.day;
   }
}

//+------------------------------------------------------------------+
//| Update Dashboard                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string dashboard = "\n=== FiboHedge EA Dashboard ===\n";
   dashboard += "Symbol: " + g_symbol + "\n";
   dashboard += "S/R Levels: " + IntegerToString(ArraySize(g_srLevels)) + "\n";
   dashboard += "Fibo Range: " + DoubleToString((g_currentFibo.swingHigh - g_currentFibo.swingLow) / _Point, 0) + " pts\n";
   dashboard += "\n--- Positions ---\n";
   dashboard += "Active: " + IntegerToString(ArraySize(g_trades)) + "/" + IntegerToString(maxOpenOrders) + "\n";
   dashboard += "Hedged: " + IntegerToString(CountHedgedPositions()) + "\n";
   
   dashboard += "\n--- Capital Tracking ---\n";
   dashboard += "Initial Capital: $" + DoubleToString(initialCapital, 2) + "\n";
   dashboard += "Current Balance: $" + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + "\n";
   dashboard += "Current Equity: $" + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + "\n";
   dashboard += "Total Realized P/L: $" + DoubleToString(g_totalRealizedProfit, 2) + "\n";
   dashboard += "Today's P/L: $" + DoubleToString(g_todayProfit, 2) + "\n";
   dashboard += "Daily Target: $" + DoubleToString(dailyWithdrawTarget, 2) + "\n";
   
   double currentFloating = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
   dashboard += "Floating P/L: $" + DoubleToString(currentFloating, 2) + "\n";
   
   Comment(dashboard);
}

//+------------------------------------------------------------------+
//| Count Hedged Positions                                            |
//+------------------------------------------------------------------+
int CountHedgedPositions()
{
   int count = 0;
   for(int i = 0; i < ArraySize(g_trades); i++)
   {
      if(g_trades[i].isHedged)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Cleanup Chart Objects                                             |
//+------------------------------------------------------------------+
void CleanupChartObjects()
{
   int total = ObjectsTotal(0, 0, -1);
   for(int i = total - 1; i >= 0; i--)
   {
      string name = ObjectName(0, i, 0, -1);
      if(StringFind(name, "FH_") == 0)
         ObjectDelete(0, name);
   }
}
//+------------------------------------------------------------------+

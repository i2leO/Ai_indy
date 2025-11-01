//+------------------------------------------------------------------+
//|                                         FiboHedge_Fractal_EA.mq5 |
//|                            Fibonacci + Hedge Strategy + Fractals |
//|                            NO Fixed SL - Smart Protection System |
//+------------------------------------------------------------------+
#property copyright "FiboHedge Fractal Edition"
#property link      ""
#property version   "2.00"
#property description "Entry based on Fractal breaks with Hedge protection"
#property strict

//+------------------------------------------------------------------+
//| Input Parameters - Symbol & Timeframe                             |
//+------------------------------------------------------------------+
input group "=== Symbol & Timeframe ==="
input string InpSymbol = "";                      // Symbol (empty=current)
input ENUM_TIMEFRAMES TF_Exec = PERIOD_M15;      // Execution Timeframe

//+------------------------------------------------------------------+
//| Input Parameters - Fractal Settings                               |
//+------------------------------------------------------------------+
input group "=== Fractal Entry Settings ==="
input int fractalPeriod = 5;                      // Fractal Period (5 = มาตรฐาน Bill Williams)
input int fractalLookback = 50;                   // Fractal Lookback (จำนวน fractals ที่เก็บ)
input bool requireFractalBreak = true;            // Require Fractal Break (ทะลุ fractal ถึงเข้า)
input int confirmationBars = 2;                   // Confirmation Bars (ยืนยันการทะลุ)
input int minBarsBetweenTrades = 10;              // Min Bars Between Trades

//+------------------------------------------------------------------+
//| Input Parameters - Hedge Protection                               |
//+------------------------------------------------------------------+
input group "=== Hedge Protection (NO Fixed SL!) ==="
input bool enableHedge = true;                    // Enable Hedge Protection
input double hedgeTriggerFibo = 0.236;            // Hedge Trigger (23.6% retracement)
input double hedgeLotMultiplier = 1.0;            // Hedge Lot Multiplier

//+------------------------------------------------------------------+
//| Input Parameters - Profit Management                              |
//+------------------------------------------------------------------+
input group "=== Profit Management ==="
input bool useFixedTP = true;                     // Use Fixed TP
input double tp1_Points = 200.0;                  // TP1 Points
input double tp1_ClosePercent = 30.0;             // TP1 Close %
input double tp2_Points = 400.0;                  // TP2 Points
input double tp2_ClosePercent = 30.0;             // TP2 Close %
input double tp3_Points = 600.0;                  // TP3 Points
input double tp3_ClosePercent = 40.0;             // TP3 Close %
input bool enableSmartClose = true;               // Smart Close
input double smartCloseProfit = 200.0;            // Smart Close Threshold (USD)
input int maxOpenOrders = 3;                      // Max Open Orders

//+------------------------------------------------------------------+
//| Input Parameters - Risk Management                                |
//+------------------------------------------------------------------+
input group "=== Risk Management ==="
input bool useFixedLot = false;                   // Use Fixed Lot
input double fixedLot = 0.01;                     // Fixed Lot Size
input double riskPercent = 0.5;                   // Risk Percent
input double slPoints = 300.0;                    // SL Points (for calculation)
input double maxLotSize = 1.0;                    // Max Lot Size

//+------------------------------------------------------------------+
//| Input Parameters - Miscellaneous                                  |
//+------------------------------------------------------------------+
input group "=== Misc ==="
input long Magic = 770033;                        // Magic Number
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

// Fractal Storage
struct FractalLevel
{
   double price;
   datetime time;
   bool isHigh;     // true = fractal high, false = fractal low
   bool isBroken;
};

FractalLevel g_fractals[];
datetime g_lastBarTime = 0;

// Portfolio Hedge
struct PortfolioHedge
{
   ulong hedgeTicket;
   double hedgeLots;
   bool isActive;
   datetime openTime;
};

PortfolioHedge g_buyHedge;   // Hedge for SELL-dominant portfolio
PortfolioHedge g_sellHedge;  // Hedge for BUY-dominant portfolio

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   g_symbol = (InpSymbol == "") ? _Symbol : InpSymbol;
   
   if(!SymbolInfoDouble(g_symbol, SYMBOL_POINT, g_point))
   {
      Print("❌ Symbol not found: ", g_symbol);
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
   
   // Initialize hedge structures
   g_buyHedge.isActive = false;
   g_sellHedge.isActive = false;
   
   ArrayResize(g_fractals, 0);
   
   Print("✅ FiboHedge Fractal EA initialized on ", g_symbol);
   Print("   Fractal Period: ", fractalPeriod);
   Print("   Hedge Protection: ", enableHedge ? "ENABLED" : "DISABLED");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("FiboHedge Fractal EA stopped");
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
      
      // Update fractals
      UpdateFractals();
      
      // Check for entry signals
      CheckForEntry();
   }
   
   // Manage positions (every tick)
   ManagePositions();
   
   // Manage portfolio hedge
   if(enableHedge)
      ManagePortfolioHedge();
}

//+------------------------------------------------------------------+
//| Update Fractals                                                    |
//+------------------------------------------------------------------+
void UpdateFractals()
{
   // Find fractal highs and lows
   // Fractal High: middle bar is highest of 5 bars (2 left, 2 right)
   // Fractal Low: middle bar is lowest of 5 bars (2 left, 2 right)
   
   int shift = fractalPeriod / 2 + 1;  // Start from bar that can have fractals
   
   for(int i = shift; i < shift + 10; i++)  // Check last 10 bars for new fractals
   {
      // Check Fractal High
      bool isFractalHigh = true;
      double middleHigh = iHigh(g_symbol, TF_Exec, i);
      
      for(int j = 1; j <= fractalPeriod / 2; j++)
      {
         if(iHigh(g_symbol, TF_Exec, i - j) >= middleHigh || 
            iHigh(g_symbol, TF_Exec, i + j) >= middleHigh)
         {
            isFractalHigh = false;
            break;
         }
      }
      
      if(isFractalHigh)
      {
         // Add fractal high if not exists
         datetime fractalTime = iTime(g_symbol, TF_Exec, i);
         if(!FractalExists(middleHigh, fractalTime))
         {
            AddFractal(middleHigh, fractalTime, true);
            if(Debug) Print("🔺 New Fractal HIGH: ", middleHigh, " at bar ", i);
         }
      }
      
      // Check Fractal Low
      bool isFractalLow = true;
      double middleLow = iLow(g_symbol, TF_Exec, i);
      
      for(int j = 1; j <= fractalPeriod / 2; j++)
      {
         if(iLow(g_symbol, TF_Exec, i - j) <= middleLow || 
            iLow(g_symbol, TF_Exec, i + j) <= middleLow)
         {
            isFractalLow = false;
            break;
         }
      }
      
      if(isFractalLow)
      {
         // Add fractal low if not exists
         datetime fractalTime = iTime(g_symbol, TF_Exec, i);
         if(!FractalExists(middleLow, fractalTime))
         {
            AddFractal(middleLow, fractalTime, false);
            if(Debug) Print("🔻 New Fractal LOW: ", middleLow, " at bar ", i);
         }
      }
   }
   
   // Remove old fractals (keep only recent ones)
   if(ArraySize(g_fractals) > fractalLookback)
   {
      int toRemove = ArraySize(g_fractals) - fractalLookback;
      ArrayRemove(g_fractals, 0, toRemove);
   }
   
   // Update broken status
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   for(int i = 0; i < ArraySize(g_fractals); i++)
   {
      if(g_fractals[i].isHigh && currentPrice > g_fractals[i].price)
         g_fractals[i].isBroken = true;
      else if(!g_fractals[i].isHigh && currentPrice < g_fractals[i].price)
         g_fractals[i].isBroken = true;
   }
}

//+------------------------------------------------------------------+
//| Check if fractal already exists                                   |
//+------------------------------------------------------------------+
bool FractalExists(double price, datetime time)
{
   for(int i = 0; i < ArraySize(g_fractals); i++)
   {
      if(MathAbs(g_fractals[i].price - price) < g_point * 10 && 
         g_fractals[i].time == time)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Add new fractal                                                    |
//+------------------------------------------------------------------+
void AddFractal(double price, datetime time, bool isHigh)
{
   int size = ArraySize(g_fractals);
   ArrayResize(g_fractals, size + 1);
   g_fractals[size].price = price;
   g_fractals[size].time = time;
   g_fractals[size].isHigh = isHigh;
   g_fractals[size].isBroken = false;
}

//+------------------------------------------------------------------+
//| Check for entry signals based on fractal breaks                   |
//+------------------------------------------------------------------+
void CheckForEntry()
{
   // Count open positions
   int buyCount = 0, sellCount = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue;  // Skip hedges
      
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         buyCount++;
      else
         sellCount++;
   }
   
   if(buyCount + sellCount >= maxOpenOrders)
      return;  // Max orders reached
   
   // Get current price
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Check for BUY signal: price breaks above fractal high
   if(EnableBuy)
   {
      // หา fractal high ที่ยังไม่ถูกทะลุ และอยู่ด้านล่างราคาปัจจุบัน
      for(int idx = ArraySize(g_fractals) - 1; idx >= 0; idx--)
      {
         if(!g_fractals[idx].isHigh) continue;  // ข้าม fractal low
         if(g_fractals[idx].isBroken) continue;  // ข้าม fractal ที่ทะลุแล้ว
         if(g_fractals[idx].price >= currentPrice) continue;  // ต้องอยู่ด้านล่างราคาปัจจุบัน
         
         double fractalPrice = g_fractals[idx].price;
         
         // เช็คว่าราคา bar ปัจจุบันทะลุขึ้นไปแล้ว
         if(currentPrice > fractalPrice)
         {
            // เช็ค confirmation: ราคา close ของ 1-2 bars ล่าสุด ต้องอยู่เหนือ fractal
            bool confirmed = true;
            if(requireFractalBreak)
            {
               for(int i = 0; i <= confirmationBars - 1; i++)
               {
                  double closePrice = iClose(g_symbol, TF_Exec, i);
                  if(closePrice <= fractalPrice)
                  {
                     confirmed = false;
                     break;
                  }
               }
            }
            
            if(confirmed)
            {
               // Mark fractal as broken
               g_fractals[idx].isBroken = true;
               
               // Open BUY
               double lots = CalculateLotSize();
               if(lots > 0)
               {
                  string comment = "Fractal_BUY@" + DoubleToString(fractalPrice, _Digits);
                  if(trade.Buy(lots, g_symbol, ask, 0, 0, comment))
                  {
                     if(Debug) Print("✅ BUY opened: Fractal HIGH break at ", fractalPrice, " (current=", currentPrice, ")");
                  }
               }
               
               break;  // เข้า order แล้ว ออกจาก loop
            }
         }
      }
   }
   
   // Check for SELL signal: price breaks below fractal low
   if(EnableSell)
   {
      // หา fractal low ที่ยังไม่ถูกทะลุ และอยู่ด้านบนราคาปัจจุบัน
      for(int idx = ArraySize(g_fractals) - 1; idx >= 0; idx--)
      {
         if(g_fractals[idx].isHigh) continue;  // ข้าม fractal high
         if(g_fractals[idx].isBroken) continue;  // ข้าม fractal ที่ทะลุแล้ว
         if(g_fractals[idx].price <= currentPrice) continue;  // ต้องอยู่ด้านบนราคาปัจจุบัน
         
         double fractalPrice = g_fractals[idx].price;
         
         // เช็คว่าราคา bar ปัจจุบันทะลุลงไปแล้ว
         if(currentPrice < fractalPrice)
         {
            // เช็ค confirmation: ราคา close ของ 1-2 bars ล่าสุด ต้องอยู่ใต้ fractal
            bool confirmed = true;
            if(requireFractalBreak)
            {
               for(int i = 0; i <= confirmationBars - 1; i++)
               {
                  double closePrice = iClose(g_symbol, TF_Exec, i);
                  if(closePrice >= fractalPrice)
                  {
                     confirmed = false;
                     break;
                  }
               }
            }
            
            if(confirmed)
            {
               // Mark fractal as broken
               g_fractals[idx].isBroken = true;
               
               // Open SELL
               double lots = CalculateLotSize();
               if(lots > 0)
               {
                  string comment = "Fractal_SELL@" + DoubleToString(fractalPrice, _Digits);
                  if(trade.Sell(lots, g_symbol, bid, 0, 0, comment))
                  {
                     if(Debug) Print("✅ SELL opened: Fractal LOW break at ", fractalPrice, " (current=", currentPrice, ")");
                  }
               }
               
               break;  // เข้า order แล้ว ออกจาก loop
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Get nearest unbroken fractal                                      |
//+------------------------------------------------------------------+
FractalLevel GetNearestUnbrokenFractal(bool searchHigh, double currentPrice)
{
   FractalLevel result;
   result.price = 0;
   result.time = 0;
   result.isHigh = searchHigh;
   result.isBroken = false;
   
   double nearestDistance = 999999;
   
   for(int i = ArraySize(g_fractals) - 1; i >= 0; i--)
   {
      if(g_fractals[i].isHigh == searchHigh && !g_fractals[i].isBroken)
      {
         double distance = MathAbs(g_fractals[i].price - currentPrice);
         if(distance < nearestDistance)
         {
            nearestDistance = distance;
            result = g_fractals[i];
         }
      }
   }
   
   return result;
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
      double tickValue = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
      
      if(tickValue > 0 && slPoints > 0)
      {
         lots = riskAmount / (slPoints * tickValue / tickSize);
      }
   }
   
   // Normalize lot
   lots = MathFloor(lots / g_lotStep) * g_lotStep;
   lots = MathMax(lots, g_minLot);
   lots = MathMin(lots, maxLotSize);
   lots = MathMin(lots, g_maxLot);
   
   return lots;
}

//+------------------------------------------------------------------+
//| Manage existing positions                                         |
//+------------------------------------------------------------------+
void ManagePositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue;  // Skip hedges
      
      ulong ticket = PositionGetInteger(POSITION_TICKET);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
      double profit = PositionGetDouble(POSITION_PROFIT);
      double lots = PositionGetDouble(POSITION_VOLUME);
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      // Calculate profit in points
      double profitPoints = 0;
      if(type == POSITION_TYPE_BUY)
         profitPoints = (currentPrice - openPrice) / g_point;
      else
         profitPoints = (openPrice - currentPrice) / g_point;
      
      // Take Profit management
      if(useFixedTP && profitPoints > 0)
      {
         // TP1
         if(profitPoints >= tp1_Points && StringFind(comment, "TP1") < 0)
         {
            double closePercent = tp1_ClosePercent / 100.0;
            double closeLots = MathFloor(lots * closePercent / g_lotStep) * g_lotStep;
            closeLots = MathMax(closeLots, g_minLot);
            
            if(trade.PositionClosePartial(ticket, closeLots))
            {
               if(Debug) Print("✅ TP1 hit: Closed ", closeLots, " lots at +", profitPoints, " pts");
               // Add marker to comment
               comment += "_TP1";
            }
         }
         // TP2
         else if(profitPoints >= tp2_Points && StringFind(comment, "TP2") < 0 && StringFind(comment, "TP1") >= 0)
         {
            double closePercent = tp2_ClosePercent / 100.0;
            double closeLots = MathFloor(lots * closePercent / g_lotStep) * g_lotStep;
            closeLots = MathMax(closeLots, g_minLot);
            
            if(trade.PositionClosePartial(ticket, closeLots))
            {
               if(Debug) Print("✅ TP2 hit: Closed ", closeLots, " lots at +", profitPoints, " pts");
               comment += "_TP2";
            }
         }
         // TP3 - close all remaining
         else if(profitPoints >= tp3_Points && StringFind(comment, "TP3") < 0)
         {
            if(trade.PositionClose(ticket))
            {
               if(Debug) Print("✅ TP3 hit: Closed all at +", profitPoints, " pts");
            }
         }
      }
   }
   
   // Smart Close - close all if total profit exceeds threshold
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
         if(Debug) Print("💰 Smart Close triggered: Total profit = $", totalProfit);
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
//| Manage Portfolio-Level Hedge                                      |
//+------------------------------------------------------------------+
void ManagePortfolioHedge()
{
   if(!enableHedge) return;
   
   // Calculate portfolio state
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
   
   if(Debug && (totalBuyLots > 0 || totalSellLots > 0))
   {
      Print("📊 Portfolio: BUY=", totalBuyLots, " (MaxLoss=", maxBuyLoss, "pts) SELL=", totalSellLots, 
            " (MaxLoss=", maxSellLoss, "pts) NET=", netLots);
   }
   
   // Hedge logic based on NET and loss
   if(netLots > g_minLot)  // BUY dominant
   {
      if(maxBuyLoss > hedgeTriggerPoints)
      {
         // Open/adjust SELL hedge
         if(!g_sellHedge.isActive)
         {
            OpenPortfolioHedge(ORDER_TYPE_SELL, netLots);
            if(Debug) Print("🚨 Hedge: BUY loss=", maxBuyLoss, "pts -> Opening SELL hedge");
         }
         else
         {
            // Adjust hedge if NET changed significantly
            AdjustPortfolioHedge(g_sellHedge, ORDER_TYPE_SELL, netLots);
         }
      }
      else if(g_sellHedge.isActive && maxBuyLoss < hedgeTriggerPoints * 0.5)
      {
         // Close hedge when loss reduced
         ClosePortfolioHedge(g_sellHedge);
         if(Debug) Print("✅ Hedge: BUY loss reduced -> Closing SELL hedge");
      }
      
      // Close opposite hedge
      if(g_buyHedge.isActive)
         ClosePortfolioHedge(g_buyHedge);
   }
   else if(netLots < -g_minLot)  // SELL dominant
   {
      double absNetLots = MathAbs(netLots);
      
      if(maxSellLoss > hedgeTriggerPoints)
      {
         // Open/adjust BUY hedge
         if(!g_buyHedge.isActive)
         {
            OpenPortfolioHedge(ORDER_TYPE_BUY, absNetLots);
            if(Debug) Print("🚨 Hedge: SELL loss=", maxSellLoss, "pts -> Opening BUY hedge");
         }
         else
         {
            // Adjust hedge if NET changed significantly
            AdjustPortfolioHedge(g_buyHedge, ORDER_TYPE_BUY, absNetLots);
         }
      }
      else if(g_buyHedge.isActive && maxSellLoss < hedgeTriggerPoints * 0.5)
      {
         // Close hedge when loss reduced
         ClosePortfolioHedge(g_buyHedge);
         if(Debug) Print("✅ Hedge: SELL loss reduced -> Closing BUY hedge");
      }
      
      // Close opposite hedge
      if(g_sellHedge.isActive)
         ClosePortfolioHedge(g_sellHedge);
   }
   else  // NET ≈ 0
   {
      if(g_buyHedge.isActive)
         ClosePortfolioHedge(g_buyHedge);
      if(g_sellHedge.isActive)
         ClosePortfolioHedge(g_sellHedge);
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
//| Adjust portfolio hedge                                            |
//+------------------------------------------------------------------+
void AdjustPortfolioHedge(PortfolioHedge &hedge, ENUM_ORDER_TYPE hedgeType, double targetLots)
{
   if(!PositionSelectByTicket(hedge.hedgeTicket))
   {
      hedge.isActive = false;
      return;
   }
   
   double currentLots = PositionGetDouble(POSITION_VOLUME);
   double targetHedgeLots = targetLots * hedgeLotMultiplier;
   targetHedgeLots = MathFloor(targetHedgeLots / g_lotStep) * g_lotStep;
   
   if(MathAbs(currentLots - targetHedgeLots) > g_minLot * 0.5)
   {
      // Close and reopen with correct size
      ClosePortfolioHedge(hedge);
      OpenPortfolioHedge(hedgeType, targetLots);
      
      if(Debug) Print("[HEDGE] Adjusted: ", currentLots, " -> ", targetHedgeLots, " lots");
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

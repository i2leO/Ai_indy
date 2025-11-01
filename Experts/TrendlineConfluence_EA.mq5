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
input group "=== Symbol & Timeframe ==="
input string InpSymbol = "";                      // Symbol (empty=current)
input ENUM_TIMEFRAMES TF_Exec = PERIOD_H1;       // Execution Timeframe

//+------------------------------------------------------------------+
//| Input Parameters - Trendline Detection                            |
//+------------------------------------------------------------------+
input group "=== Trendline Detection ==="
input int swingBars = 20;                         // Swing Detection Bars (Higher High/Lower Low)
input int minTouches = 3;                         // Min Touches for Valid Trendline
input double touchTolerance = 0.002;              // Touch Tolerance (0.2% = 20 pips on XAUUSD)
input int trendlineLength = 100;                  // Trendline Lookback Bars
input int maxTrendlines = 20;                     // Max Trendlines to Track

//+------------------------------------------------------------------+
//| Input Parameters - Entry Logic                                    |
//+------------------------------------------------------------------+
input group "=== Entry Logic ==="
input bool requireBounce = true;                  // Require Bounce from Trendline
input int bounceConfirmBars = 2;                  // Bounce Confirmation Bars
input bool requireBreakout = true;                // Require Breakout Confirmation
input int breakoutConfirmBars = 2;                // Breakout Confirmation Bars
input double minConfluenceStrength = 2.0;         // Min Confluence (2+ lines within zone)

//+------------------------------------------------------------------+
//| Input Parameters - Hedge Protection                               |
//+------------------------------------------------------------------+
input group "=== Hedge Protection ==="
input bool enableHedge = true;                    // Enable Hedge Protection
input double hedgeTriggerFibo = 0.236;            // Hedge Trigger (23.6%)
input double hedgeLotMultiplier = 1.0;            // Hedge Lot Multiplier

//+------------------------------------------------------------------+
//| Input Parameters - Profit Management                              |
//+------------------------------------------------------------------+
input group "=== Profit Management ==="
input bool useTrendlineTP = true;                 // Use Trendline as TP (true) or Fixed TP (false)
input double fixedTP_Points = 500.0;              // Fixed TP Points (if not using trendline)
input double tp1_Percent = 50.0;                  // TP1 Close % (at 50% to TP)
input double tp2_Percent = 30.0;                  // TP2 Close % (at 80% to TP)
input double tp3_Percent = 20.0;                  // TP3 Close % (at TP)
input bool enableTrailingSL = true;               // Enable Trailing Stop
input double trailingSL_Points = 200.0;           // Trailing Stop Points
input bool enableSmartClose = true;               // Smart Close
input double smartCloseProfit = 200.0;            // Smart Close Threshold (USD)
input int maxOpenOrders = 3;                      // Max Open Orders

//+------------------------------------------------------------------+
//| Input Parameters - Risk Management                                |
//+------------------------------------------------------------------+
input group "=== Risk Management ==="
input bool useFixedLot = true;                    // Use Fixed Lot
input double fixedLot = 0.01;                     // Fixed Lot Size
input double riskPercent = 1.0;                   // Risk Percent (if auto lot)
input double slPoints = 300.0;                    // SL Points (below support/above resistance)
input double maxLotSize = 1.0;                    // Max Lot Size

//+------------------------------------------------------------------+
//| Input Parameters - Miscellaneous                                  |
//+------------------------------------------------------------------+
input group "=== Misc ==="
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
   
   Print("=================================================");
   Print("✅ Trendline Confluence EA initialized");
   Print("   Symbol: ", g_symbol);
   Print("   Timeframe: ", EnumToString(TF_Exec));
   Print("   Min Touches: ", minTouches);
   Print("   Confluence Strength: ", minConfluenceStrength);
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
//| Check for entry signals                                           |
//+------------------------------------------------------------------+
void CheckForEntry()
{
   if(ArraySize(g_trendlines) < 2) return;
   
   // Count open positions
   int buyCount = 0, sellCount = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetTicket(i) <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      
      string comment = PositionGetString(POSITION_COMMENT);
      if(StringFind(comment, "PORTFOLIO_HEDGE") >= 0) continue;
      
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         buyCount++;
      else
         sellCount++;
   }
   
   if(buyCount + sellCount >= maxOpenOrders)
      return;
   
   datetime currentTime = iTime(g_symbol, TF_Exec, 0);
   double currentPrice = iClose(g_symbol, TF_Exec, 0);
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Check for BUY signal: Bounce from support + breakout resistance
   if(EnableBuy && buyCount < maxOpenOrders)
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
                     // Calculate TP
                     double tpPrice = 0;
                     if(useTrendlineTP)
                     {
                        // Find next resistance as TP
                        for(int k = 0; k < ArraySize(g_trendlines); k++)
                        {
                           if(g_trendlines[k].isUptrend) continue;
                           double nextRes = GetTrendlinePrice(g_trendlines[k], currentTime);
                           if(nextRes > currentPrice)
                           {
                              tpPrice = nextRes;
                              break;
                           }
                        }
                     }
                     else
                     {
                        tpPrice = currentPrice + fixedTP_Points * g_point;
                     }
                     
                     // Open BUY
                     double lots = CalculateLotSize();
                     if(lots > 0)
                     {
                        double sl = supportPrice - slPoints * g_point;
                        string comment = "TL_BUY@" + DoubleToString(currentPrice, _Digits);
                        
                        if(trade.Buy(lots, g_symbol, ask, sl, tpPrice, comment))
                        {
                           if(Debug) Print("✅ BUY: Bounce from ", supportPrice, " + Breakout ", resPrice, " → TP ", tpPrice);
                           g_lastTradeTime = TimeCurrent();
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
   if(EnableSell && sellCount < maxOpenOrders)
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
                        double sl = resistancePrice + slPoints * g_point;
                        string comment = "TL_SELL@" + DoubleToString(currentPrice, _Digits);
                        
                        if(trade.Sell(lots, g_symbol, bid, sl, tpPrice, comment))
                        {
                           if(Debug) Print("✅ SELL: Bounce from ", resistancePrice, " + Breakdown ", supPrice, " → TP ", tpPrice);
                           g_lastTradeTime = TimeCurrent();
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
      
      // Trailing Stop
      if(enableTrailingSL && sl > 0)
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
   
   // BUY dominant
   if(netLots > g_minLot)
   {
      if(maxBuyLoss > hedgeTriggerPoints)
      {
         if(!g_sellHedge.isActive)
         {
            OpenPortfolioHedge(ORDER_TYPE_SELL, netLots);
            if(Debug) Print("🛡️ Hedge: BUY loss=", maxBuyLoss, "pts -> Opening SELL hedge");
         }
      }
      else if(g_sellHedge.isActive && maxBuyLoss < hedgeTriggerPoints * 0.5)
      {
         ClosePortfolioHedge(g_sellHedge);
      }
      
      if(g_buyHedge.isActive)
         ClosePortfolioHedge(g_buyHedge);
   }
   // SELL dominant
   else if(netLots < -g_minLot)
   {
      if(maxSellLoss > hedgeTriggerPoints)
      {
         if(!g_buyHedge.isActive)
         {
            OpenPortfolioHedge(ORDER_TYPE_BUY, MathAbs(netLots));
            if(Debug) Print("🛡️ Hedge: SELL loss=", maxSellLoss, "pts -> Opening BUY hedge");
         }
      }
      else if(g_buyHedge.isActive && maxSellLoss < hedgeTriggerPoints * 0.5)
      {
         ClosePortfolioHedge(g_buyHedge);
      }
      
      if(g_sellHedge.isActive)
         ClosePortfolioHedge(g_sellHedge);
   }
   else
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

//+------------------------------------------------------------------+
//|                                              FiboCircle_EA.mq5   |
//|                                   Fibonacci Circle Trading EA    |
//|                                   Trend Following with RSI       |
//+------------------------------------------------------------------+
#property copyright "Fibonacci Circle EA"
#property link      ""
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//+------------------------------------------------------------------+
//| Input Parameters - General Settings                              |
//+------------------------------------------------------------------+
input group "=== General Settings ==="
input int      MagicNumber = 123456;                  // Magic Number
input string   TradeComment = "FiboCircle_EA";        // Trade Comment

//+------------------------------------------------------------------+
//| Input Parameters - Fibonacci Circle Settings                     |
//+------------------------------------------------------------------+
input group "=== Fibonacci Circle Settings ==="
input int      SwingLookback = 100;                   // Swing Detection Lookback Bars
input int      SwingStrength = 5;                     // Swing Strength (Fractal Period)
input bool     LockSwingSetup = true;                // Lock Swing Setup (Don't Update)
input double   BreakoutPercent = 2.0;                // Breakout % to Reset Setup
input bool     DrawFiboCircles = true;               // Draw Fibo Circles on Chart
input color    FiboCircleColor = clrDodgerBlue;      // Fibo Circle Color

// Fibonacci Levels for Entry/Exit
double FiboLevels[] = {0.0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0, 1.272, 1.618, 2.0, 2.618};
input double   BuyEntryLevel = 0.236;                // BUY Entry Level (0=Low, 0.5=Middle, 1.0=High)
input double   SellEntryLevel = 0.786;               // SELL Entry Level 
input double   TPFiboLevel = 0.618;                  // Take Profit Level (61.8%)

//+------------------------------------------------------------------+
//| Input Parameters - RSI Filter                                    |
//+------------------------------------------------------------------+
input group "=== RSI Filter Settings ==="
input bool     UseRSIFilter = true;                  // Use RSI Filter
input int      RSI_Period = 14;                      // RSI Period
input double   RSI_OversoldLevel = 30;               // RSI Oversold Level (< value for BUY)
input double   RSI_OverboughtLevel = 70;             // RSI Overbought Level (> value for SELL)
input bool     RSI_WaitReversal = false;             // Wait for RSI Reversal (Strict Mode)

//+------------------------------------------------------------------+
//| Input Parameters - Market Structure (Smart Money Concept)        |
//+------------------------------------------------------------------+
input group "=== Market Structure Settings ==="
input bool     UseMarketStructure = true;            // Show Market Structure Info
input bool     BlockCounterTrend = false;            // Block Counter-Trend Trades
input int      MS_LookbackBars = 20;                 // Structure Lookback Bars
input int      MS_MinSwingSize = 100;                // Min Swing Size (Points)
input bool     ShowStructure = true;                 // Show Structure on Chart

//+------------------------------------------------------------------+
//| Input Parameters - Entry Confirmation                            |
//+------------------------------------------------------------------+
input group "=== Entry Confirmation ==="
input bool     WaitCandleClose = true;               // Wait for Candle Close
input bool     UsePriceAction = false;               // Use Price Action Confirmation
input int      TouchTolerance = 50;                  // Touch Tolerance (Points)

//+------------------------------------------------------------------+
//| Input Parameters - Lot Size Management                           |
//+------------------------------------------------------------------+
input group "=== Lot Size Settings ==="
input bool     UseAutoRisk = false;                  // Use Auto Risk Calculation
input double   FixedLot = 0.01;                      // Fixed Lot Size
input double   RiskPercent = 1.0;                    // Risk Percent (for Auto)
input double   MaxLot = 10.0;                        // Maximum Lot Size
input double   MinLot = 0.01;                        // Minimum Lot Size

//+------------------------------------------------------------------+
//| Input Parameters - Stop Loss Settings                            |
//+------------------------------------------------------------------+
input group "=== Stop Loss Settings ==="
input bool     UseFiboSL = true;                     // Use Fibo Circle for SL
input double   FiboSL_Level = 1.618;                 // SL Fibo Level (if UseFiboSL)
input int      FixedSL_Pips = 500;                   // Fixed SL in Pips (if not Fibo)

//+------------------------------------------------------------------+
//| Input Parameters - Take Profit Settings                          |
//+------------------------------------------------------------------+
input group "=== Take Profit Settings ==="
input bool     UseFiboTP = true;                     // Use Fibo Circle for TP
input int      FixedTP_Pips = 1000;                  // Fixed TP in Pips (if not Fibo)
input bool     UseMultipleTP = false;                // Use Multiple TP Levels
input double   PartialClosePercent = 50;             // Partial Close % (at first TP)

//+------------------------------------------------------------------+
//| Input Parameters - Trailing Stop                                 |
//+------------------------------------------------------------------+
input group "=== Trailing Stop Settings ==="
input bool     UseTrailingStop = true;               // Use Trailing Stop
input int      TrailingDistance = 100;               // Trailing Distance (Points)
input int      TrailingStep = 100;                   // Trailing Step (Points)

//+------------------------------------------------------------------+
//| Input Parameters - Order Management                              |
//+------------------------------------------------------------------+
input group "=== Order Management ==="
input int      MaxOrders = 5;                        // Maximum Concurrent Orders
input int      MinOrderDistance = 500;               // Min Distance Between Orders (Points)
input bool     AllowHedging = true;                  // Allow Hedging (Buy+Sell)
input bool     AllowMultipleSameDirection = false;   // Allow Multiple Same Direction Orders

//+------------------------------------------------------------------+
//| Input Parameters - Dashboard                                     |
//+------------------------------------------------------------------+
input group "=== Dashboard Settings ==="
input bool     ShowDashboard = true;                 // Show Dashboard
input int      Dashboard_X = 20;                     // Dashboard X Position
input int      Dashboard_Y = 30;                     // Dashboard Y Position
input color    Dashboard_Color = clrWhite;           // Dashboard Text Color

//+------------------------------------------------------------------+
//| Input Parameters - Debug                                          |
//+------------------------------------------------------------------+
input group "=== Debug Settings ==="
input bool     EnableDebug = true;                   // Enable Debug Messages
input int      DebugInterval = 900;                  // Debug Print Interval (seconds) - 15min

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+
int      rsiHandle = INVALID_HANDLE;
double   highPrice = 0;
double   lowPrice = 0;
double   fiboCenter = 0;
double   fiboRange = 0;
datetime lastBarTime = 0;
datetime swingHighTime = 0;   // Time when swing high was formed
datetime swingLowTime = 0;    // Time when swing low was formed
int      swingHighBar = 0;    // Bar index of swing high
int      swingLowBar = 0;     // Bar index of swing low
bool     setupValid = false;  // Is current Fibo setup valid?

// Fibo Circle Prices
double fiboPrice_0236 = 0;
double fiboPrice_0382 = 0;
double fiboPrice_0500 = 0;
double fiboPrice_0618 = 0;
double fiboPrice_0786 = 0;
double fiboPrice_1000 = 0;
double fiboPrice_1272 = 0;
double fiboPrice_1618 = 0;
double fiboPrice_2000 = 0;
double fiboPrice_2618 = 0;

// Entry prices for current cycle
double entryPriceHigh = 0;
double entryPriceLow = 0;
double tpPriceHigh = 0;
double tpPriceLow = 0;
double slPriceHigh = 0;
double slPriceLow = 0;

// Market Structure Variables (for display only)
enum MS_TREND {MS_BULLISH, MS_BEARISH, MS_NEUTRAL};
MS_TREND currentTrend = MS_NEUTRAL;
double lastHigherHigh = 0;
double lastHigherLow = 0;
double lastLowerHigh = 0;
double lastLowerLow = 0;
bool chochDetected = false;
string chochType = "";  // "Bullish" or "Bearish"

//+------------------------------------------------------------------+
//| Expert initialization function                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize RSI
   rsiHandle = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   if(rsiHandle == INVALID_HANDLE)
   {
      Print("Failed to create RSI indicator!");
      return(INIT_FAILED);
   }
   
   // Set trade parameters
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFilling(ORDER_FILLING_FOK);
   
   Print("FiboCircle EA Initialized Successfully!");
   Print("Swing Detection: Lookback=", SwingLookback, " bars, Strength=", SwingStrength);
   Print("BUY Entry: Fibo ", BuyEntryLevel*100, "% | SELL Entry: Fibo ", SellEntryLevel*100, "%");
   Print("TP Level: Fibo ", TPFiboLevel*100, "%");
   Print("Market Structure: ", UseMarketStructure ? "Display Only" : "Disabled");
   Print("Block Counter-Trend: ", BlockCounterTrend ? "YES (Strict)" : "NO (Trade All)");
   Print("RSI Filter: ", UseRSIFilter ? "Enabled" : "Disabled");
   if(UseRSIFilter)
   {
      Print("RSI Strategy: Reversal (Oversold=", RSI_OversoldLevel, ", Overbought=", RSI_OverboughtLevel, ")");
      Print("Wait Reversal: ", RSI_WaitReversal ? "Yes" : "No");
   }
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Release RSI handle
   if(rsiHandle != INVALID_HANDLE)
      IndicatorRelease(rsiHandle);
   
   // Remove all objects created by EA
   ObjectsDeleteAll(0, "FiboCircle_");
   ObjectsDeleteAll(0, "Dashboard_");
   ObjectsDeleteAll(0, "MS_");  // Market Structure objects
   
   Print("FiboCircle EA Deinitialized");
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   bool isNewBar = (currentBarTime != lastBarTime);
   
   if(isNewBar)
   {
      lastBarTime = currentBarTime;
      
      // Update Market Structure first
      if(UseMarketStructure)
      {
         UpdateMarketStructure();
      }
      
      // Update Fibonacci Circles
      UpdateFibonacciCircles();
      
      // Check for entry signals
      if(WaitCandleClose)
      {
         CheckEntrySignals();
      }
   }
   
   // Check entry on every tick if not waiting for candle close
   if(!WaitCandleClose)
   {
      CheckEntrySignals();
   }
   
   // Manage open positions
   ManageOpenPositions();
   
   // Update Dashboard
   if(ShowDashboard)
   {
      UpdateDashboard();
   }
   
   // Draw Fibo Circles
   if(DrawFiboCircles)
   {
      DrawFibonacciCircles();
   }
}

//+------------------------------------------------------------------+
//| Update Fibonacci Circles Calculation                             |
//+------------------------------------------------------------------+
void UpdateFibonacciCircles()
{
   // Find Swing High and Swing Low using Fractal method
   int barsAvailable = iBars(_Symbol, PERIOD_CURRENT);
   if(barsAvailable < SwingLookback + SwingStrength * 2)
   {
      Print("Not enough bars for swing detection");
      return;
   }
   
   // Search for Swing High and Swing Low in lookback period
   double currentHigh = 0;
   double currentLow = DBL_MAX;
   int highBar = -1;
   int lowBar = -1;
   
   // Start from SwingStrength bars back to avoid incomplete fractals
   for(int i = SwingStrength; i < SwingLookback; i++)
   {
      double high = iHigh(_Symbol, PERIOD_CURRENT, i);
      double low = iLow(_Symbol, PERIOD_CURRENT, i);
      
      // Check if this is a Swing High (Fractal High)
      if(IsSwingHigh(i, SwingStrength))
      {
         if(high > currentHigh)
         {
            currentHigh = high;
            highBar = i;
         }
      }
      
      // Check if this is a Swing Low (Fractal Low)
      if(IsSwingLow(i, SwingStrength))
      {
         if(low < currentLow)
         {
            currentLow = low;
            lowBar = i;
         }
      }
   }
   
   // Validate swing points found
   if(highBar == -1 || lowBar == -1 || currentHigh <= currentLow)
   {
      if(EnableDebug) Print("No valid swing points found. High:", currentHigh, " Low:", currentLow);
      setupValid = false;
      return;
   }
   
   // Update only if swing points changed significantly
   bool needUpdate = false;
   
   // Check if we should update the setup
   bool shouldUpdate = false;
   
   if(!setupValid)
   {
      // No setup yet - always update
      shouldUpdate = true;
   }
   else if(!LockSwingSetup)
   {
      // Lock disabled - always update when swing changes
      shouldUpdate = (highPrice != currentHigh || lowPrice != currentLow);
   }
   else
   {
      // Lock enabled - only update if breakout occurs
      double currentPrice = iClose(_Symbol, PERIOD_CURRENT, 0);
      double breakoutThreshold = fiboRange * BreakoutPercent / 100.0;
      
      // Check if price broke above high or below low
      bool brokeHigh = (currentPrice > highPrice + breakoutThreshold);
      bool brokeLow = (currentPrice < lowPrice - breakoutThreshold);
      
      if(brokeHigh || brokeLow)
      {
         shouldUpdate = true;
         if(EnableDebug) Print("!!! BREAKOUT DETECTED - Resetting Fibonacci Setup !!!");
      }
   }
   
   if(shouldUpdate && (highPrice != currentHigh || lowPrice != currentLow))
   {
      needUpdate = true;
      
      highPrice = currentHigh;
      lowPrice = currentLow;
      swingHighBar = highBar;
      swingLowBar = lowBar;
      swingHighTime = iTime(_Symbol, PERIOD_CURRENT, highBar);
      swingLowTime = iTime(_Symbol, PERIOD_CURRENT, lowBar);
      
      if(EnableDebug)
      {
         Print("=== NEW FIBONACCI SETUP ===");
         Print("Swing High: ", highPrice, " at bar ", highBar, " (", swingHighTime, ")");
         Print("Swing Low: ", lowPrice, " at bar ", lowBar, " (", swingLowTime, ")");
      }
   }
   
   // Calculate Fibo parameters
   fiboRange = highPrice - lowPrice;
   fiboCenter = (highPrice + lowPrice) / 2.0;
   
   if(fiboRange <= 0)
   {
      if(EnableDebug) Print("Invalid Fibo range!");
      setupValid = false;
      return;
   }
   
   setupValid = true;
   
   // Calculate Fibonacci Circle prices
   fiboPrice_0236 = lowPrice + fiboRange * 0.236;
   fiboPrice_0382 = lowPrice + fiboRange * 0.382;
   fiboPrice_0500 = lowPrice + fiboRange * 0.500;
   fiboPrice_0618 = lowPrice + fiboRange * 0.618;
   fiboPrice_0786 = lowPrice + fiboRange * 0.786;
   fiboPrice_1000 = highPrice;
   fiboPrice_1272 = lowPrice + fiboRange * 1.272;
   fiboPrice_1618 = lowPrice + fiboRange * 1.618;
   fiboPrice_2000 = lowPrice + fiboRange * 2.000;
   fiboPrice_2618 = lowPrice + fiboRange * 2.618;
   
   // Set entry and exit prices
   entryPriceLow = lowPrice + fiboRange * BuyEntryLevel;   // BUY entry
   entryPriceHigh = lowPrice + fiboRange * SellEntryLevel; // SELL entry
   
   // TP levels
   tpPriceLow = lowPrice + fiboRange * TPFiboLevel;    // TP for BUY
   tpPriceHigh = lowPrice + fiboRange * TPFiboLevel;   // TP for SELL
   
   // Set SL prices
   if(UseFiboSL)
   {
      slPriceLow = lowPrice - fiboRange * 0.05;        // 5% below low
      slPriceHigh = highPrice + fiboRange * 0.05;      // 5% above high
   }
   
   if(needUpdate && EnableDebug)
   {
      Print("Entry BUY: ", entryPriceLow, " (", BuyEntryLevel*100, "%)");
      Print("Entry SELL: ", entryPriceHigh, " (", SellEntryLevel*100, "%)");
      Print("TP: ", tpPriceLow, " (61.8%)");
      Print("Range: ", fiboRange, " (", fiboRange/_Point, " points)");
   }
}

//+------------------------------------------------------------------+
//| Check if bar is Swing High (Fractal High)                        |
//+------------------------------------------------------------------+
bool IsSwingHigh(int bar, int strength)
{
   double centerHigh = iHigh(_Symbol, PERIOD_CURRENT, bar);
   
   // Check left side
   for(int i = 1; i <= strength; i++)
   {
      if(iHigh(_Symbol, PERIOD_CURRENT, bar - i) >= centerHigh)
         return false;
   }
   
   // Check right side
   for(int i = 1; i <= strength; i++)
   {
      if(iHigh(_Symbol, PERIOD_CURRENT, bar + i) >= centerHigh)
         return false;
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Check if bar is Swing Low (Fractal Low)                          |
//+------------------------------------------------------------------+
bool IsSwingLow(int bar, int strength)
{
   double centerLow = iLow(_Symbol, PERIOD_CURRENT, bar);
   
   // Check left side
   for(int i = 1; i <= strength; i++)
   {
      if(iLow(_Symbol, PERIOD_CURRENT, bar - i) <= centerLow)
         return false;
   }
   
   // Check right side
   for(int i = 1; i <= strength; i++)
   {
      if(iLow(_Symbol, PERIOD_CURRENT, bar + i) <= centerLow)
         return false;
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Update Market Structure (CHoCH/BOS Detection)                     |
//+------------------------------------------------------------------+
void UpdateMarketStructure()
{
   // Find recent swing highs and lows
   double swingHighs[];
   double swingLows[];
   int swingHighBars[];
   int swingLowBars[];
   
   ArrayResize(swingHighs, 0);
   ArrayResize(swingLows, 0);
   ArrayResize(swingHighBars, 0);
   ArrayResize(swingLowBars, 0);
   
   // Scan for swing points in lookback period
   for(int i = 3; i < MS_LookbackBars; i++)
   {
      // Check for swing high
      if(IsSwingHigh(i, 2))  // Using smaller strength for more sensitivity
      {
         double high = iHigh(_Symbol, PERIOD_CURRENT, i);
         ArrayResize(swingHighs, ArraySize(swingHighs) + 1);
         ArrayResize(swingHighBars, ArraySize(swingHighBars) + 1);
         swingHighs[ArraySize(swingHighs)-1] = high;
         swingHighBars[ArraySize(swingHighBars)-1] = i;
      }
      
      // Check for swing low
      if(IsSwingLow(i, 2))
      {
         double low = iLow(_Symbol, PERIOD_CURRENT, i);
         ArrayResize(swingLows, ArraySize(swingLows) + 1);
         ArrayResize(swingLowBars, ArraySize(swingLowBars) + 1);
         swingLows[ArraySize(swingLows)-1] = low;
         swingLowBars[ArraySize(swingLowBars)-1] = i;
      }
   }
   
   // Need at least 2 highs and 2 lows to determine structure
   if(ArraySize(swingHighs) < 2 || ArraySize(swingLows) < 2)
   {
      currentTrend = MS_NEUTRAL;
      return;
   }
   
   // Get most recent swing points
   double recentHigh1 = swingHighs[0];
   double recentHigh2 = swingHighs[1];
   double recentLow1 = swingLows[0];
   double recentLow2 = swingLows[1];
   
   int recentHighBar1 = swingHighBars[0];
   int recentHighBar2 = swingHighBars[1];
   int recentLowBar1 = swingLowBars[0];
   int recentLowBar2 = swingLowBars[1];
   
   // Check swing size validity
   double highSwingSize = MathAbs(recentHigh1 - recentHigh2);
   double lowSwingSize = MathAbs(recentLow1 - recentLow2);
   double minSwingSize = MS_MinSwingSize * _Point;
   
   MS_TREND previousTrend = currentTrend;
   chochDetected = false;
   bosDetected = false;
   
   // Determine current trend based on swing structure
   // BULLISH: Higher Highs (HH) + Higher Lows (HL)
   if(recentHigh1 > recentHigh2 && recentLow1 > recentLow2 && lowSwingSize >= minSwingSize)
   {
      lastHigherHigh = recentHigh1;
      lastHigherLow = recentLow1;
      
      if(currentTrend != MS_BULLISH)
      {
         // CHoCH from Bearish to Bullish
         chochDetected = true;
         chochType = "Bullish CHoCH";
         if(EnableDebug) Print("🔵 BULLISH CHoCH DETECTED! HH:", recentHigh1, " HL:", recentLow1);
      }
      else
      {
         // BOS - continuation of bullish trend
         bosDetected = true;
         if(EnableDebug) Print("🟢 BULLISH BOS - Trend Continuation");
      }
      
      currentTrend = MS_BULLISH;
   }
   // BEARISH: Lower Highs (LH) + Lower Lows (LL)
   else if(recentHigh1 < recentHigh2 && recentLow1 < recentLow2 && highSwingSize >= minSwingSize)
   {
      lastLowerHigh = recentHigh1;
      lastLowerLow = recentLow1;
      
      if(currentTrend != MS_BEARISH)
      {
         // CHoCH from Bullish to Bearish
         chochDetected = true;
         chochType = "Bearish CHoCH";
         if(EnableDebug) Print("🔴 BEARISH CHoCH DETECTED! LH:", recentHigh1, " LL:", recentLow1);
      }
      else
      {
         // BOS - continuation of bearish trend
         bosDetected = true;
         if(EnableDebug) Print("🔴 BEARISH BOS - Trend Continuation");
      }
      
      currentTrend = MS_BEARISH;
   }
   else
   {
      currentTrend = MS_NEUTRAL;
   }
   
   // Draw structure on chart
   if(ShowStructure)
   {
      DrawMarketStructure(swingHighs, swingHighBars, swingLows, swingLowBars);
   }
}

//+------------------------------------------------------------------+
//| Draw Market Structure on Chart                                    |
//+------------------------------------------------------------------+
void DrawMarketStructure(double &highs[], int &highBars[], double &lows[], int &lowBars[])
{
   // Draw swing high lines
   for(int i = 0; i < ArraySize(highs) - 1; i++)
   {
      string name = "MS_High_" + IntegerToString(i);
      datetime time1 = iTime(_Symbol, PERIOD_CURRENT, highBars[i]);
      datetime time2 = iTime(_Symbol, PERIOD_CURRENT, highBars[i+1]);
      
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_TREND, 0, time1, highs[i], time2, highs[i+1]);
      else
      {
         ObjectMove(0, name, 0, time1, highs[i]);
         ObjectMove(0, name, 1, time2, highs[i+1]);
      }
      
      color lineColor = (highs[i] > highs[i+1]) ? clrLime : clrRed;
      ObjectSetInteger(0, name, OBJPROP_COLOR, lineColor);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   }
   
   // Draw swing low lines
   for(int i = 0; i < ArraySize(lows) - 1; i++)
   {
      string name = "MS_Low_" + IntegerToString(i);
      datetime time1 = iTime(_Symbol, PERIOD_CURRENT, lowBars[i]);
      datetime time2 = iTime(_Symbol, PERIOD_CURRENT, lowBars[i+1]);
      
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_TREND, 0, time1, lows[i], time2, lows[i+1]);
      else
      {
         ObjectMove(0, name, 0, time1, lows[i]);
         ObjectMove(0, name, 1, time2, lows[i+1]);
      }
      
      color lineColor = (lows[i] > lows[i+1]) ? clrLime : clrRed;
      ObjectSetInteger(0, name, OBJPROP_COLOR, lineColor);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   }
   
   // Draw CHoCH label if detected
   if(chochDetected)
   {
      string chochLabel = "MS_CHoCH";
      datetime chochTime = iTime(_Symbol, PERIOD_CURRENT, 1);
      double chochPrice = (currentTrend == MS_BULLISH) ? lastHigherLow : lastLowerHigh;
      
      if(ObjectFind(0, chochLabel) < 0)
         ObjectCreate(0, chochLabel, OBJ_TEXT, 0, chochTime, chochPrice);
      else
         ObjectMove(0, chochLabel, 0, chochTime, chochPrice);
      
      ObjectSetString(0, chochLabel, OBJPROP_TEXT, "⚡ " + chochType);
      ObjectSetInteger(0, chochLabel, OBJPROP_COLOR, clrYellow);
      ObjectSetInteger(0, chochLabel, OBJPROP_FONTSIZE, 10);
      ObjectSetString(0, chochLabel, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, chochLabel, OBJPROP_BACK, false);
   }
}

//+------------------------------------------------------------------+
//| Check Entry Signals                                               |
//+------------------------------------------------------------------+
void CheckEntrySignals()
{
   // Check if Fibo setup is valid
   if(!setupValid)
   {
      if(EnableDebug) Print("No valid Fibonacci setup - skipping signal check");
      return;
   }
   
   // Check if max orders reached
   if(CountOpenOrders() >= MaxOrders)
      return;
   
   // Get current price
   double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   // Get RSI values (current and previous)
   double rsiValue = 50;
   double rsiPrev = 50;
   if(UseRSIFilter)
   {
      double rsiArray[];
      ArraySetAsSeries(rsiArray, true);
      if(CopyBuffer(rsiHandle, 0, 0, 3, rsiArray) <= 0)
         return;
      rsiValue = rsiArray[0];
      rsiPrev = rsiArray[1];
   }
   
   // Debug info
   static datetime lastDebugTime = 0;
   datetime currentTime = TimeCurrent();
   if(EnableDebug && (currentTime - lastDebugTime > DebugInterval)) // Print based on interval
   {
      Print("=== Fibo Circle Debug ===");
      Print("High: ", highPrice, " | Low: ", lowPrice, " | Range: ", fiboRange);
      Print("Entry BUY: ", entryPriceLow, " | Entry SELL: ", entryPriceHigh);
      Print("Current Ask: ", currentAsk, " | Current Bid: ", currentBid);
      Print("RSI: ", rsiValue);
      Print("TP BUY: ", tpPriceLow, " | TP SELL: ", tpPriceHigh);
      Print("Distance to BUY Entry: ", (currentAsk - entryPriceLow)/_Point, " points");
      Print("Distance to SELL Entry: ", (entryPriceHigh - currentBid)/_Point, " points");
      lastDebugTime = currentTime;
   }
   
   // Check BUY Signal
   bool buySignal = CheckBuySignal(currentAsk, rsiValue, rsiPrev);
   if(buySignal)
   {
      Print(">>> BUY SIGNAL DETECTED! Price: ", currentAsk, " RSI: ", rsiValue);
      OpenBuyOrder(currentAsk);
   }
   
   // Check SELL Signal
   bool sellSignal = CheckSellSignal(currentBid, rsiValue, rsiPrev);
   if(sellSignal)
   {
      Print(">>> SELL SIGNAL DETECTED! Price: ", currentBid, " RSI: ", rsiValue);
      OpenSellOrder(currentBid);
   }
}

//+------------------------------------------------------------------+
//| Check Buy Signal                                                  |
//+------------------------------------------------------------------+
bool CheckBuySignal(double currentPrice, double rsiValue, double rsiPrev)
{
   // BUY Signal: Price TOUCHES Fibo Support + RSI Filter
   double tolerance = TouchTolerance * _Point;
   
   // Get previous prices to check for touch
   double low0 = iLow(_Symbol, PERIOD_CURRENT, 0);
   double low1 = iLow(_Symbol, PERIOD_CURRENT, 1);
   double low2 = iLow(_Symbol, PERIOD_CURRENT, 2);
   
   // Check if price TOUCHED entry level (strict check - must touch the line)
   bool priceCondition = false;
   
   // Current price near entry
   if(currentPrice >= entryPriceLow - tolerance && currentPrice <= entryPriceLow + tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[BUY] Price condition MET: Current Ask within tolerance");
   }
   
   // Previous bars touched entry level
   if(low0 <= entryPriceLow + tolerance && low0 >= entryPriceLow - tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[BUY] Price condition MET: Bar 0 Low touched entry");
   }
   
   if(low1 <= entryPriceLow + tolerance && low1 >= entryPriceLow - tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[BUY] Price condition MET: Bar 1 Low touched entry");
   }
      
   if(low2 <= entryPriceLow + tolerance && low2 >= entryPriceLow - tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[BUY] Price condition MET: Bar 2 Low touched entry");
   }
   
   if(!priceCondition)
   {
      if(EnableDebug) Print("[BUY] REJECTED: Price not at entry level. Entry=", entryPriceLow, " Ask=", currentPrice, " Low0=", low0, " Tolerance=", tolerance/_Point, " points");
      return false;
   }
   
   // Check RSI condition for BUY (Oversold Reversal)
   if(UseRSIFilter)
   {
      if(RSI_WaitReversal)
      {
         // STRICT MODE: Wait for RSI to be oversold and then reverse back up
         // RSI was < 30 and now > 30 (reversal confirmation)
         if(!(rsiPrev < RSI_OversoldLevel && rsiValue > RSI_OversoldLevel))
         {
            if(EnableDebug) Print("[BUY] REJECTED: RSI Reversal not confirmed. RSI=", rsiValue, " RSIPrev=", rsiPrev, " Need: RSIPrev<", RSI_OversoldLevel, " AND RSI>", RSI_OversoldLevel);
            return false;
         }
         if(EnableDebug) Print("[BUY] RSI Reversal condition MET");
      }
      else
      {
         // FLEXIBLE MODE: Just check if RSI is NOT overbought (allow neutral and oversold)
         // This allows entry as long as RSI is reasonable for BUY
         if(rsiValue > RSI_OverboughtLevel)
         {
            if(EnableDebug) Print("[BUY] REJECTED: RSI too high (overbought). RSI=", rsiValue, " Max=", RSI_OverboughtLevel);
            return false;
         }
         if(EnableDebug) Print("[BUY] RSI condition MET: RSI=", rsiValue, " (below ", RSI_OverboughtLevel, ")");
      }
   }
   
   // Check Market Structure for BUY (Warning only, or block if enabled)
   if(UseMarketStructure && BlockCounterTrend)
   {
      // STRICT MODE: Block trades against trend
      if(currentTrend != MS_BULLISH)
      {
         if(EnableDebug) Print("[BUY] ⚠️  BLOCKED: Counter-trend trade. Structure:", EnumToString(currentTrend));
         return false;
      }
      if(EnableDebug) Print("[BUY] ✅ Market Structure: BULLISH - Trade allowed");
   }
   else if(UseMarketStructure)
   {
      // DISPLAY MODE: Show warning but allow trade
      if(currentTrend != MS_BULLISH)
      {
         Print("[BUY] ⚠️  WARNING: Counter-trend trade! Current Structure:", EnumToString(currentTrend), " - Trading anyway");
      }
      else
      {
         if(EnableDebug) Print("[BUY] ✅ Market Structure: BULLISH - Trade with trend");
      }
   }
   
   // Check if already have BUY order (only if not allowing multiple same direction)
   if(!AllowMultipleSameDirection && HasOpenPosition(POSITION_TYPE_BUY))
   {
      // Check if existing BUY is too close
      if(HasPositionNearPrice(POSITION_TYPE_BUY, currentPrice, MinOrderDistance))
      {
         if(EnableDebug) Print("[BUY] REJECTED: Already have BUY position too close (", MinOrderDistance, " points)");
         return false;
      }
   }
   
   // Check price action if enabled
   if(UsePriceAction)
   {
      if(!IsBullishPriceAction())
      {
         if(EnableDebug) Print("[BUY] REJECTED: Bullish price action not confirmed");
         return false;
      }
      if(EnableDebug) Print("[BUY] Price action condition MET");
   }
   
   if(EnableDebug) Print("[BUY] ✅ ALL CONDITIONS MET - SIGNAL CONFIRMED!");
   return true;
}

//+------------------------------------------------------------------+
//| Check Sell Signal                                                 |
//+------------------------------------------------------------------+
bool CheckSellSignal(double currentPrice, double rsiValue, double rsiPrev)
{
   // SELL Signal: Price TOUCHES Fibo Resistance + RSI Filter
   double tolerance = TouchTolerance * _Point;
   
   // Get previous prices to check for touch
   double high0 = iHigh(_Symbol, PERIOD_CURRENT, 0);
   double high1 = iHigh(_Symbol, PERIOD_CURRENT, 1);
   double high2 = iHigh(_Symbol, PERIOD_CURRENT, 2);
   
   // Check if price TOUCHED entry level (strict check - must touch the line)
   bool priceCondition = false;
   
   // Current price near entry
   if(currentPrice >= entryPriceHigh - tolerance && currentPrice <= entryPriceHigh + tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[SELL] Price condition MET: Current Bid within tolerance");
   }
   
   // Previous bars touched entry level
   if(high0 >= entryPriceHigh - tolerance && high0 <= entryPriceHigh + tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[SELL] Price condition MET: Bar 0 High touched entry");
   }
      
   if(high1 >= entryPriceHigh - tolerance && high1 <= entryPriceHigh + tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[SELL] Price condition MET: Bar 1 High touched entry");
   }
      
   if(high2 >= entryPriceHigh - tolerance && high2 <= entryPriceHigh + tolerance)
   {
      priceCondition = true;
      if(EnableDebug) Print("[SELL] Price condition MET: Bar 2 High touched entry");
   }
   
   if(!priceCondition)
   {
      if(EnableDebug) Print("[SELL] REJECTED: Price not at entry level. Entry=", entryPriceHigh, " Bid=", currentPrice, " High0=", high0, " Tolerance=", tolerance/_Point, " points");
      return false;
   }
   
   // Check RSI condition for SELL (Overbought Reversal)
   if(UseRSIFilter)
   {
      if(RSI_WaitReversal)
      {
         // STRICT MODE: Wait for RSI to be overbought and then reverse back down
         // RSI was > 70 and now < 70 (reversal confirmation)
         if(!(rsiPrev > RSI_OverboughtLevel && rsiValue < RSI_OverboughtLevel))
         {
            if(EnableDebug) Print("[SELL] REJECTED: RSI Reversal not confirmed. RSI=", rsiValue, " RSIPrev=", rsiPrev, " Need: RSIPrev>", RSI_OverboughtLevel, " AND RSI<", RSI_OverboughtLevel);
            return false;
         }
         if(EnableDebug) Print("[SELL] RSI Reversal condition MET");
      }
      else
      {
         // FLEXIBLE MODE: Just check if RSI is NOT oversold (allow neutral and overbought)
         // This allows entry as long as RSI is reasonable for SELL
         if(rsiValue < RSI_OversoldLevel)
         {
            if(EnableDebug) Print("[SELL] REJECTED: RSI too low (oversold). RSI=", rsiValue, " Min=", RSI_OversoldLevel);
            return false;
         }
         if(EnableDebug) Print("[SELL] RSI condition MET: RSI=", rsiValue, " (above ", RSI_OversoldLevel, ")");
      }
   }
   
   // Check Market Structure for SELL (Warning only, or block if enabled)
   if(UseMarketStructure && BlockCounterTrend)
   {
      // STRICT MODE: Block trades against trend
      if(currentTrend != MS_BEARISH)
      {
         if(EnableDebug) Print("[SELL] ⚠️  BLOCKED: Counter-trend trade. Structure:", EnumToString(currentTrend));
         return false;
      }
      if(EnableDebug) Print("[SELL] ✅ Market Structure: BEARISH - Trade allowed");
   }
   else if(UseMarketStructure)
   {
      // DISPLAY MODE: Show warning but allow trade
      if(currentTrend != MS_BEARISH)
      {
         Print("[SELL] ⚠️  WARNING: Counter-trend trade! Current Structure:", EnumToString(currentTrend), " - Trading anyway");
      }
      else
      {
         if(EnableDebug) Print("[SELL] ✅ Market Structure: BEARISH - Trade with trend");
      }
   }
   
   // Check if already have SELL order (only if not allowing multiple same direction)
   if(!AllowMultipleSameDirection && HasOpenPosition(POSITION_TYPE_SELL))
   {
      // Check if existing SELL is too close
      if(HasPositionNearPrice(POSITION_TYPE_SELL, currentPrice, MinOrderDistance))
      {
         if(EnableDebug) Print("[SELL] REJECTED: Already have SELL position too close (", MinOrderDistance, " points)");
         return false;
      }
   }
   
   // Check price action if enabled
   if(UsePriceAction)
   {
      if(!IsBearishPriceAction())
      {
         if(EnableDebug) Print("[SELL] REJECTED: Bearish price action not confirmed");
         return false;
      }
      if(EnableDebug) Print("[SELL] Price action condition MET");
   }
   
   if(EnableDebug) Print("[SELL] ✅ ALL CONDITIONS MET - SIGNAL CONFIRMED!");
   return true;
}

//+------------------------------------------------------------------+
//| Open Buy Order                                                    |
//+------------------------------------------------------------------+
void OpenBuyOrder(double entryPrice)
{
   double sl = UseFiboSL ? slPriceLow : entryPrice - FixedSL_Pips * _Point * 10;
   double tp = UseFiboTP ? tpPriceLow : entryPrice + FixedTP_Pips * _Point * 10;
   
   double lotSize = CalculateLotSize(entryPrice, sl);
   
   if(trade.Buy(lotSize, _Symbol, entryPrice, sl, tp, TradeComment))
   {
      Print("BUY Order Opened: Entry=", entryPrice, " SL=", sl, " TP=", tp, " Lot=", lotSize);
   }
   else
   {
      Print("Failed to open BUY order. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Open Sell Order                                                   |
//+------------------------------------------------------------------+
void OpenSellOrder(double entryPrice)
{
   double sl = UseFiboSL ? slPriceHigh : entryPrice + FixedSL_Pips * _Point * 10;
   double tp = UseFiboTP ? tpPriceHigh : entryPrice - FixedTP_Pips * _Point * 10;
   
   double lotSize = CalculateLotSize(entryPrice, sl);
   
   if(trade.Sell(lotSize, _Symbol, entryPrice, sl, tp, TradeComment))
   {
      Print("SELL Order Opened: Entry=", entryPrice, " SL=", sl, " TP=", tp, " Lot=", lotSize);
   }
   else
   {
      Print("Failed to open SELL order. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Calculate Lot Size                                                |
//+------------------------------------------------------------------+
double CalculateLotSize(double entryPrice, double slPrice)
{
   double lotSize = FixedLot;
   
   if(UseAutoRisk)
   {
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = accountBalance * RiskPercent / 100.0;
      double slDistance = MathAbs(entryPrice - slPrice);
      
      if(slDistance > 0)
      {
         double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
         double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
         
         lotSize = riskAmount / (slDistance / tickSize * tickValue);
         lotSize = NormalizeLot(lotSize);
      }
   }
   
   return lotSize;
}

//+------------------------------------------------------------------+
//| Normalize Lot Size                                                |
//+------------------------------------------------------------------+
double NormalizeLot(double lot)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   lot = MathMax(lot, MinLot);
   lot = MathMin(lot, MaxLot);
   lot = MathMax(lot, minLot);
   lot = MathMin(lot, maxLot);
   
   lot = MathFloor(lot / lotStep) * lotStep;
   
   return lot;
}

//+------------------------------------------------------------------+
//| Manage Open Positions                                             |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      
      // Apply trailing stop
      if(UseTrailingStop)
      {
         ApplyTrailingStop(ticket);
      }
   }
}

//+------------------------------------------------------------------+
//| Apply Trailing Stop                                               |
//+------------------------------------------------------------------+
void ApplyTrailingStop(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return;
   
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentSL = PositionGetDouble(POSITION_SL);
   double currentTP = PositionGetDouble(POSITION_TP);
   
   double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   double trailingDist = TrailingDistance * _Point;
   double trailingStep = TrailingStep * _Point;
   
   if(posType == POSITION_TYPE_BUY)
   {
      double newSL = currentBid - trailingDist;
      
      if(currentBid - openPrice > trailingDist)
      {
         if(currentSL == 0 || newSL > currentSL + trailingStep)
         {
            trade.PositionModify(ticket, newSL, currentTP);
         }
      }
   }
   else if(posType == POSITION_TYPE_SELL)
   {
      double newSL = currentAsk + trailingDist;
      
      if(openPrice - currentAsk > trailingDist)
      {
         if(currentSL == 0 || newSL < currentSL - trailingStep)
         {
            trade.PositionModify(ticket, newSL, currentTP);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Count Open Orders                                                 |
//+------------------------------------------------------------------+
int CountOpenOrders()
{
   int count = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
         PositionGetInteger(POSITION_MAGIC) == MagicNumber)
      {
         count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Check if has open position of type                                |
//+------------------------------------------------------------------+
bool HasOpenPosition(ENUM_POSITION_TYPE posType)
{
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
         PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
         PositionGetInteger(POSITION_TYPE) == posType)
      {
         return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Check if has position near price                                  |
//+------------------------------------------------------------------+
bool HasPositionNearPrice(ENUM_POSITION_TYPE posType, double checkPrice, int minDistance)
{
   double minDist = minDistance * _Point;
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
         PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
         PositionGetInteger(POSITION_TYPE) == posType)
      {
         double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         double distance = MathAbs(checkPrice - openPrice);
         
         if(distance < minDist)
         {
            if(EnableDebug) Print("Found ", EnumToString(posType), " position at ", openPrice, 
                                  " distance: ", distance/_Point, " points (min: ", minDistance, ")");
            return true;
         }
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Check Bullish Price Action                                        |
//+------------------------------------------------------------------+
bool IsBullishPriceAction()
{
   double open1 = iOpen(_Symbol, PERIOD_CURRENT, 1);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   double high1 = iHigh(_Symbol, PERIOD_CURRENT, 1);
   double low1 = iLow(_Symbol, PERIOD_CURRENT, 1);
   
   // Simple bullish candle check
   if(close1 > open1)
   {
      double bodySize = close1 - open1;
      double candleSize = high1 - low1;
      
      if(candleSize > 0 && bodySize / candleSize > 0.5)
         return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Check Bearish Price Action                                        |
//+------------------------------------------------------------------+
bool IsBearishPriceAction()
{
   double open1 = iOpen(_Symbol, PERIOD_CURRENT, 1);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   double high1 = iHigh(_Symbol, PERIOD_CURRENT, 1);
   double low1 = iLow(_Symbol, PERIOD_CURRENT, 1);
   
   // Simple bearish candle check
   if(close1 < open1)
   {
      double bodySize = open1 - close1;
      double candleSize = high1 - low1;
      
      if(candleSize > 0 && bodySize / candleSize > 0.5)
         return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Draw Fibonacci Circles on Chart                                   |
//+------------------------------------------------------------------+
void DrawFibonacciCircles()
{
   if(fiboRange <= 0 || !setupValid) return;
   
   // Get time range for drawing (from swing low to current)
   datetime timeNow = TimeCurrent();
   datetime timeStart = MathMin(swingHighTime, swingLowTime);
   
   // Draw horizontal lines for reference
   DrawHLine("FiboCircle_High", highPrice, clrRed, STYLE_SOLID, 2);
   DrawHLine("FiboCircle_Low", lowPrice, clrGreen, STYLE_SOLID, 2);
   DrawHLine("FiboCircle_Center", fiboCenter, clrGray, STYLE_DOT, 1);
   
   // Draw actual Fibonacci CIRCLES (ellipses)
   // Circle at each Fibonacci level
   DrawCircle("FiboCircle_Circle_0236", timeStart, timeNow, fiboCenter, fiboRange * 0.236, clrDodgerBlue, STYLE_DOT, 1);
   DrawCircle("FiboCircle_Circle_0382", timeStart, timeNow, fiboCenter, fiboRange * 0.382, clrDodgerBlue, STYLE_DOT, 1);
   DrawCircle("FiboCircle_Circle_0500", timeStart, timeNow, fiboCenter, fiboRange * 0.500, clrDodgerBlue, STYLE_DOT, 1);
   DrawCircle("FiboCircle_Circle_0618", timeStart, timeNow, fiboCenter, fiboRange * 0.618, clrAqua, STYLE_SOLID, 2);
   DrawCircle("FiboCircle_Circle_0786", timeStart, timeNow, fiboCenter, fiboRange * 0.786, clrDodgerBlue, STYLE_DOT, 1);
   DrawCircle("FiboCircle_Circle_1000", timeStart, timeNow, fiboCenter, fiboRange * 0.500, clrWhite, STYLE_SOLID, 2);
   DrawCircle("FiboCircle_Circle_1272", timeStart, timeNow, fiboCenter, fiboRange * 0.636, clrYellow, STYLE_DASH, 2);
   DrawCircle("FiboCircle_Circle_1618", timeStart, timeNow, fiboCenter, fiboRange * 0.809, clrOrange, STYLE_DASH, 1);
   
   // Draw Entry levels (127.2%)
   DrawHLine("FiboCircle_Entry_Low", entryPriceLow, clrYellow, STYLE_DASH, 3);
   DrawHLine("FiboCircle_Entry_High", entryPriceHigh, clrYellow, STYLE_DASH, 3);
   
   // Draw TP levels (61.8%)
   DrawHLine("FiboCircle_TP_Low", tpPriceLow, clrLime, STYLE_DASHDOT, 2);
   DrawHLine("FiboCircle_TP_High", tpPriceHigh, clrLime, STYLE_DASHDOT, 2);
   
   // Draw SL levels
   if(UseFiboSL)
   {
      DrawHLine("FiboCircle_SL_Low", slPriceLow, clrRed, STYLE_DASHDOT, 2);
      DrawHLine("FiboCircle_SL_High", slPriceHigh, clrRed, STYLE_DASHDOT, 2);
   }
   
   // Draw labels for Fibonacci levels
   DrawLabel("FiboCircle_Label_High", "High (100%)", timeNow, highPrice, clrRed);
   DrawLabel("FiboCircle_Label_Low", "Low (0%)", timeNow, lowPrice, clrGreen);
   DrawLabel("FiboCircle_Label_0618", "61.8% (TP)", timeNow, fiboPrice_0618, clrAqua);
   
   string buyEntryText = StringFormat("%.1f%% Entry (BUY)", BuyEntryLevel*100);
   string sellEntryText = StringFormat("%.1f%% Entry (SELL)", SellEntryLevel*100);
   DrawLabel("FiboCircle_Label_Entry_Low", buyEntryText, timeNow, entryPriceLow, clrYellow);
   DrawLabel("FiboCircle_Label_Entry_High", sellEntryText, timeNow, entryPriceHigh, clrYellow);
}

//+------------------------------------------------------------------+
//| Draw Circle (Ellipse) on Chart                                    |
//+------------------------------------------------------------------+
void DrawCircle(string name, datetime time1, datetime time2, double centerPrice, double radius, color clr, ENUM_LINE_STYLE style, int width)
{
   double price1 = centerPrice + radius;
   double price2 = centerPrice - radius;
   
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_ELLIPSE, 0, time1, price1, time2, price2);
   }
   else
   {
      ObjectMove(0, name, 0, time1, price1);
      ObjectMove(0, name, 1, time2, price2);
   }
   
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_FILL, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 0);  // Send to back
}

//+------------------------------------------------------------------+
//| Draw Horizontal Line                                              |
//+------------------------------------------------------------------+
void DrawHLine(string name, double price, color clr, ENUM_LINE_STYLE style, int width)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_HLINE, 0, 0, price);
   }
   
   ObjectSetDouble(0, name, OBJPROP_PRICE, price);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 0);  // Send to back
}

//+------------------------------------------------------------------+
//| Draw Text Label at Price Level                                    |
//+------------------------------------------------------------------+
void DrawLabel(string name, string text, datetime time, double price, color clr)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_TEXT, 0, time, price);
   }
   else
   {
      ObjectMove(0, name, 0, time, price);
   }
   
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 1000);  // Bring to front
}

//+------------------------------------------------------------------+
//| Update Dashboard                                                   |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string info = "";
   info += "╔══════════════════════════════════╗\n";
   info += "║   FIBONACCI CIRCLE EA v1.0      ║\n";
   info += "╚══════════════════════════════════╝\n";
   info += "\n";
   
   if(!setupValid)
   {
      info += "⚠️  Waiting for valid Swing setup...\n";
      info += StringFormat("   Lookback: %d bars\n", SwingLookback);
      info += StringFormat("   Strength: %d\n", SwingStrength);
      CreateLabel("Dashboard_Info", info, Dashboard_X, Dashboard_Y, Dashboard_Color);
      return;
   }
   
   info += "📊 Swing Analysis:\n";
   info += StringFormat("   High:       %.5f (Bar %d)\n", highPrice, swingHighBar);
   info += StringFormat("   Low:        %.5f (Bar %d)\n", lowPrice, swingLowBar);
   info += StringFormat("   Range:      %.5f (%.0f pips)\n", fiboRange, fiboRange / _Point / 10);
   info += StringFormat("   Setup:      %s\n", LockSwingSetup ? "🔒 LOCKED" : "🔓 Dynamic");
   info += "\n";
   info += "🎯 ENTRY Levels:\n";
   info += StringFormat("   🟢 BUY:     %.5f (Fibo %.1f%%)\n", entryPriceLow, BuyEntryLevel*100);
   info += StringFormat("   🔴 SELL:    %.5f (Fibo %.1f%%)\n", entryPriceHigh, SellEntryLevel*100);
   info += "\n";
   info += "✅ TAKE PROFIT (Fibo 61.8%):\n";
   info += StringFormat("   🟢 BUY TP:  %.5f\n", tpPriceLow);
   info += StringFormat("   🔴 SELL TP: %.5f\n", tpPriceHigh);
   info += "\n";
   
   // SL Info
   if(UseFiboSL)
   {
      info += "🛑 STOP LOSS (Fibo 161.8%):\n";
      info += StringFormat("   🟢 BUY SL:  %.5f\n", slPriceLow);
      info += StringFormat("   🔴 SELL SL: %.5f\n", slPriceHigh);
      info += "\n";
   }
   
   // Current Price Info
   double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   info += "💱 Current Price:\n";
   info += StringFormat("   Bid:        %.5f\n", currentBid);
   info += StringFormat("   Ask:        %.5f\n", currentAsk);
   info += "\n";
   
   // Distance to Entry
   double distToBuyEntry = (currentAsk - entryPriceLow) / _Point;
   double distToSellEntry = (entryPriceHigh - currentBid) / _Point;
   info += "📏 Distance to Entry:\n";
   info += StringFormat("   To BUY:     %.0f points\n", distToBuyEntry);
   info += StringFormat("   To SELL:    %.0f points\n", distToSellEntry);
   info += "\n";
   
   // RSI Info
   if(UseRSIFilter)
   {
      double rsiArray[];
      ArraySetAsSeries(rsiArray, true);
      if(CopyBuffer(rsiHandle, 0, 0, 1, rsiArray) > 0)
      {
         string rsiStatus = "";
         if(rsiArray[0] < RSI_OversoldLevel)
            rsiStatus = "🔴 OVERSOLD (Potential BUY)";
         else if(rsiArray[0] > RSI_OverboughtLevel)
            rsiStatus = "🔴 OVERBOUGHT (Potential SELL)";
         else
            rsiStatus = "⚪ NEUTRAL";
            
         info += StringFormat("📈 RSI(14):    %.2f %s\n", rsiArray[0], rsiStatus);
         info += StringFormat("   Oversold:  < %d | Overbought: > %d\n", RSI_OversoldLevel, RSI_OverboughtLevel);
      }
      info += "\n";
   }
   
   // Market Structure Info
   if(UseMarketStructure)
   {
      info += "📐 Market Structure:\n";
      string trendIcon = "";
      string trendText = "";
      
      if(currentTrend == MS_BULLISH)
      {
         trendIcon = "🟢";
         trendText = "BULLISH (HH+HL)";
      }
      else if(currentTrend == MS_BEARISH)
      {
         trendIcon = "🔴";
         trendText = "BEARISH (LH+LL)";
      }
      else
      {
         trendIcon = "⚪";
         trendText = "NEUTRAL";
      }
      
      info += StringFormat("   Trend:      %s %s\n", trendIcon, trendText);
      
      if(chochDetected)
         info += StringFormat("   Signal:     ⚡ %s\n", chochType);
      else if(bosDetected)
         info += "   Signal:     ✅ BOS (Continuation)\n";
      else
         info += "   Signal:     ⏳ Waiting...\n";
         
      info += "\n";
   }
   
   // Positions info
   int totalPos = CountOpenOrders();
   int buyPos = 0, sellPos = 0;
   double totalProfit = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
         PositionGetInteger(POSITION_MAGIC) == MagicNumber)
      {
         totalProfit += PositionGetDouble(POSITION_PROFIT);
         if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            buyPos++;
         else
            sellPos++;
      }
   }
   
   info += "💼 Active Positions:\n";
   info += StringFormat("   Total:      %d / %d\n", totalPos, MaxOrders);
   if(totalPos > 0)
   {
      info += StringFormat("   🟢 BUY:     %d | 🔴 SELL:    %d\n", buyPos, sellPos);
      string profitColor = totalProfit >= 0 ? "🟢" : "🔴";
      info += StringFormat("   Profit:     %s %.2f %s\n", profitColor, totalProfit, AccountInfoString(ACCOUNT_CURRENCY));
   }
   info += "\n";
   info += "⚙️  Settings:\n";
   info += StringFormat("   Lot Mode:   %s\n", UseAutoRisk ? "Auto Risk" : "Fixed");
   info += StringFormat("   Lot Size:   %.2f\n", UseAutoRisk ? 0.0 : FixedLot);
   info += StringFormat("   Trailing:   %s\n", UseTrailingStop ? "ON" : "OFF");
   info += StringFormat("   Structure:  %s\n", UseMarketStructure ? (BlockCounterTrend ? "STRICT" : "INFO") : "OFF");
   info += StringFormat("   RSI Filter: %s\n", UseRSIFilter ? "ON" : "OFF");
   info += StringFormat("   Hedging:    %s\n", AllowHedging ? "ON" : "OFF");
   info += StringFormat("   Multi-Same: %s\n", AllowMultipleSameDirection ? "ON" : "OFF");
   
   CreateLabel("Dashboard_Info", info, Dashboard_X, Dashboard_Y, Dashboard_Color);
}

//+------------------------------------------------------------------+
//| Create Label                                                       |
//+------------------------------------------------------------------+
void CreateLabel(string name, string text, int x, int y, color clr)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   }
   
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_FONT, "Courier New");
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);  // Foreground
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 2000);  // Very top layer
}

//+------------------------------------------------------------------+

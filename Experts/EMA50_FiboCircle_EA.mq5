//+------------------------------------------------------------------+
//|                                        EMA50_FiboCircle_EA.mq5   |
//|                        EA using EMA50 and Fibonacci Circle       |
//+------------------------------------------------------------------+
#property copyright "EMA50 & Fibo Circle EA"
#property link      ""
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include "..\Include\FiboCircle_Library.mqh"

//--- Input Parameters
input group "=== EMA Settings ==="
input int                  InpEMAPeriod = 50;                    // EMA Period
input ENUM_APPLIED_PRICE   InpEMAPrice = PRICE_CLOSE;            // EMA Applied Price

input group "=== Fibonacci Circle Settings ==="
input int                  InpFiboLookback = 100;                // Fibo Lookback Bars
input double               InpFiboTPLevel = 0.618;               // Fibo TP Level (0.618 = 61.8%)
input double               InpFiboExtension = 1.272;             // Fibo Extension Level

input group "=== Trade Settings ==="
input double               InpLotSize = 0.01;                    // Lot Size
input int                  InpMagicNumber = 123456;              // Magic Number
input int                  InpSlippage = 30;                     // Slippage (points)
input double               InpRiskPercent = 2.0;                 // Risk % per Trade
input bool                 InpUseFixedLot = true;                // Use Fixed Lot Size

input group "=== Risk Management ==="
input double               InpStopLossATR = 2.0;                 // Stop Loss ATR Multiplier
input int                  InpATRPeriod = 14;                    // ATR Period
input bool                 InpUseTrailingStop = true;            // Use Trailing Stop
input double               InpTrailingStopFibo = 0.382;          // Trailing Stop Fibo Level

input group "=== Trade Filters ==="
input int                  InpMinBarsSinceEntry = 5;             // Min Bars Between Entries
input double               InpMinEMADistance = 20;               // Min Distance from EMA (points)
input bool                 InpOnlyTradeWithTrend = true;         // Only Trade With Trend

input group "=== Dashboard Settings ==="
input bool                 InpShowDashboard = true;              // Show Dashboard
input int                  InpDashboardX = 20;                   // Dashboard X Position
input int                  InpDashboardY = 30;                   // Dashboard Y Position

//--- Global Variables
CTrade            trade;
CPositionInfo     positionInfo;
CAccountInfo      accountInfo;
CFibonacciCircle  *fiboCircle;

int               emaHandle;
int               atrHandle;
double            emaBuffer[];
double            atrBuffer[];

datetime          lastBarTime = 0;
datetime          lastBuyTime = 0;
datetime          lastSellTime = 0;

//--- Statistics
int               totalTrades = 0;
int               winTrades = 0;
int               lossTrades = 0;
double            totalProfit = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Set magic number
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(ORDER_FILLING_FOK);
   
   // Initialize Fibonacci Circle
   fiboCircle = new CFibonacciCircle(_Symbol);
   if(!fiboCircle->Calculate(InpFiboLookback, PERIOD_CURRENT))
   {
      Print("Failed to calculate Fibonacci Circle!");
   }
   
   // Create EMA indicator
   emaHandle = iMA(_Symbol, PERIOD_CURRENT, InpEMAPeriod, 0, MODE_EMA, InpEMAPrice);
   if(emaHandle == INVALID_HANDLE)
   {
      Print("Failed to create EMA indicator!");
      return(INIT_FAILED);
   }
   
   // Create ATR indicator
   atrHandle = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   if(atrHandle == INVALID_HANDLE)
   {
      Print("Failed to create ATR indicator!");
      return(INIT_FAILED);
   }
   
   // Set array as series
   ArraySetAsSeries(emaBuffer, true);
   ArraySetAsSeries(atrBuffer, true);
   
   Print("=== EMA50 Fibo Circle EA Initialized ===");
   Print("Symbol: ", _Symbol);
   Print("EMA Period: ", InpEMAPeriod);
   Print("Fibo Lookback: ", InpFiboLookback);
   Print("Magic Number: ", InpMagicNumber);
   
   // Create Dashboard
   if(InpShowDashboard)
      CreateDashboard();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Release indicators
   if(emaHandle != INVALID_HANDLE)
      IndicatorRelease(emaHandle);
   if(atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);
   
   // Delete Fibonacci Circle
   if(CheckPointer(fiboCircle) == POINTER_DYNAMIC)
      delete fiboCircle;
   
   // Delete dashboard objects
   DeleteDashboard();
   
   Print("EA Deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBarTime == lastBarTime)
      return;
   lastBarTime = currentBarTime;
   
   // Update indicators
   if(!UpdateIndicators())
      return;
   
   // Update Fibonacci Circle
   fiboCircle->Calculate(InpFiboLookback, PERIOD_CURRENT);
   
   // Manage existing positions
   ManagePositions();
   
   // Check for new trade signals
   CheckTradeSignals();
   
   // Update dashboard
   if(InpShowDashboard)
      UpdateDashboard();
}

//+------------------------------------------------------------------+
//| Update Indicators                                                |
//+------------------------------------------------------------------+
bool UpdateIndicators()
{
   // Copy EMA values
   if(CopyBuffer(emaHandle, 0, 0, 3, emaBuffer) <= 0)
   {
      Print("Failed to copy EMA buffer!");
      return false;
   }
   
   // Copy ATR values
   if(CopyBuffer(atrHandle, 0, 0, 2, atrBuffer) <= 0)
   {
      Print("Failed to copy ATR buffer!");
      return false;
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Check Trade Signals                                              |
//+------------------------------------------------------------------+
void CheckTradeSignals()
{
   // Get current price
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double currentEMA = emaBuffer[0];
   double prevEMA = emaBuffer[1];
   
   // Get Fibo levels
   double fiboCenter = fiboCircle->GetCenter();
   double fiboHigh = fiboCircle->GetHigh();
   double fiboLow = fiboCircle->GetLow();
   
   // Calculate distance from EMA
   double distanceFromEMA = MathAbs(bid - currentEMA) / _Point;
   
   // Check if enough time passed since last trade
   int barsSinceLastBuy = 999;
   int barsSinceLastSell = 999;
   if(lastBuyTime > 0)
      barsSinceLastBuy = Bars(_Symbol, PERIOD_CURRENT, lastBuyTime, TimeCurrent());
   if(lastSellTime > 0)
      barsSinceLastSell = Bars(_Symbol, PERIOD_CURRENT, lastSellTime, TimeCurrent());
   
   // === BUY SIGNAL ===
   // Conditions:
   // 1. Price crosses above EMA50
   // 2. Price is above Fibo center (uptrend)
   // 3. Min distance from EMA met
   // 4. No recent BUY
   bool buySignal = false;
   if(barsSinceLastBuy >= InpMinBarsSinceEntry)
   {
      double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);
      double prevPrevClose = iClose(_Symbol, PERIOD_CURRENT, 2);
      
      // Price crossed above EMA
      if(prevPrevClose < prevEMA && prevClose > currentEMA)
      {
         if(!InpOnlyTradeWithTrend || bid > fiboCenter)
         {
            if(distanceFromEMA >= InpMinEMADistance)
            {
               buySignal = true;
            }
         }
      }
      
      // Alternative: Price bounced from EMA (support)
      if(!buySignal && bid > fiboCenter)
      {
         double low = iLow(_Symbol, PERIOD_CURRENT, 1);
         if(low <= currentEMA && bid > currentEMA)
         {
            if(MathAbs(low - currentEMA) / _Point <= InpMinEMADistance * 2)
            {
               buySignal = true;
            }
         }
      }
   }
   
   // === SELL SIGNAL ===
   // Conditions:
   // 1. Price crosses below EMA50
   // 2. Price is below Fibo center (downtrend)
   // 3. Min distance from EMA met
   // 4. No recent SELL
   bool sellSignal = false;
   if(barsSinceLastSell >= InpMinBarsSinceEntry)
   {
      double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);
      double prevPrevClose = iClose(_Symbol, PERIOD_CURRENT, 2);
      
      // Price crossed below EMA
      if(prevPrevClose > prevEMA && prevClose < currentEMA)
      {
         if(!InpOnlyTradeWithTrend || bid < fiboCenter)
         {
            if(distanceFromEMA >= InpMinEMADistance)
            {
               sellSignal = true;
            }
         }
      }
      
      // Alternative: Price bounced from EMA (resistance)
      if(!sellSignal && bid < fiboCenter)
      {
         double high = iHigh(_Symbol, PERIOD_CURRENT, 1);
         if(high >= currentEMA && bid < currentEMA)
         {
            if(MathAbs(high - currentEMA) / _Point <= InpMinEMADistance * 2)
            {
               sellSignal = true;
            }
         }
      }
   }
   
   // Execute trades
   if(buySignal && !HasPosition(POSITION_TYPE_BUY))
   {
      OpenBuyOrder();
   }
   
   if(sellSignal && !HasPosition(POSITION_TYPE_SELL))
   {
      OpenSellOrder();
   }
}

//+------------------------------------------------------------------+
//| Open Buy Order                                                   |
//+------------------------------------------------------------------+
void OpenBuyOrder()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr = atrBuffer[0];
   
   // Calculate Stop Loss based on ATR
   double stopLoss = ask - (atr * InpStopLossATR);
   
   // Calculate Take Profit based on Fibo Circle
   double takeProfit = fiboCircle->GetBuyTPPrice(InpFiboTPLevel);
   
   // If TP is below entry, use Fibo high as TP
   if(takeProfit <= ask)
   {
      takeProfit = fiboCircle->GetHigh();
   }
   
   // Normalize prices
   stopLoss = NormalizeDouble(stopLoss, _Digits);
   takeProfit = NormalizeDouble(takeProfit, _Digits);
   
   // Calculate lot size
   double lotSize = CalculateLotSize(ask - stopLoss);
   
   // Open position
   if(trade.Buy(lotSize, _Symbol, ask, stopLoss, takeProfit, "EMA50 BUY"))
   {
      lastBuyTime = TimeCurrent();
      totalTrades++;
      Print("BUY Order Opened: Lot=", lotSize, " SL=", stopLoss, " TP=", takeProfit);
   }
   else
   {
      Print("Failed to open BUY order. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Open Sell Order                                                  |
//+------------------------------------------------------------------+
void OpenSellOrder()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double atr = atrBuffer[0];
   
   // Calculate Stop Loss based on ATR
   double stopLoss = bid + (atr * InpStopLossATR);
   
   // Calculate Take Profit based on Fibo Circle
   double takeProfit = fiboCircle->GetSellTPPrice(InpFiboTPLevel);
   
   // If TP is above entry, use Fibo low as TP
   if(takeProfit >= bid)
   {
      takeProfit = fiboCircle->GetLow();
   }
   
   // Normalize prices
   stopLoss = NormalizeDouble(stopLoss, _Digits);
   takeProfit = NormalizeDouble(takeProfit, _Digits);
   
   // Calculate lot size
   double lotSize = CalculateLotSize(stopLoss - bid);
   
   // Open position
   if(trade.Sell(lotSize, _Symbol, bid, stopLoss, takeProfit, "EMA50 SELL"))
   {
      lastSellTime = TimeCurrent();
      totalTrades++;
      Print("SELL Order Opened: Lot=", lotSize, " SL=", stopLoss, " TP=", takeProfit);
   }
   else
   {
      Print("Failed to open SELL order. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Manage Positions (Trailing Stop)                                |
//+------------------------------------------------------------------+
void ManagePositions()
{
   if(!InpUseTrailingStop)
      return;
   
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      
      double posOpenPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double posSL = PositionGetDouble(POSITION_SL);
      double posTP = PositionGetDouble(POSITION_TP);
      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      double currentPrice = (posType == POSITION_TYPE_BUY) ? 
                           SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                           SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      
      // Calculate trailing stop based on Fibo levels
      double trailingStopPrice = 0;
      
      if(posType == POSITION_TYPE_BUY)
      {
         // For BUY: Trail stop up using Fibo levels
         double fiboTrailPrice = fiboCircle->GetPriceAtLevel(InpTrailingStopFibo);
         
         // Use the higher of: current SL or Fibo trail level
         if(currentPrice > posOpenPrice) // In profit
         {
            trailingStopPrice = MathMax(posSL, fiboTrailPrice);
            
            // Ensure new SL is above current SL
            if(trailingStopPrice > posSL + _Point * 10)
            {
               trailingStopPrice = NormalizeDouble(trailingStopPrice, _Digits);
               
               if(trade.PositionModify(ticket, trailingStopPrice, posTP))
               {
                  Print("BUY Trailing Stop Updated: ", trailingStopPrice);
               }
            }
         }
      }
      else // SELL
      {
         // For SELL: Trail stop down using Fibo levels
         double fiboTrailPrice = fiboCircle->GetPriceAtLevel(1.0 - InpTrailingStopFibo);
         
         // Use the lower of: current SL or Fibo trail level
         if(currentPrice < posOpenPrice) // In profit
         {
            trailingStopPrice = (posSL > 0) ? MathMin(posSL, fiboTrailPrice) : fiboTrailPrice;
            
            // Ensure new SL is below current SL
            if(trailingStopPrice < posSL - _Point * 10 || posSL == 0)
            {
               trailingStopPrice = NormalizeDouble(trailingStopPrice, _Digits);
               
               if(trade.PositionModify(ticket, trailingStopPrice, posTP))
               {
                  Print("SELL Trailing Stop Updated: ", trailingStopPrice);
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate Lot Size                                               |
//+------------------------------------------------------------------+
double CalculateLotSize(double stopLossDistance)
{
   if(InpUseFixedLot)
      return InpLotSize;
   
   // Risk-based calculation
   double accountBalance = accountInfo.Balance();
   double riskAmount = accountBalance * InpRiskPercent / 100.0;
   
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   
   double lotSize = (riskAmount * tickSize) / (stopLossDistance * tickValue);
   
   // Normalize lot size
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   lotSize = MathFloor(lotSize / lotStep) * lotStep;
   lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
   
   return lotSize;
}

//+------------------------------------------------------------------+
//| Check if position exists                                         |
//+------------------------------------------------------------------+
bool HasPosition(ENUM_POSITION_TYPE posType)
{
   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(PositionGetInteger(POSITION_TYPE) != posType) continue;
      
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Create Dashboard                                                 |
//+------------------------------------------------------------------+
void CreateDashboard()
{
   string prefix = "EMAdash_";
   int x = InpDashboardX;
   int y = InpDashboardY;
   int lineHeight = 18;
   
   // Background
   ObjectCreate(0, prefix + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_XDISTANCE, x - 5);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_YDISTANCE, y - 5);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_XSIZE, 280);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_YSIZE, 180);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_COLOR, clrGold);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_BACK, true);
   
   // Title
   CreateLabel(prefix + "Title", x, y, "=== EMA50 Fibo Circle EA ===", clrGold, 10, "Arial Bold");
   y = y + lineHeight + 5;
   
   // EMA Info
   CreateLabel(prefix + "EMA", x, y, "EMA50: Loading...", clrWhite, 8);
   y = y + lineHeight;
   
   // Fibo Info
   CreateLabel(prefix + "FiboHigh", x, y, "Fibo High: Loading...", clrLime, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "FiboLow", x, y, "Fibo Low: Loading...", clrRed, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "FiboCenter", x, y, "Fibo Center: Loading...", clrYellow, 8);
   y = y + lineHeight;
   
   // Position Info
   CreateLabel(prefix + "Positions", x, y, "Positions: 0", clrCyan, 8);
   y = y + lineHeight;
   
   // Profit Info
   CreateLabel(prefix + "Profit", x, y, "Profit: 0.00", clrLightGreen, 8);
   y = y + lineHeight;
   
   // Trade Stats
   CreateLabel(prefix + "Trades", x, y, "Trades: 0 (W:0 L:0)", clrWhite, 8);
   y = y + lineHeight;
   
   // Spread
   CreateLabel(prefix + "Spread", x, y, "Spread: 0", clrWhite, 8);
}

//+------------------------------------------------------------------+
//| Create Label                                                     |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize = 8, string font = "Arial")
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, font);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

//+------------------------------------------------------------------+
//| Update Dashboard                                                 |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string prefix = "EMAdash_";
   
   // EMA Value
   string emaName = prefix + "EMA";
   ObjectSetString(0, emaName, OBJPROP_TEXT, StringFormat("EMA50: %.5f", emaBuffer[0]));
   
   // Fibo Values
   string fiboHighName = prefix + "FiboHigh";
   double fiboHigh = fiboCircle->GetHigh();
   ObjectSetString(0, fiboHighName, OBJPROP_TEXT, StringFormat("Fibo High: %.5f", fiboHigh));
   
   string fiboLowName = prefix + "FiboLow";
   double fiboLow = fiboCircle->GetLow();
   ObjectSetString(0, fiboLowName, OBJPROP_TEXT, StringFormat("Fibo Low: %.5f", fiboLow));
   
   string fiboCenterName = prefix + "FiboCenter";
   double fiboCenter = fiboCircle->GetCenter();
   ObjectSetString(0, fiboCenterName, OBJPROP_TEXT, StringFormat("Fibo Center: %.5f", fiboCenter));
   
   // Count positions
   int buyPos = 0;
   int sellPos = 0;
   double profit = 0;
   
   int totalPos = PositionsTotal();
   for(int i = 0; i < totalPos; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         buyPos++;
      else
         sellPos++;
      
      profit += PositionGetDouble(POSITION_PROFIT);
   }
   
   // Update positions
   string posName = prefix + "Positions";
   int totalPositions = buyPos + sellPos;
   ObjectSetString(0, posName, OBJPROP_TEXT, StringFormat("Positions: %d (B:%d S:%d)", totalPositions, buyPos, sellPos));
   
   // Update profit
   string profitName = prefix + "Profit";
   color profitColor = clrLightGreen;
   if(profit < 0) profitColor = clrRed;
   ObjectSetString(0, profitName, OBJPROP_TEXT, StringFormat("Profit: %.2f", profit));
   ObjectSetInteger(0, profitName, OBJPROP_COLOR, profitColor);
   
   // Update trade stats
   string tradesName = prefix + "Trades";
   ObjectSetString(0, tradesName, OBJPROP_TEXT, StringFormat("Trades: %d (W:%d L:%d)", totalTrades, winTrades, lossTrades));
   
   // Update spread
   string spreadName = prefix + "Spread";
   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   ObjectSetString(0, spreadName, OBJPROP_TEXT, StringFormat("Spread: %d", spread));
}

//+------------------------------------------------------------------+
//| Delete Dashboard                                                 |
//+------------------------------------------------------------------+
void DeleteDashboard()
{
   string prefix = "EMAdash_";
   
   ObjectDelete(0, prefix + "BG");
   ObjectDelete(0, prefix + "Title");
   ObjectDelete(0, prefix + "EMA");
   ObjectDelete(0, prefix + "FiboHigh");
   ObjectDelete(0, prefix + "FiboLow");
   ObjectDelete(0, prefix + "FiboCenter");
   ObjectDelete(0, prefix + "Positions");
   ObjectDelete(0, prefix + "Profit");
   ObjectDelete(0, prefix + "Trades");
   ObjectDelete(0, prefix + "Spread");
}
//+------------------------------------------------------------------+

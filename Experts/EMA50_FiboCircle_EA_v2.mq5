//+------------------------------------------------------------------+
//|                                   EMA50_FiboCircle_EA_v2.mq5     |
//|                        EA using EMA50 and Fibonacci Circle       |
//+------------------------------------------------------------------+
#property copyright "EMA50 & Fibo Circle EA v2"
#property link      ""
#property version   "2.00"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>

//--- Input Parameters
input group "=== EMA Settings ==="
input int                  InpEMAPeriod = 50;                    // EMA Period
input ENUM_APPLIED_PRICE   InpEMAPrice = PRICE_CLOSE;            // EMA Applied Price

input group "=== Fibonacci Circle Settings ==="
input int                  InpFiboLookback = 100;                // Fibo Lookback Bars
input double               InpFiboTPLevel = 0.618;               // Fibo TP Level (0.618 = 61.8%)

input group "=== Trade Settings ==="
input double               InpLotSize = 0.01;                    // Lot Size
input int                  InpMagicNumber = 123456;              // Magic Number
input int                  InpSlippage = 30;                     // Slippage (points)

input group "=== Risk Management ==="
input double               InpStopLossATR = 2.0;                 // Stop Loss ATR Multiplier
input int                  InpATRPeriod = 14;                    // ATR Period
input bool                 InpUseTrailingStop = true;            // Use Trailing Stop
input double               InpTrailingStopFibo = 0.382;          // Trailing Stop Fibo Level
input bool                 InpUseQuickBreakeven = true;          // Use Quick Breakeven
input double               InpBreakevenActivation = 30;          // Breakeven Activation (points)
input double               InpBreakevenOffset = 5;               // Breakeven Offset (points)

input group "=== Trade Filters ==="
input int                  InpMinBarsSinceEntry = 5;             // Min Bars Between Entries
input double               InpMinEMADistance = 20;               // Min Distance from EMA (points)
input bool                 InpUseTrendFilter = true;            // Use EMA Slope Trend Filter
input double               InpMinEMASlope = 5;                   // Min EMA Slope (points)
input bool                 InpUseVolatilityFilter = true;       // Use ATR Volatility Filter
input double               InpMinATR = 10;                       // Min ATR (points)

input group "=== Dashboard Settings ==="
input bool                 InpShowDashboard = true;              // Show Dashboard
input int                  InpDashboardX = 20;                   // Dashboard X Position
input int                  InpDashboardY = 30;                   // Dashboard Y Position

//--- Global Variables
CTrade            trade;
CPositionInfo     positionInfo;
CAccountInfo      accountInfo;

int               emaHandle;
int               atrHandle;
double            emaBuffer[];
double            atrBuffer[];

double            fiboHigh = 0;
double            fiboLow = 0;
double            fiboCenter = 0;
double            fiboRange = 0;

datetime          lastBarTime = 0;
datetime          lastBuyTime = 0;
datetime          lastSellTime = 0;

//--- Statistics
int               totalTrades = 0;
int               breakevenCount = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   
   emaHandle = iMA(_Symbol, PERIOD_CURRENT, InpEMAPeriod, 0, MODE_EMA, InpEMAPrice);
   if(emaHandle == INVALID_HANDLE)
   {
      Print("Failed to create EMA indicator!");
      return INIT_FAILED;
   }
   
   atrHandle = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   if(atrHandle == INVALID_HANDLE)
   {
      Print("Failed to create ATR indicator!");
      return INIT_FAILED;
   }
   
   ArraySetAsSeries(emaBuffer, true);
   ArraySetAsSeries(atrBuffer, true);
   
   CalculateFiboLevels();
   
   Print("=== EMA50 Fibo Circle EA v2 Initialized ===");
   
   if(InpShowDashboard)
      CreateDashboard();
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(emaHandle != INVALID_HANDLE)
      IndicatorRelease(emaHandle);
   if(atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);
   
   DeleteDashboard();
   
   Print("EA Deinitialized");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBarTime == lastBarTime)
      return;
   lastBarTime = currentBarTime;
   
   if(!UpdateIndicators())
      return;
   
   CalculateFiboLevels();
   ManagePositions();
   CheckTradeSignals();
   
   if(InpShowDashboard)
      UpdateDashboard();
}

//+------------------------------------------------------------------+
//| Update Indicators                                                |
//+------------------------------------------------------------------+
bool UpdateIndicators()
{
   if(CopyBuffer(emaHandle, 0, 0, 3, emaBuffer) <= 0)
   {
      Print("Failed to copy EMA buffer!");
      return false;
   }
   
   if(CopyBuffer(atrHandle, 0, 0, 2, atrBuffer) <= 0)
   {
      Print("Failed to copy ATR buffer!");
      return false;
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Calculate Fibonacci Levels                                       |
//+------------------------------------------------------------------+
void CalculateFiboLevels()
{
   int highestBar = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpFiboLookback, 1);
   int lowestBar = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, InpFiboLookback, 1);
   
   fiboHigh = iHigh(_Symbol, PERIOD_CURRENT, highestBar);
   fiboLow = iLow(_Symbol, PERIOD_CURRENT, lowestBar);
   fiboRange = fiboHigh - fiboLow;
   fiboCenter = (fiboHigh + fiboLow) / 2.0;
}

//+------------------------------------------------------------------+
//| Get Fibo Price At Level                                          |
//+------------------------------------------------------------------+
double GetFiboPriceAtLevel(double level)
{
   return fiboLow + (fiboRange * level);
}

//+------------------------------------------------------------------+
//| Check Trade Signals                                              |
//+------------------------------------------------------------------+
void CheckTradeSignals()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double currentEMA = emaBuffer[0];
   double prevEMA = emaBuffer[1];
   double prevPrevEMA = emaBuffer[2];
   
   double distanceFromEMA = MathAbs(bid - currentEMA) / _Point;
   
   // Trend Filter: ตรวจสอบว่า EMA มีทิศทางชัดเจน
   double emaSlope = MathAbs(currentEMA - prevPrevEMA) / _Point;
   bool trendStrong = !InpUseTrendFilter || (emaSlope >= InpMinEMASlope);
   
   // Volatility Filter: ตลาดต้องมี Volatility พอสมควร
   double atrPoints = atrBuffer[0] / _Point;
   bool volatilityOK = !InpUseVolatilityFilter || (atrPoints >= InpMinATR);
   
   int barsSinceLastBuy = 999;
   int barsSinceLastSell = 999;
   
   if(lastBuyTime > 0)
      barsSinceLastBuy = Bars(_Symbol, PERIOD_CURRENT, lastBuyTime, TimeCurrent());
   if(lastSellTime > 0)
      barsSinceLastSell = Bars(_Symbol, PERIOD_CURRENT, lastSellTime, TimeCurrent());
   
   // BUY SIGNAL
   bool buySignal = false;
   if(barsSinceLastBuy >= InpMinBarsSinceEntry && trendStrong && volatilityOK)
   {
      double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);
      double prevPrevClose = iClose(_Symbol, PERIOD_CURRENT, 2);
      
      // EMA ต้องมีทิศทางขึ้น
      bool emaTrendUp = currentEMA > prevPrevEMA;
      
      if(prevPrevClose < prevEMA && prevClose > currentEMA && bid > fiboCenter && emaTrendUp)
      {
         if(distanceFromEMA >= InpMinEMADistance)
            buySignal = true;
      }
   }
   
   // SELL SIGNAL
   bool sellSignal = false;
   if(barsSinceLastSell >= InpMinBarsSinceEntry && trendStrong && volatilityOK)
   {
      double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);
      double prevPrevClose = iClose(_Symbol, PERIOD_CURRENT, 2);
      
      // EMA ต้องมีทิศทางลง
      bool emaTrendDown = currentEMA < prevPrevEMA;
      
      if(prevPrevClose > prevEMA && prevClose < currentEMA && bid < fiboCenter && emaTrendDown)
      {
         if(distanceFromEMA >= InpMinEMADistance)
            sellSignal = true;
      }
   }
   
   if(buySignal && !HasPosition(POSITION_TYPE_BUY))
      OpenBuyOrder();
   
   if(sellSignal && !HasPosition(POSITION_TYPE_SELL))
      OpenSellOrder();
}

//+------------------------------------------------------------------+
//| Open Buy Order                                                   |
//+------------------------------------------------------------------+
void OpenBuyOrder()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr = atrBuffer[0];
   
   double stopLoss = ask - (atr * InpStopLossATR);
   
   // TP = Fibo High - (range * (1 - InpFiboTPLevel))
   // สำหรับ 0.618 จะได้ TP ที่ 61.8% extension จาก Fibo Center ไปทาง High
   double takeProfit = fiboCenter + (fiboRange * 0.5 * InpFiboTPLevel / 0.618);
   
   // ถ้า TP ต่ำกว่า Ask ให้ใช้ Fibo High
   if(takeProfit <= ask)
      takeProfit = fiboHigh;
   
   stopLoss = NormalizeDouble(stopLoss, _Digits);
   takeProfit = NormalizeDouble(takeProfit, _Digits);
   
   if(trade.Buy(InpLotSize, _Symbol, ask, stopLoss, takeProfit, "EMA50 BUY"))
   {
      lastBuyTime = TimeCurrent();
      totalTrades++;
      Print("BUY Order Opened");
   }
}

//+------------------------------------------------------------------+
//| Open Sell Order                                                  |
//+------------------------------------------------------------------+
void OpenSellOrder()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double atr = atrBuffer[0];
   
   double stopLoss = bid + (atr * InpStopLossATR);
   
   // TP = Fibo Center - (range * 0.5 * InpFiboTPLevel / 0.618)
   // สำหรับ 0.618 จะได้ TP ที่ 61.8% extension จาก Fibo Center ไปทาง Low
   double takeProfit = fiboCenter - (fiboRange * 0.5 * InpFiboTPLevel / 0.618);
   
   // ถ้า TP สูงกว่า Bid ให้ใช้ Fibo Low
   if(takeProfit >= bid)
      takeProfit = fiboLow;
   
   stopLoss = NormalizeDouble(stopLoss, _Digits);
   takeProfit = NormalizeDouble(takeProfit, _Digits);
   
   if(trade.Sell(InpLotSize, _Symbol, bid, stopLoss, takeProfit, "EMA50 SELL"))
   {
      lastSellTime = TimeCurrent();
      totalTrades++;
      Print("SELL Order Opened");
   }
}

//+------------------------------------------------------------------+
//| Manage Positions                                                 |
//+------------------------------------------------------------------+
void ManagePositions()
{
   if(!InpUseTrailingStop && !InpUseQuickBreakeven)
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
      
      if(posType == POSITION_TYPE_BUY)
      {
         double profit = currentPrice - posOpenPrice;
         double profitPoints = profit / _Point;
         
         // QUICK BREAKEVEN: ขยับ SL ทันทีเมื่อกำไรถึง 30 points
         if(InpUseQuickBreakeven && profitPoints >= InpBreakevenActivation)
         {
            double breakevenSL = posOpenPrice + (_Point * InpBreakevenOffset);
            
            // ถ้า SL ยังต่ำกว่า Breakeven ให้ขยับขึ้นมา
            if(posSL < breakevenSL)
            {
               breakevenSL = NormalizeDouble(breakevenSL, _Digits);
               if(trade.PositionModify(ticket, breakevenSL, posTP))
               {
                  breakevenCount++;
                  Print("BUY Quick Breakeven: ", breakevenSL, " (+", InpBreakevenOffset, " points locked)");
               }
               continue; // ข้ามไปออเดอร์ถัดไป
            }
         }
         
         // TRAILING STOP: เริ่มทำงานเมื่อกำไรถึง Fibo Level หรือผ่าน Breakeven แล้ว
         if(InpUseTrailingStop)
         {
            double minProfitToTrail = (fiboRange * InpTrailingStopFibo) / _Point;
            
            // ลดเกณฑ์ Trail เป็น 50% ของ Fibo Range หรือ 50 points (เลือกค่าที่น้อยกว่า)
            minProfitToTrail = MathMin(minProfitToTrail, 50);
            
            if(profitPoints >= minProfitToTrail)
            {
               // ขยับ SL ให้เป็น Breakeven + 10 points (กันหน้าทุนแน่นอน)
               double newStopLoss = posOpenPrice + (_Point * 10);
               
               // ถ้ากำไรมากขึ้น ขยับ SL ตามไปที่ 70% ของกำไรสูงสุดปัจจุบัน
               double trailAtProfit = posOpenPrice + (profit * 0.7);
               if(trailAtProfit > newStopLoss)
                  newStopLoss = trailAtProfit;
               
               // ต้องสูงกว่า SL เดิมอย่างน้อย 3 points (ลดจาก 5 เพื่อให้ไวขึ้น)
               if(newStopLoss > posSL + (_Point * 3))
               {
                  newStopLoss = NormalizeDouble(newStopLoss, _Digits);
                  trade.PositionModify(ticket, newStopLoss, posTP);
                  Print("BUY Trailing Stop: ", newStopLoss, " (Profit Locked)");
               }
            }
         }
      }
      else
      {
         double profit = posOpenPrice - currentPrice;
         double profitPoints = profit / _Point;
         
         // QUICK BREAKEVEN: ขยับ SL ทันทีเมื่อกำไรถึง 30 points
         if(InpUseQuickBreakeven && profitPoints >= InpBreakevenActivation)
         {
            double breakevenSL = posOpenPrice - (_Point * InpBreakevenOffset);
            
            // ถ้า SL ยังสูงกว่า Breakeven หรือ = 0 ให้ขยับลงมา
            if(posSL > breakevenSL || posSL == 0)
            {
               breakevenSL = NormalizeDouble(breakevenSL, _Digits);
               if(trade.PositionModify(ticket, breakevenSL, posTP))
               {
                  breakevenCount++;
                  Print("SELL Quick Breakeven: ", breakevenSL, " (+", InpBreakevenOffset, " points locked)");
               }
               continue; // ข้ามไปออเดอร์ถัดไป
            }
         }
         
         // TRAILING STOP: เริ่มทำงานเมื่อกำไรถึง Fibo Level หรือผ่าน Breakeven แล้ว
         if(InpUseTrailingStop)
         {
            double minProfitToTrail = (fiboRange * InpTrailingStopFibo) / _Point;
            
            // ลดเกณฑ์ Trail เป็น 50% ของ Fibo Range หรือ 50 points (เลือกค่าที่น้อยกว่า)
            minProfitToTrail = MathMin(minProfitToTrail, 50);
            
            if(profitPoints >= minProfitToTrail)
            {
               // ขยับ SL ให้เป็น Breakeven - 10 points (กันหน้าทุนแน่นอน)
               double newStopLoss = posOpenPrice - (_Point * 10);
               
               // ถ้ากำไรมากขึ้น ขยับ SL ตามไปที่ 70% ของกำไรสูงสุดปัจจุบัน
               double trailAtProfit = posOpenPrice - (profit * 0.7);
               if(trailAtProfit < newStopLoss)
                  newStopLoss = trailAtProfit;
               
               // ต้องต่ำกว่า SL เดิมอย่างน้อย 3 points หรือ SL = 0
               if(newStopLoss < posSL - (_Point * 3) || posSL == 0)
               {
                  newStopLoss = NormalizeDouble(newStopLoss, _Digits);
                  trade.PositionModify(ticket, newStopLoss, posTP);
                  Print("SELL Trailing Stop: ", newStopLoss, " (Profit Locked)");
               }
            }
         }
      }
   }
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
   
   ObjectCreate(0, prefix + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_XDISTANCE, x - 5);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_YDISTANCE, y - 5);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_XSIZE, 280);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_YSIZE, 160);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_COLOR, clrGold);
   ObjectSetInteger(0, prefix + "BG", OBJPROP_BACK, true);
   
   CreateLabel(prefix + "Title", x, y, "=== EMA50 Fibo EA ===", clrGold, 10);
   y = y + lineHeight + 5;
   
   CreateLabel(prefix + "EMA", x, y, "EMA50: ---", clrWhite, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "FiboH", x, y, "Fibo High: ---", clrLime, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "FiboL", x, y, "Fibo Low: ---", clrRed, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "FiboC", x, y, "Fibo Center: ---", clrYellow, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "Pos", x, y, "Positions: 0", clrCyan, 8);
   y = y + lineHeight;
   
   CreateLabel(prefix + "Trades", x, y, "Trades: 0", clrWhite, 8);
}

//+------------------------------------------------------------------+
//| Create Label                                                     |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize)
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

//+------------------------------------------------------------------+
//| Update Dashboard                                                 |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string prefix = "EMAdash_";
   
   ObjectSetString(0, prefix + "EMA", OBJPROP_TEXT, 
      StringFormat("EMA50: %.5f", emaBuffer[0]));
   
   ObjectSetString(0, prefix + "FiboH", OBJPROP_TEXT, 
      StringFormat("Fibo High: %.5f", fiboHigh));
   
   ObjectSetString(0, prefix + "FiboL", OBJPROP_TEXT, 
      StringFormat("Fibo Low: %.5f", fiboLow));
   
   ObjectSetString(0, prefix + "FiboC", OBJPROP_TEXT, 
      StringFormat("Fibo Center: %.5f", fiboCenter));
   
   int buyPos = 0;
   int sellPos = 0;
   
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
   }
   
   ObjectSetString(0, prefix + "Pos", OBJPROP_TEXT, 
      StringFormat("Positions: %d (B:%d S:%d)", buyPos + sellPos, buyPos, sellPos));
   
   ObjectSetString(0, prefix + "Trades", OBJPROP_TEXT, 
      StringFormat("Trades: %d", totalTrades));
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
   ObjectDelete(0, prefix + "FiboH");
   ObjectDelete(0, prefix + "FiboL");
   ObjectDelete(0, prefix + "FiboC");
   ObjectDelete(0, prefix + "Pos");
   ObjectDelete(0, prefix + "Trades");
}
//+------------------------------------------------------------------+

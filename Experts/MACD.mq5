//+------------------------------------------------------------------+
//|                                                     AiF-MACD.mq5 |
//|                                        Copyright 2024, AIF-CaKe. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, AIF-CaKe."
#property link      "https://www.mql5.com"
#property version   "2.00"

// ประกาศค่าคงที่และนำเข้าไลบรารีที่จำเป็น
#include <Trade\Trade.mqh>

CTrade trade;

// Input Parameters
input double LotSize = 0.1;          // ขนาด Lot
input int TakeProfitPoints = 600;    // Take Profit (points)
input int StopLossPoints = 300;      // Stop Loss (points)
input int TrailingStopPoints = 200;  // Trailing Stop (points)
input int MagicNumber = 123456;      // Magic Number

// EMA Handles
int emaFastHandle;
int emaSlowHandle;
double emaFastBuffer[];
double emaSlowBuffer[];

bool lastCrossWasBuy = false;
bool lastCrossWasSell = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // สร้าง EMA Handles
   emaFastHandle = iMA(Symbol(), PERIOD_CURRENT, 9, 0, MODE_EMA, PRICE_CLOSE);
   emaSlowHandle = iMA(Symbol(), PERIOD_CURRENT, 14, 0, MODE_EMA, PRICE_CLOSE);
   
   if(emaFastHandle == INVALID_HANDLE || emaSlowHandle == INVALID_HANDLE)
   {
      Print("Error creating EMA indicators");
      return(INIT_FAILED);
   }
   
   ArraySetAsSeries(emaFastBuffer, true);
   ArraySetAsSeries(emaSlowBuffer, true);
   
   Print("EA initialized successfully with EMA 9 and EMA 14");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(emaFastHandle != INVALID_HANDLE)
      IndicatorRelease(emaFastHandle);
   if(emaSlowHandle != INVALID_HANDLE)
      IndicatorRelease(emaSlowHandle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // คัดลอกข้อมูล EMA
   if(CopyBuffer(emaFastHandle, 0, 0, 3, emaFastBuffer) < 0)
   {
      Print("Error copying EMA Fast buffer");
      return;
   }
   
   if(CopyBuffer(emaSlowHandle, 0, 0, 3, emaSlowBuffer) < 0)
   {
      Print("Error copying EMA Slow buffer");
      return;
   }
   
   double emaFastCurrent = emaFastBuffer[0];
   double emaSlowCurrent = emaSlowBuffer[0];
   double emaFastPrevious = emaFastBuffer[1];
   double emaSlowPrevious = emaSlowBuffer[1];
   
   double bid = SymbolInfoDouble(Symbol(), SYMBOL_BID);
   double ask = SymbolInfoDouble(Symbol(), SYMBOL_ASK);
   
   // ตรวจสอบการตัดกันของเส้น EMA
   bool crossUp = (emaFastPrevious <= emaSlowPrevious) && (emaFastCurrent > emaSlowCurrent);
   bool crossDown = (emaFastPrevious >= emaSlowPrevious) && (emaFastCurrent < emaSlowCurrent);
   
   // เข้า Buy Order เมื่อ EMA 9 ตัด EMA 14 ขึ้น
   if(crossUp && !lastCrossWasBuy && PositionsTotal() == 0)
   {
      CloseSellPositions();
      
      double sl = ask - (StopLossPoints * _Point);
      double tp = ask + (TakeProfitPoints * _Point);
      
      if(trade.Buy(LotSize, Symbol(), ask, sl, tp, "EMA Cross Buy"))
      {
         Print("Buy order placed at ", ask);
         lastCrossWasBuy = true;
         lastCrossWasSell = false;
      }
      else
      {
         Print("Buy order failed: ", GetLastError());
      }
   }
   
   // เข้า Sell Order เมื่อ EMA 9 ตัด EMA 14 ลง
   if(crossDown && !lastCrossWasSell && PositionsTotal() == 0)
   {
      CloseBuyPositions();
      
      double sl = bid + (StopLossPoints * _Point);
      double tp = bid - (TakeProfitPoints * _Point);
      
      if(trade.Sell(LotSize, Symbol(), bid, sl, tp, "EMA Cross Sell"))
      {
         Print("Sell order placed at ", bid);
         lastCrossWasSell = true;
         lastCrossWasBuy = false;
      }
      else
      {
         Print("Sell order failed: ", GetLastError());
      }
   }
   
   // Trailing Stop
   if(TrailingStopPoints > 0)
   {
      ApplyTrailingStop();
   }
}

//+------------------------------------------------------------------+
//| ฟังก์ชันปิด Buy Positions                                        |
//+------------------------------------------------------------------+
void CloseBuyPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionSelectByTicket(PositionGetTicket(i)))
      {
         if(PositionGetString(POSITION_SYMBOL) == Symbol() && 
            PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         {
            trade.PositionClose(PositionGetTicket(i));
         }
      }
   }
}

//+------------------------------------------------------------------+
//| ฟังก์ชันปิด Sell Positions                                       |
//+------------------------------------------------------------------+
void CloseSellPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionSelectByTicket(PositionGetTicket(i)))
      {
         if(PositionGetString(POSITION_SYMBOL) == Symbol() && 
            PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL)
         {
            trade.PositionClose(PositionGetTicket(i));
         }
      }
   }
}

//+------------------------------------------------------------------+
//| ฟังก์ชัน Trailing Stop                                           |
//+------------------------------------------------------------------+
void ApplyTrailingStop()
{
   double bid = SymbolInfoDouble(Symbol(), SYMBOL_BID);
   double ask = SymbolInfoDouble(Symbol(), SYMBOL_ASK);
   double trailingStopDistance = TrailingStopPoints * _Point;
   
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionSelectByTicket(PositionGetTicket(i)))
      {
         if(PositionGetString(POSITION_SYMBOL) != Symbol())
            continue;
            
         ulong ticket = PositionGetInteger(POSITION_TICKET);
         double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         double currentSL = PositionGetDouble(POSITION_SL);
         double currentTP = PositionGetDouble(POSITION_TP);
         
         if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         {
            double newSL = bid - trailingStopDistance;
            
            if((bid - openPrice) > trailingStopDistance)
            {
               if(currentSL < newSL || currentSL == 0)
               {
                  trade.PositionModify(ticket, newSL, currentTP);
               }
            }
         }
         else if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL)
         {
            double newSL = ask + trailingStopDistance;
            
            if((openPrice - ask) > trailingStopDistance)
            {
               if(currentSL > newSL || currentSL == 0)
               {
                  trade.PositionModify(ticket, newSL, currentTP);
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//|                                         OpenClose_Tracker_EA.mq5 |
//|                                  Copyright 2025, Your Name       |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "EA ที่เทียบราคาเปิด-ปิดใน H1 Timeframe"
#property description "บวก = เปิดออเดอร์ตาม, ลบ = ปิดออเดอร์"

//--- Input Parameters
input group "=== การตั้งค่าทั่วไป ==="
input double   LotSize = 0.01;                    // ขนาดล็อต
input int      MagicNumber = 123456;              // Magic Number
input int      Slippage = 3;                      // Slippage (pips)
input string   TradeComment = "OpenClose_EA";     // คอมเมนต์ออเดอร์

input group "=== การจัดการความเสี่ยง ==="
input bool     UseStopLoss = false;               // ใช้ Stop Loss
input double   StopLoss = 50;                     // Stop Loss (pips) - เปิดใช้งานเมื่อ UseStopLoss = true
input bool     UseTakeProfit = false;             // ใช้ Take Profit
input double   TakeProfit = 100;                  // Take Profit (pips) - เปิดใช้งานเมื่อ UseTakeProfit = true
input bool     UseTrailingStop = false;           // ใช้ Trailing Stop
input double   TrailingStop = 30;                 // Trailing Stop (pips)
input double   TrailingStep = 5;                  // Trailing Step (pips)

input group "=== การตั้งค่า Timeframe ==="
input ENUM_TIMEFRAMES MainTimeframe = PERIOD_H1;  // Timeframe หลัก

input group "=== ตัวเลือกการเทรด ==="
input bool     AllowBuy = true;                   // อนุญาตให้เปิด Buy
input bool     AllowSell = true;                  // อนุญาตให้เปิด Sell
input int      MaxOrdersPerDirection = 1;         // จำนวนออเดอร์สูงสุดต่อทิศทาง

//--- Global Variables
datetime lastBarTime = 0;
double pointValue;
int digits;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- ตั้งค่าพื้นฐาน
   digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   pointValue = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   
   //--- ตรวจสอบ Timeframe
   if(MainTimeframe < PERIOD_H1)
   {
      Print("⚠️ คำเตือน: แนะนำให้ใช้ Timeframe H1 ขึ้นไป");
   }
   
   Print("✅ OpenClose Tracker EA เริ่มทำงาน");
   Print("📊 Symbol: ", _Symbol);
   Print("⏰ Timeframe: ", EnumToString(MainTimeframe));
   Print("💰 Lot Size: ", LotSize);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("❌ OpenClose Tracker EA หยุดทำงาน - ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- ตรวจสอบแท่งเทียนใหม่
   if(!IsNewBar())
      return;
   
   //--- ดึงข้อมูลราคา (แท่งที่ปิดไปแล้ว)
   double open[], close[];
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(close, true);
   
   if(CopyOpen(_Symbol, MainTimeframe, 1, 1, open) <= 0 ||
      CopyClose(_Symbol, MainTimeframe, 1, 1, close) <= 0)
   {
      Print("❌ ไม่สามารถดึงข้อมูลราคาได้");
      return;
   }
   
   double barOpen = open[0];
   double barClose = close[0];
   double barDiff = barClose - barOpen;
   
   //--- วิเคราะห์และตัดสินใจ
   if(barDiff > 0)
   {
      //--- แท่งเทียนบวก (เขียว) - สัญญาณ Buy
      Print("🟢 แท่งเทียนบวก: Open=", barOpen, " Close=", barClose, " Diff=+", barDiff);
      ManageBullishSignal();
   }
   else if(barDiff < 0)
   {
      //--- แท่งเทียนลบ (แดง) - สัญญาณ Sell
      Print("🔴 แท่งเทียนลบ: Open=", barOpen, " Close=", barClose, " Diff=", barDiff);
      ManageBearishSignal();
   }
   else
   {
      //--- แท่งเทียน Doji (เปิด=ปิด) - ไม่ทำอะไร
      Print("⚪ แท่งเทียน Doji: Open=Close=", barOpen);
   }
   
   //--- จัดการ Trailing Stop
   if(UseTrailingStop)
      ManageTrailingStop();
}

//+------------------------------------------------------------------+
//| ตรวจสอบแท่งเทียนใหม่                                              |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime currentBarTime = iTime(_Symbol, MainTimeframe, 0);
   
   if(currentBarTime != lastBarTime)
   {
      lastBarTime = currentBarTime;
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| จัดการสัญญาณขาขึ้น (แท่งเทียนบวก)                                 |
//+------------------------------------------------------------------+
void ManageBullishSignal()
{
   //--- นับจำนวนออเดอร์ที่เปิดอยู่
   int buyOrders = CountOrders(ORDER_TYPE_BUY);
   int sellOrders = CountOrders(ORDER_TYPE_SELL);
   
   //--- ถ้ามี Sell อยู่ → ปิด Sell และเปิด Buy
   if(sellOrders > 0)
   {
      CloseOrdersByType(ORDER_TYPE_SELL);
      Print("🔄 ปิด Sell ออเดอร์ทั้งหมดเนื่องจากสัญญาณกลับเป็นบวก");
      
      //--- เปิด Buy ทันทีหลังปิด Sell
      if(AllowBuy)
      {
         OpenOrder(ORDER_TYPE_BUY);
      }
   }
   //--- ถ้ายังไม่มี Buy → เปิด Buy
   else if(buyOrders < MaxOrdersPerDirection && AllowBuy)
   {
      OpenOrder(ORDER_TYPE_BUY);
   }
}

//+------------------------------------------------------------------+
//| จัดการสัญญาณขาลง (แท่งเทียนลบ)                                    |
//+------------------------------------------------------------------+
void ManageBearishSignal()
{
   //--- นับจำนวนออเดอร์ที่เปิดอยู่
   int buyOrders = CountOrders(ORDER_TYPE_BUY);
   int sellOrders = CountOrders(ORDER_TYPE_SELL);
   
   //--- ถ้ามี Buy อยู่ → ปิด Buy และเปิด Sell
   if(buyOrders > 0)
   {
      CloseOrdersByType(ORDER_TYPE_BUY);
      Print("🔄 ปิด Buy ออเดอร์ทั้งหมดเนื่องจากสัญญาณกลับเป็นลบ");
      
      //--- เปิด Sell ทันทีหลังปิด Buy
      if(AllowSell)
      {
         OpenOrder(ORDER_TYPE_SELL);
      }
   }
   //--- ถ้ายังไม่มี Sell → เปิด Sell
   else if(sellOrders < MaxOrdersPerDirection && AllowSell)
   {
      OpenOrder(ORDER_TYPE_SELL);
   }
}

//+------------------------------------------------------------------+
//| เปิดออเดอร์                                                        |
//+------------------------------------------------------------------+
bool OpenOrder(ENUM_ORDER_TYPE orderType)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   double price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = CalculateSL(orderType, price);
   double tp = CalculateTP(orderType, price);
   
   //--- เตรียมคำสั่งเทรด
   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = LotSize;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = Slippage;
   request.magic = MagicNumber;
   request.comment = TradeComment;
   request.type_filling = ORDER_FILLING_FOK;
   
   //--- ส่งคำสั่ง
   if(!OrderSend(request, result))
   {
      Print("❌ เปิดออเดอร์ไม่สำเร็จ: ", GetLastError());
      return false;
   }
   
   if(result.retcode == TRADE_RETCODE_DONE)
   {
      string orderTypeStr = (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL";
      Print("✅ เปิด ", orderTypeStr, " สำเร็จ #", result.order, 
            " | Price: ", price, " | SL: ", sl, " | TP: ", tp);
      return true;
   }
   else
   {
      Print("⚠️ เปิดออเดอร์ไม่สำเร็จ RetCode: ", result.retcode, " - ", result.comment);
      return false;
   }
}

//+------------------------------------------------------------------+
//| ปิดออเดอร์                                                        |
//+------------------------------------------------------------------+
bool ClosePosition(ulong ticket)
{
   if(!PositionSelectByTicket(ticket))
      return false;
   
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = PositionGetString(POSITION_SYMBOL);
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.deviation = Slippage;
   request.magic = MagicNumber;
   
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   request.type = (posType == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   request.price = (posType == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   if(!OrderSend(request, result))
   {
      Print("❌ ปิดออเดอร์ไม่สำเร็จ #", ticket, ": ", GetLastError());
      return false;
   }
   
   if(result.retcode == TRADE_RETCODE_DONE)
   {
      Print("✅ ปิดออเดอร์สำเร็จ #", ticket);
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| นับจำนวนออเดอร์ตามประเภท                                          |
//+------------------------------------------------------------------+
int CountOrders(ENUM_ORDER_TYPE orderType)
{
   int count = 0;
   int total = PositionsTotal();
   
   for(int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0)
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
            PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         {
            ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            if((orderType == ORDER_TYPE_BUY && posType == POSITION_TYPE_BUY) ||
               (orderType == ORDER_TYPE_SELL && posType == POSITION_TYPE_SELL))
            {
               count++;
            }
         }
      }
   }
   
   return count;
}

//+------------------------------------------------------------------+
//| ปิดออเดอร์ตามประเภท                                              |
//+------------------------------------------------------------------+
void CloseOrdersByType(ENUM_ORDER_TYPE orderType)
{
   int total = PositionsTotal();
   
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0)
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
            PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         {
            ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            if((orderType == ORDER_TYPE_BUY && posType == POSITION_TYPE_BUY) ||
               (orderType == ORDER_TYPE_SELL && posType == POSITION_TYPE_SELL))
            {
               ClosePosition(ticket);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| คำนวณ Stop Loss                                                   |
//+------------------------------------------------------------------+
double CalculateSL(ENUM_ORDER_TYPE orderType, double price)
{
   if(!UseStopLoss || StopLoss <= 0)
      return 0;
   
   double sl;
   double slDistance = StopLoss * pointValue * 10;
   
   if(orderType == ORDER_TYPE_BUY)
      sl = price - slDistance;
   else
      sl = price + slDistance;
   
   return NormalizeDouble(sl, digits);
}

//+------------------------------------------------------------------+
//| คำนวณ Take Profit                                                 |
//+------------------------------------------------------------------+
double CalculateTP(ENUM_ORDER_TYPE orderType, double price)
{
   if(!UseTakeProfit || TakeProfit <= 0)
      return 0;
   
   double tp;
   double tpDistance = TakeProfit * pointValue * 10;
   
   if(orderType == ORDER_TYPE_BUY)
      tp = price + tpDistance;
   else
      tp = price - tpDistance;
   
   return NormalizeDouble(tp, digits);
}

//+------------------------------------------------------------------+
//| จัดการ Trailing Stop                                             |
//+------------------------------------------------------------------+
void ManageTrailingStop()
{
   if(!UseTrailingStop || TrailingStop <= 0)
      return;
   
   int total = PositionsTotal();
   
   for(int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0)
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
            PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         {
            double posOpenPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            double posSL = PositionGetDouble(POSITION_SL);
            ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            
            double currentPrice = (posType == POSITION_TYPE_BUY) ? 
                                 SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                                 SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            
            double trailDistance = TrailingStop * pointValue * 10;
            double trailStepDistance = TrailingStep * pointValue * 10;
            double newSL = 0;
            
            if(posType == POSITION_TYPE_BUY)
            {
               newSL = currentPrice - trailDistance;
               if(newSL > posSL + trailStepDistance && newSL > posOpenPrice)
               {
                  ModifyPosition(ticket, newSL, PositionGetDouble(POSITION_TP));
               }
            }
            else // SELL
            {
               newSL = currentPrice + trailDistance;
               if((posSL == 0 || newSL < posSL - trailStepDistance) && newSL < posOpenPrice)
               {
                  ModifyPosition(ticket, newSL, PositionGetDouble(POSITION_TP));
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| แก้ไขออเดอร์                                                      |
//+------------------------------------------------------------------+
bool ModifyPosition(ulong ticket, double sl, double tp)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_SLTP;
   request.position = ticket;
   request.symbol = PositionGetString(POSITION_SYMBOL);
   request.sl = NormalizeDouble(sl, digits);
   request.tp = NormalizeDouble(tp, digits);
   
   if(!OrderSend(request, result))
   {
      Print("❌ แก้ไขออเดอร์ไม่สำเร็จ #", ticket);
      return false;
   }
   
   if(result.retcode == TRADE_RETCODE_DONE)
   {
      Print("✅ แก้ไข SL สำเร็จ #", ticket, " New SL: ", sl);
      return true;
   }
   
   return false;
}
//+------------------------------------------------------------------+

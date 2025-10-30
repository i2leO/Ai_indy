//+------------------------------------------------------------------+
//|                                                FractalBreakBE.mq5 |
//|                                     ©2025, Dev CNXs / ChatGPT     |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev CNXs / ChatGPT"
#property version   "1.00"

#include <Trade/Trade.mqh>
CTrade trade;

// ====== Inputs ======
input double   Lots                = 0.10;      // ขนาดลอตคงที่ (ถ้าใช้คงที่)
input bool     UseRiskPercent      = false;     // ใช้ %Risk ต่อออเดอร์แทนลอตคงที่
input double   RiskPercent         = 1.0;       // %Risk ต่อออเดอร์ (Balance)

input int      FractalShift        = 2;         // ค่า shift ของ iFractals (ปกติ 2)
input int      LookbackBars        = 200;       // มองย้อนสูงสุดเพื่อหา fractal ล่าสุด

input int      SLBufferPoints      = 30;        // กันชนเพิ่มให้ SL จาก fractal ฝั่งตรงข้าม

// --- TP Options ---
input bool     UseRiskReward       = true;      // true=คำนวณ TP จาก RR, false=ใช้จำนวนพอยน์ต์คงที่
input double   RiskReward          = 1.5;       // RR ถ้า UseRiskReward=true
input int      TakeProfitPoints    = 400;       // TP คงที่ (พอยน์ต์) ถ้า UseRiskReward=false

// --- Breakeven / Trailing ---
input int      BETriggerPoints     = 200;       // กำไรลอยถึงเท่านี้แล้วเลื่อนไปกันหน้าทุน
input int      BEOffsetPoints      = 10;        // กันชนหลังกันหน้าทุน (SL = ราคาเปิด +/− Offset)
input int      TrailStartPoints    = 300;       // เริ่ม Trailing เมื่อกำไรลอยเกินค่านี้
input int      TrailStepPoints     = 100;       // ระยะเลื่อน SL แต่ละครั้ง

// --- Misc ---
input long     Magic               = 246810;    // Magic number
input bool     OneOrderPerSymbol   = true;      // จำกัดเปิดทีละฝั่งเดียว
input ENUM_TIMEFRAMES SignalTF     = PERIOD_CURRENT;

// ====== Globals ======
datetime       g_last_bar_time = 0;
MqlTick        g_tick;
int            g_fractal_handle = INVALID_HANDLE;  // Global handle for fractals
datetime       g_last_signal_time = 0;           // Prevent multiple signals on same bar

//--- handle safe normalize
double NormalizeToTick(double price)
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return MathRound(price/tick)*tick;
}

double PointsToPrice(int pts){ return pts * _Point; }

//=== Find latest Up/Down Fractal price within Lookback ===
bool GetLatestFractals(double &upFrac, double &dnFrac)
{
   upFrac = 0.0; dnFrac = 0.0;
   int bars = iBars(_Symbol, SignalTF);
   if(bars < FractalShift+5) return false;

   // Use global handle
   if(g_fractal_handle == INVALID_HANDLE)
   {
      g_fractal_handle = iFractals(_Symbol, SignalTF);
      if(g_fractal_handle == INVALID_HANDLE) return false;
   }
   
   double upper_buffer[], lower_buffer[];
   ArraySetAsSeries(upper_buffer, true);
   ArraySetAsSeries(lower_buffer, true);
   
   int copy_bars = MathMin(bars-1, LookbackBars);
   if(CopyBuffer(g_fractal_handle, 0, 0, copy_bars, upper_buffer) < 0) return false;
   if(CopyBuffer(g_fractal_handle, 1, 0, copy_bars, lower_buffer) < 0) return false;

   // Find latest fractals
   for(int i=FractalShift; i<copy_bars; i++)
   {
      if(upper_buffer[i] != 0.0 && upper_buffer[i] != EMPTY_VALUE && upFrac == 0.0) 
         upFrac = upper_buffer[i];

      if(lower_buffer[i] != 0.0 && lower_buffer[i] != EMPTY_VALUE && dnFrac == 0.0) 
         dnFrac = lower_buffer[i];

      if(upFrac != 0.0 && dnFrac != 0.0) break;
   }
   
   return (upFrac > 0.0 && dnFrac > 0.0);
}

//=== Position / Orders helpers ===
bool HasOpenPosition(int &dir /*1 buy, -1 sell*/)
{
   dir = 0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      string sym = PositionGetSymbol(i);
      if(sym!=_Symbol) continue;
      if(!PositionSelect(sym)) continue;
      if((long)PositionGetInteger(POSITION_MAGIC)!=Magic) continue;

      long type = PositionGetInteger(POSITION_TYPE);
      dir = (type==POSITION_TYPE_BUY)? 1 : -1;
      return true;
   }
   return false;
}

void CancelAllPendings()
{
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket <= 0) continue;
      if(!OrderSelect(ticket)) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=Magic) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;

      ENUM_ORDER_TYPE t = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(t==ORDER_TYPE_BUY_STOP || t==ORDER_TYPE_SELL_STOP)
      {
         trade.OrderDelete(ticket);
      }
   }
}

int CountPendings()
{
   int c=0;
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket <= 0) continue;
      if(!OrderSelect(ticket)) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=Magic) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;

      ENUM_ORDER_TYPE t = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(t==ORDER_TYPE_BUY_STOP || t==ORDER_TYPE_SELL_STOP) c++;
   }
   return c;
}

double PipValueForSL(double sl_price, double entry_price, double lots)
{
   double sl_distance = MathAbs(entry_price - sl_price);
   double tick_value  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tick_size   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double ticks       = sl_distance / tick_size;
   return ticks * tick_value * (lots / SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));
}

double CalcLotsByRisk(double entry, double sl, double risk_percent)
{
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double risk_money = balance * risk_percent / 100.0;
   // rough convert using tick
   double tick_size   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tick_value  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double sl_dist     = MathMax(MathAbs(entry - sl), tick_size);
   double ticks       = sl_dist / tick_size;
   double value_per_lot = ticks * tick_value;
   if(value_per_lot<=0) return Lots;

   double lot = risk_money / value_per_lot;
   // fit to step/min/max
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step > 0)
      lot = MathFloor(lot/step)*step;
   lot = MathMax(vmin, MathMin(lot, vmax));
   return lot;
}

//=== Check for Fractal Signal and Enter Market Order ===
void CheckFractalSignal()
{
   // Prevent multiple signals on same bar
   datetime current_bar = iTime(_Symbol, SignalTF, 0);
   if(current_bar == g_last_signal_time) return;
   
   double upFrac, dnFrac;
   if(!GetLatestFractals(upFrac, dnFrac)) 
   {
      Print("Cannot get fractals - upFrac: ", upFrac, " dnFrac: ", dnFrac);
      return;
   }

   double ask = g_tick.ask;
   double bid = g_tick.bid;
   
   Print("Checking signals - Ask: ", ask, " Bid: ", bid, " UpFrac: ", upFrac, " DnFrac: ", dnFrac);

   // Check for BUY signal: price breaks above upper fractal
   if(ask > upFrac)
   {
      // SL below lower fractal
      double slBuy = NormalizeToTick(dnFrac - PointsToPrice(SLBufferPoints));
      
      // Validate SL distance
      double slDistance = (ask - slBuy) / _Point;
      if(slDistance < 10) // Minimum 10 points SL
      {
         Print("SL too close for BUY - Distance: ", (int)slDistance, " points");
         return;
      }
      
      // Calculate lot size
      double lotBuy = UseRiskPercent ? CalcLotsByRisk(ask, slBuy, RiskPercent) : Lots;
      
      // Calculate TP
      double tpBuy;
      if(UseRiskReward)
      {
         double riskBuy = MathAbs(ask - slBuy);
         tpBuy = NormalizeToTick(ask + riskBuy * RiskReward);
      }
      else
      {
         tpBuy = NormalizeToTick(ask + PointsToPrice(TakeProfitPoints));
      }
      
      // Enter BUY market order
      trade.SetExpertMagicNumber(Magic);
      if(trade.Buy(lotBuy, _Symbol, ask, slBuy, tpBuy, "FractalBuy"))
      {
         Print("BUY Order placed - Entry: ", ask, " SL: ", slBuy, " TP: ", tpBuy, " Lot: ", lotBuy);
         g_last_signal_time = current_bar;
      }
      else
      {
         Print("BUY Order failed - Error: ", trade.ResultRetcode());
      }
      return;
   }
   
   // Check for SELL signal: price breaks below lower fractal  
   if(bid < dnFrac)
   {
      // SL above upper fractal
      double slSell = NormalizeToTick(upFrac + PointsToPrice(SLBufferPoints));
      
      // Validate SL distance
      double slDistance = (slSell - bid) / _Point;
      if(slDistance < 10) // Minimum 10 points SL
      {
         Print("SL too close for SELL - Distance: ", (int)slDistance, " points");
         return;
      }
      
      // Calculate lot size
      double lotSell = UseRiskPercent ? CalcLotsByRisk(bid, slSell, RiskPercent) : Lots;
      
      // Calculate TP
      double tpSell;
      if(UseRiskReward)
      {
         double riskSell = MathAbs(slSell - bid);
         tpSell = NormalizeToTick(bid - riskSell * RiskReward);
      }
      else
      {
         tpSell = NormalizeToTick(bid - PointsToPrice(TakeProfitPoints));
      }
      
      // Enter SELL market order
      trade.SetExpertMagicNumber(Magic);
      if(trade.Sell(lotSell, _Symbol, bid, slSell, tpSell, "FractalSell"))
      {
         Print("SELL Order placed - Entry: ", bid, " SL: ", slSell, " TP: ", tpSell, " Lot: ", lotSell);
         g_last_signal_time = current_bar;
      }
      else
      {
         Print("SELL Order failed - Error: ", trade.ResultRetcode());
      }
      return;
   }
}

//=== Breakeven & Trailing handler for open position ===
void UpdateStops()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC)!=Magic) return;

   long  type      = PositionGetInteger(POSITION_TYPE);
   double priceOp  = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl       = PositionGetDouble(POSITION_SL);
   double tp       = PositionGetDouble(POSITION_TP);
   ulong ticket    = PositionGetInteger(POSITION_TICKET);
   double curPrice = (type==POSITION_TYPE_BUY)? g_tick.bid : g_tick.ask;

   double profit_points = (type==POSITION_TYPE_BUY)?
      (curPrice - priceOp)/_Point : (priceOp - curPrice)/_Point;

   bool modified = false;
   double new_sl = sl;

   // 1) Breakeven
   if(profit_points >= BETriggerPoints && !modified)
   {
      double be_sl = (type==POSITION_TYPE_BUY)?
         NormalizeToTick(priceOp + PointsToPrice(BEOffsetPoints)) :
         NormalizeToTick(priceOp - PointsToPrice(BEOffsetPoints));

      bool needBE = false;
      if(type==POSITION_TYPE_BUY && (sl == 0.0 || sl < be_sl)) needBE = true;
      if(type==POSITION_TYPE_SELL && (sl == 0.0 || sl > be_sl)) needBE = true;
      
      if(needBE)
      {
         new_sl = be_sl;
         modified = true;
         Print("Breakeven triggered: Setting SL to ", new_sl);
      }
   }

   // 2) Trailing Stop
   if(profit_points >= TrailStartPoints)
   {
      double trail_sl = 0.0;
      bool needTrail = false;
      
      if(type==POSITION_TYPE_BUY)
      {
         // For BUY: trail SL up following price
         trail_sl = NormalizeToTick(curPrice - PointsToPrice(TrailStepPoints));
         if(sl == 0.0 || trail_sl > sl) 
         {
            needTrail = true;
            new_sl = trail_sl;
         }
      }
      else // SELL
      {
         // For SELL: trail SL down following price  
         trail_sl = NormalizeToTick(curPrice + PointsToPrice(TrailStepPoints));
         if(sl == 0.0 || trail_sl < sl)
         {
            needTrail = true;
            new_sl = trail_sl;
         }
      }
      
      if(needTrail)
      {
         modified = true;
         Print("Trailing stop triggered: Setting SL to ", new_sl, " (Profit: ", (int)profit_points, " points)");
      }
   }

   // Apply modification if needed
   if(modified && new_sl != sl)
   {
      if(trade.PositionModify(ticket, new_sl, tp))
      {
         Print("Stop Loss successfully modified to: ", new_sl);
      }
      else
      {
         Print("Failed to modify Stop Loss. Error: ", trade.ResultRetcode());
      }
   }
}

//=== OnInit / OnTick ===
int OnInit()
{
   SymbolInfoTick(_Symbol, g_tick);
   g_last_bar_time = iTime(_Symbol, SignalTF, 0);
   g_last_signal_time = 0;
   
   // Initialize fractal handle
   g_fractal_handle = iFractals(_Symbol, SignalTF);
   if(g_fractal_handle == INVALID_HANDLE)
   {
      Print("Failed to create Fractal indicator handle");
      return(INIT_FAILED);
   }
   
   Print("EA Initialized - Magic: ", Magic);
   Print("Settings - Lots: ", Lots, " UseRisk: ", UseRiskPercent, " Risk%: ", RiskPercent);
   Print("Fractal - Shift: ", FractalShift, " Lookback: ", LookbackBars, " SL Buffer: ", SLBufferPoints);
   Print("TP - UseRR: ", UseRiskReward, " RR: ", RiskReward, " TP Points: ", TakeProfitPoints);
   Print("BE/Trail - BE Trigger: ", BETriggerPoints, " Trail Start: ", TrailStartPoints, " Trail Step: ", TrailStepPoints);
   
   return(INIT_SUCCEEDED);
}

void OnTick()
{
   if(!SymbolInfoTick(_Symbol, g_tick)) return;

   int dir;
   bool hasPos = HasOpenPosition(dir);

   // Handle SL moves for current position - CALL ON EVERY TICK for trailing
   if(hasPos) 
   {
      UpdateStops();
   }

   // Check for fractal signals only when no position (every tick for immediate entry)
   if(!hasPos)
   {
      CheckFractalSignal();
   }

   // Clean up any remaining pending orders if we have position
   if(hasPos && CountPendings()>0) CancelAllPendings();
}

void OnDeinit(const int reason)
{
   if(g_fractal_handle != INVALID_HANDLE)
      IndicatorRelease(g_fractal_handle);
   Print("EA deinitialized");
}
//+------------------------------------------------------------------+

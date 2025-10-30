//+------------------------------------------------------------------+
//|                                                  Mutan_Ai_EA.mq5 |
//|                           Trading EA based on Mutan_AI Indicator |
//|                                        ©2025, Dev CNXs / ChatGPT |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev CNXs / ChatGPT"
#property version   "1.00"

#include <Trade/Trade.mqh>
CTrade trade;

// ====== Inputs ======
input double   Lots                = 0.10;      // ขนาดลอตคงที่
input bool     UseRiskPercent      = false;     // ใช้ %Risk แทนลอตคงที่
input double   RiskPercent         = 1.0;       // %Risk ต่อออเดอร์

// Indicator Parameters
input int      Sensitivity         = 4;         // SuperTrend sensitivity
input int      RSILength           = 14;        // RSI Length
input int      ATRLength           = 14;        // ATR Length for TP/SL

// Risk Management
input bool     UseRiskReward       = true;      // ใช้ Risk-Reward ratio
input double   RiskReward          = 1.5;       // Risk-Reward ratio
input int      TakeProfitPoints    = 400;       // TP คงที่ (พอยน์ต์)
input int      StopLossPoints      = 200;       // SL คงที่ (พอยน์ต์)

// Breakeven & Trailing
input int      BETriggerPoints     = 200;       // เริ่ม Breakeven
input int      BEOffsetPoints      = 10;        // กันชน BE
input int      TrailStartPoints    = 300;       // เริ่ม Trailing
input int      TrailStepPoints     = 100;       // ระยะ Trailing

// Misc
input long     Magic               = 123456;    // Magic number
input bool     OneOrderPerSymbol   = true;      // จำกัดเปิดทีละออเดอร์
input ENUM_TIMEFRAMES SignalTF     = PERIOD_CURRENT;

// ====== Global Variables ======
int CustomIndicatorHandle = INVALID_HANDLE;
int ATR_Handle = INVALID_HANDLE;
datetime LastSignalTime = 0;
MqlTick g_tick;

// Buffer arrays for custom indicator
double SuperTrendBuffer[];
double BuySignalBuffer[];
double SellSignalBuffer[];
double SMAFastBuffer[];
double SMAMediumBuffer[];
double SMASlowBuffer[];

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // Initialize custom indicator handle
    CustomIndicatorHandle = iCustom(_Symbol, SignalTF, "Indicators\\Mutan_Ai_Indicator.ex5",
                                   Sensitivity, true, false, 1, ATRLength, RSILength);
    
    if(CustomIndicatorHandle == INVALID_HANDLE)
    {
        Print("Failed to create custom indicator handle");
        return(INIT_FAILED);
    }
    
    // Initialize ATR handle
    ATR_Handle = iATR(_Symbol, SignalTF, ATRLength);
    if(ATR_Handle == INVALID_HANDLE)
    {
        Print("Failed to create ATR handle");
        return(INIT_FAILED);
    }
    
    // Set arrays as series
    ArraySetAsSeries(SuperTrendBuffer, true);
    ArraySetAsSeries(BuySignalBuffer, true);
    ArraySetAsSeries(SellSignalBuffer, true);
    ArraySetAsSeries(SMAFastBuffer, true);
    ArraySetAsSeries(SMAMediumBuffer, true);
    ArraySetAsSeries(SMASlowBuffer, true);
    
    trade.SetExpertMagicNumber(Magic);
    
    Print("Mutan_AI EA Initialized - Magic: ", Magic);
    Print("Settings - Lots: ", Lots, " UseRisk: ", UseRiskPercent, " Risk%: ", RiskPercent);
    Print("Indicator - Sensitivity: ", Sensitivity, " RSI: ", RSILength, " ATR: ", ATRLength);
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(CustomIndicatorHandle != INVALID_HANDLE)
        IndicatorRelease(CustomIndicatorHandle);
    if(ATR_Handle != INVALID_HANDLE)
        IndicatorRelease(ATR_Handle);
    Print("Mutan_AI EA deinitialized");
}

//+------------------------------------------------------------------+
//| Position management functions                                     |
//+------------------------------------------------------------------+
bool HasOpenPosition(int &direction)
{
    direction = 0;
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        string symbol = PositionGetSymbol(i);
        if(symbol != _Symbol) continue;
        if(!PositionSelect(symbol)) continue;
        if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
        
        long type = PositionGetInteger(POSITION_TYPE);
        direction = (type == POSITION_TYPE_BUY) ? 1 : -1;
        return true;
    }
    return false;
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk percentage                      |
//+------------------------------------------------------------------+
double CalcLotsByRisk(double entry_price, double sl_price, double risk_percent)
{
    double balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double risk_money = balance * risk_percent / 100.0;
    
    double tick_size = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    double tick_value = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    double sl_distance = MathMax(MathAbs(entry_price - sl_price), tick_size);
    
    double ticks = sl_distance / tick_size;
    double value_per_lot = ticks * tick_value;
    
    if(value_per_lot <= 0) return Lots;
    
    double lot = risk_money / value_per_lot;
    
    // Normalize to symbol's lot step
    double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    double min_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double max_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    
    if(step > 0)
        lot = MathFloor(lot / step) * step;
    
    lot = MathMax(min_lot, MathMin(lot, max_lot));
    return lot;
}

//+------------------------------------------------------------------+
//| Normalize price to tick size                                     |
//+------------------------------------------------------------------+
double NormalizeToTick(double price)
{
    double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    return MathRound(price / tick) * tick;
}

//+------------------------------------------------------------------+
//| Check for trading signals                                         |
//+------------------------------------------------------------------+
void CheckSignals()
{
    // Get current bar time to avoid multiple signals
    datetime current_time = iTime(_Symbol, SignalTF, 0);
    if(current_time == LastSignalTime) return;
    
    // Copy indicator buffers
    if(CopyBuffer(CustomIndicatorHandle, 0, 0, 3, SuperTrendBuffer) <= 0) return;
    if(CopyBuffer(CustomIndicatorHandle, 1, 0, 3, BuySignalBuffer) <= 0) return;
    if(CopyBuffer(CustomIndicatorHandle, 2, 0, 3, SellSignalBuffer) <= 0) return;
    if(CopyBuffer(CustomIndicatorHandle, 3, 0, 3, SMAFastBuffer) <= 0) return;
    if(CopyBuffer(CustomIndicatorHandle, 4, 0, 3, SMAMediumBuffer) <= 0) return;
    if(CopyBuffer(CustomIndicatorHandle, 5, 0, 3, SMASlowBuffer) <= 0) return;
    
    // Get current prices
    double ask = g_tick.ask;
    double bid = g_tick.bid;
    
    // Check for Buy signal
    if(BuySignalBuffer[0] != EMPTY_VALUE && BuySignalBuffer[0] != 0.0)
    {
        // Calculate SL and TP
        double sl_buy, tp_buy;
        
        if(UseRiskReward)
        {
            // Use ATR-based SL/TP
            double atr_buffer[];
            ArraySetAsSeries(atr_buffer, true);
            if(CopyBuffer(ATR_Handle, 0, 0, 1, atr_buffer) > 0)
            {
                sl_buy = NormalizeToTick(ask - atr_buffer[0] * 1.5);
                tp_buy = NormalizeToTick(ask + (ask - sl_buy) * RiskReward);
            }
            else
            {
                sl_buy = NormalizeToTick(ask - StopLossPoints * _Point);
                tp_buy = NormalizeToTick(ask + TakeProfitPoints * _Point);
            }
        }
        else
        {
            sl_buy = NormalizeToTick(ask - StopLossPoints * _Point);
            tp_buy = NormalizeToTick(ask + TakeProfitPoints * _Point);
        }
        
        // Calculate lot size
        double lot_buy = UseRiskPercent ? CalcLotsByRisk(ask, sl_buy, RiskPercent) : Lots;
        
        // Place Buy order
        if(trade.Buy(lot_buy, _Symbol, ask, sl_buy, tp_buy, "Mutan_AI_Buy"))
        {
            Print("BUY Order placed - Entry: ", ask, " SL: ", sl_buy, " TP: ", tp_buy, " Lot: ", lot_buy);
            LastSignalTime = current_time;
        }
        else
        {
            Print("BUY Order failed - Error: ", trade.ResultRetcode());
        }
    }
    
    // Check for Sell signal
    if(SellSignalBuffer[0] != EMPTY_VALUE && SellSignalBuffer[0] != 0.0)
    {
        // Calculate SL and TP
        double sl_sell, tp_sell;
        
        if(UseRiskReward)
        {
            // Use ATR-based SL/TP
            double atr_buffer[];
            ArraySetAsSeries(atr_buffer, true);
            if(CopyBuffer(ATR_Handle, 0, 0, 1, atr_buffer) > 0)
            {
                sl_sell = NormalizeToTick(bid + atr_buffer[0] * 1.5);
                tp_sell = NormalizeToTick(bid - (sl_sell - bid) * RiskReward);
            }
            else
            {
                sl_sell = NormalizeToTick(bid + StopLossPoints * _Point);
                tp_sell = NormalizeToTick(bid - TakeProfitPoints * _Point);
            }
        }
        else
        {
            sl_sell = NormalizeToTick(bid + StopLossPoints * _Point);
            tp_sell = NormalizeToTick(bid - TakeProfitPoints * _Point);
        }
        
        // Calculate lot size
        double lot_sell = UseRiskPercent ? CalcLotsByRisk(bid, sl_sell, RiskPercent) : Lots;
        
        // Place Sell order
        if(trade.Sell(lot_sell, _Symbol, bid, sl_sell, tp_sell, "Mutan_AI_Sell"))
        {
            Print("SELL Order placed - Entry: ", bid, " SL: ", sl_sell, " TP: ", tp_sell, " Lot: ", lot_sell);
            LastSignalTime = current_time;
        }
        else
        {
            Print("SELL Order failed - Error: ", trade.ResultRetcode());
        }
    }
}

//+------------------------------------------------------------------+
//| Update Stop Loss (Breakeven & Trailing)                          |
//+------------------------------------------------------------------+
void UpdateStops()
{
    if(!PositionSelect(_Symbol)) return;
    if(PositionGetInteger(POSITION_MAGIC) != Magic) return;
    
    long type = PositionGetInteger(POSITION_TYPE);
    double price_open = PositionGetDouble(POSITION_PRICE_OPEN);
    double sl = PositionGetDouble(POSITION_SL);
    double tp = PositionGetDouble(POSITION_TP);
    ulong ticket = PositionGetInteger(POSITION_TICKET);
    
    double current_price = (type == POSITION_TYPE_BUY) ? g_tick.bid : g_tick.ask;
    double profit_points = (type == POSITION_TYPE_BUY) ? 
                          (current_price - price_open) / _Point : 
                          (price_open - current_price) / _Point;
    
    bool modified = false;
    double new_sl = sl;
    
    // Breakeven logic
    if(profit_points >= BETriggerPoints && !modified)
    {
        double be_sl = (type == POSITION_TYPE_BUY) ?
                      NormalizeToTick(price_open + BEOffsetPoints * _Point) :
                      NormalizeToTick(price_open - BEOffsetPoints * _Point);
        
        bool needBE = false;
        if(type == POSITION_TYPE_BUY && (sl == 0.0 || sl < be_sl)) needBE = true;
        if(type == POSITION_TYPE_SELL && (sl == 0.0 || sl > be_sl)) needBE = true;
        
        if(needBE)
        {
            new_sl = be_sl;
            modified = true;
            Print("Breakeven triggered: Setting SL to ", new_sl);
        }
    }
    
    // Trailing stop logic
    if(profit_points >= TrailStartPoints)
    {
        double trail_sl = 0.0;
        bool needTrail = false;
        
        if(type == POSITION_TYPE_BUY)
        {
            trail_sl = NormalizeToTick(current_price - TrailStepPoints * _Point);
            if(sl == 0.0 || trail_sl > sl)
            {
                needTrail = true;
                new_sl = trail_sl;
            }
        }
        else // SELL
        {
            trail_sl = NormalizeToTick(current_price + TrailStepPoints * _Point);
            if(sl == 0.0 || trail_sl < sl)
            {
                needTrail = true;
                new_sl = trail_sl;
            }
        }
        
        if(needTrail)
        {
            modified = true;
            Print("Trailing stop triggered: Setting SL to ", new_sl);
        }
    }
    
    // Apply modification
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

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!SymbolInfoTick(_Symbol, g_tick)) return;
    
    int direction;
    bool hasPosition = HasOpenPosition(direction);
    
    // Update stops for existing position
    if(hasPosition)
    {
        UpdateStops();
    }
    
    // Check for new signals only if no position (or allow multiple if OneOrderPerSymbol = false)
    if(!hasPosition || !OneOrderPerSymbol)
    {
        CheckSignals();
    }
}
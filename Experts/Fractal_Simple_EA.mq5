//+------------------------------------------------------------------+
//|                                          Fractal_Simple_EA.mq5 |
//|                                  Copyright 2025, Your Company Ltd |
//|                                               https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Your Company Ltd"
#property link      "https://www.mql5.com"
#property version   "3.00"
#property strict

//--- Input parameters
input double   LotSize = 0.01;        // Lot size
input int      MagicNumber = 345678;  // Magic number
input string   TradeComment = "Fractal Simple EA"; // Trade comment

// Profit and Risk Management
input double   TakeProfitPips = 30;   // Take profit in pips
input double   StopLossPips = 0;      // Stop loss in pips (0 = no SL)
input double   TrailStartPips = 20;   // Start trailing when profit reaches this pips
input double   TrailStepPips = 10;    // Trailing stop step in pips

// Fractal Settings
input int      FractalPeriod = 5;     // Fractal period (bars to look back)
input bool     UseOnlyNewFractals = true; // Trade only new fractal signals
input int      MinBarsSinceLastTrade = 3; // Minimum bars between trades

// Advanced Settings
input bool     UseBreakEvenMode = true;  // Move to breakeven when in profit
input double   BreakEvenPips = 15;       // Pips profit to move to breakeven
input bool     UsePartialClose = false; // Close part of position when profitable
input double   PartialClosePips = 20;   // Pips profit to close 50% position

// Time Filter
input bool     UseTimeFilter = false;   // Enable time filter
input int      StartHour = 7;          // Start trading hour
input int      EndHour = 21;           // End trading hour

//--- Global variables
int            fractal_handle;
double         fractal_upper[];
double         fractal_lower[];
datetime       last_bar_time;
datetime       last_upper_fractal_time = 0;
datetime       last_lower_fractal_time = 0;
int            bars_since_last_trade = 0;

// Position tracking
struct SimplePosition
{
    ulong ticket;
    ENUM_POSITION_TYPE type;
    double open_price;
    datetime open_time;
    double initial_sl;
    double initial_tp;
    bool moved_to_breakeven;
    bool partial_closed;
    double highest_profit;
    double trail_level;
};

SimplePosition current_position;
bool has_position = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // Get fractal indicator handle
    fractal_handle = iFractals(_Symbol, _Period);
    if(fractal_handle == INVALID_HANDLE)
    {
        Print("Error creating Fractal indicator handle: ", GetLastError());
        return(INIT_FAILED);
    }
    
    // Set array as series
    ArraySetAsSeries(fractal_upper, true);
    ArraySetAsSeries(fractal_lower, true);
    
    // Initialize
    last_bar_time = iTime(_Symbol, _Period, 0);
    has_position = false;
    bars_since_last_trade = 0;
    
    Print("Fractal Simple EA initialized successfully");
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(fractal_handle != INVALID_HANDLE)
        IndicatorRelease(fractal_handle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    // Check for new bar
    datetime current_bar_time = iTime(_Symbol, _Period, 0);
    if(current_bar_time != last_bar_time)
    {
        last_bar_time = current_bar_time;
        bars_since_last_trade++;
        OnNewBar();
    }
    
    // Continuous position management
    if(has_position)
    {
        ManageCurrentPosition();
    }
}

//+------------------------------------------------------------------+
//| New bar event                                                   |
//+------------------------------------------------------------------+
void OnNewBar()
{
    // Update position status
    UpdatePositionStatus();
    
    // If we have a position, don't look for new signals
    if(has_position)
        return;
    
    // Check if enough bars passed since last trade
    if(bars_since_last_trade < MinBarsSinceLastTrade)
        return;
    
    // Check time filter
    if(!IsTimeToTrade())
        return;
    
    // Get fractal values
    if(!GetFractalValues())
        return;
    
    // Check for signals
    CheckFractalSignals();
}

//+------------------------------------------------------------------+
//| Check if it's time to trade                                    |
//+------------------------------------------------------------------+
bool IsTimeToTrade()
{
    if(!UseTimeFilter)
        return true;
    
    datetime current_time = TimeCurrent();
    MqlDateTime dt;
    TimeToStruct(current_time, dt);
    
    return (dt.hour >= StartHour && dt.hour < EndHour);
}

//+------------------------------------------------------------------+
//| Get Fractal values                                              |
//+------------------------------------------------------------------+
bool GetFractalValues()
{
    if(CopyBuffer(fractal_handle, 0, 0, FractalPeriod + 5, fractal_upper) < 0 ||
       CopyBuffer(fractal_handle, 1, 0, FractalPeriod + 5, fractal_lower) < 0)
    {
        Print("Error copying fractal values: ", GetLastError());
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
//| Check fractal signals                                           |
//+------------------------------------------------------------------+
void CheckFractalSignals()
{
    // Check for upper fractal (sell signal)
    bool upper_fractal_found = false;
    datetime upper_fractal_time = 0;
    
    for(int i = 2; i < FractalPeriod + 3; i++)
    {
        if(fractal_upper[i] != EMPTY_VALUE && fractal_upper[i] > 0)
        {
            upper_fractal_found = true;
            upper_fractal_time = iTime(_Symbol, _Period, i);
            break;
        }
    }
    
    // Check for lower fractal (buy signal)
    bool lower_fractal_found = false;
    datetime lower_fractal_time = 0;
    
    for(int i = 2; i < FractalPeriod + 3; i++)
    {
        if(fractal_lower[i] != EMPTY_VALUE && fractal_lower[i] > 0)
        {
            lower_fractal_found = true;
            lower_fractal_time = iTime(_Symbol, _Period, i);
            break;
        }
    }
    
    // Process signals
    if(upper_fractal_found && (!UseOnlyNewFractals || upper_fractal_time != last_upper_fractal_time))
    {
        last_upper_fractal_time = upper_fractal_time;
        OpenPosition(POSITION_TYPE_SELL);
    }
    
    if(lower_fractal_found && (!UseOnlyNewFractals || lower_fractal_time != last_lower_fractal_time))
    {
        last_lower_fractal_time = lower_fractal_time;
        OpenPosition(POSITION_TYPE_BUY);
    }
}

//+------------------------------------------------------------------+
//| Open position                                                   |
//+------------------------------------------------------------------+
void OpenPosition(ENUM_POSITION_TYPE type)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    double price = (type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    double sl = 0, tp = 0;
    
    // Calculate SL and TP
    if(StopLossPips > 0)
    {
        if(type == POSITION_TYPE_BUY)
            sl = price - StopLossPips * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
        else
            sl = price + StopLossPips * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
    }
    
    if(TakeProfitPips > 0)
    {
        if(type == POSITION_TYPE_BUY)
            tp = price + TakeProfitPips * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
        else
            tp = price - TakeProfitPips * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
    }
    
    // Set request
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = LotSize;
    request.type = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    request.price = price;
    request.sl = sl;
    request.tp = tp;
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = TradeComment + " " + ((type == POSITION_TYPE_BUY) ? "BUY" : "SELL");
    request.type_filling = ORDER_FILLING_FOK;
    
    if(OrderSend(request, result))
    {
        Print("Position opened: ", result.order, " Type: ", (type == POSITION_TYPE_BUY) ? "BUY" : "SELL");
        
        // Initialize position tracking
        current_position.ticket = result.order;
        current_position.type = type;
        current_position.open_price = price;
        current_position.open_time = TimeCurrent();
        current_position.initial_sl = sl;
        current_position.initial_tp = tp;
        current_position.moved_to_breakeven = false;
        current_position.partial_closed = false;
        current_position.highest_profit = 0;
        current_position.trail_level = 0;
        
        has_position = true;
        bars_since_last_trade = 0;
    }
    else
    {
        Print("Error opening position: ", GetLastError(), " Result: ", result.retcode);
    }
}

//+------------------------------------------------------------------+
//| Update position status                                          |
//+------------------------------------------------------------------+
void UpdatePositionStatus()
{
    if(!has_position)
        return;
    
    // Check if position still exists
    if(!PositionSelectByTicket(current_position.ticket))
    {
        Print("Position closed: ", current_position.ticket);
        has_position = false;
        return;
    }
}

//+------------------------------------------------------------------+
//| Manage current position                                         |
//+------------------------------------------------------------------+
void ManageCurrentPosition()
{
    if(!has_position || !PositionSelectByTicket(current_position.ticket))
    {
        has_position = false;
        return;
    }
    
    double current_profit = PositionGetDouble(POSITION_PROFIT);
    double current_price = (current_position.type == POSITION_TYPE_BUY) ? 
                          SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    // Calculate profit in pips
    double pip_value = SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
    double profit_pips = 0;
    
    if(current_position.type == POSITION_TYPE_BUY)
        profit_pips = (current_price - current_position.open_price) / pip_value;
    else
        profit_pips = (current_position.open_price - current_price) / pip_value;
    
    // Update highest profit
    if(current_profit > current_position.highest_profit)
        current_position.highest_profit = current_profit;
    
    // Breakeven management
    if(UseBreakEvenMode && !current_position.moved_to_breakeven && profit_pips >= BreakEvenPips)
    {
        MoveToBreakEven();
    }
    
    // Partial close management
    if(UsePartialClose && !current_position.partial_closed && profit_pips >= PartialClosePips)
    {
        PartialClose();
    }
    
    // Trailing stop management
    if(TrailStartPips > 0 && profit_pips >= TrailStartPips)
    {
        ApplyTrailingStop(current_price, profit_pips);
    }
    
    // Check for fractal-based exit
    CheckFractalExit();
}

//+------------------------------------------------------------------+
//| Move position to breakeven                                      |
//+------------------------------------------------------------------+
void MoveToBreakEven()
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_SLTP;
    request.symbol = _Symbol;
    request.position = current_position.ticket;
    request.sl = current_position.open_price; // Set SL to breakeven
    request.tp = current_position.initial_tp; // Keep original TP
    
    if(OrderSend(request, result))
    {
        current_position.moved_to_breakeven = true;
        Print("Position moved to breakeven: ", current_position.ticket);
    }
}

//+------------------------------------------------------------------+
//| Partial close of position                                       |
//+------------------------------------------------------------------+
void PartialClose()
{
    double current_volume = PositionGetDouble(POSITION_VOLUME);
    double close_volume = current_volume * 0.5; // Close 50%
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = close_volume;
    request.type = (current_position.type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
    request.position = current_position.ticket;
    request.price = (current_position.type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = "Partial close";
    request.type_filling = ORDER_FILLING_FOK;
    
    if(OrderSend(request, result))
    {
        current_position.partial_closed = true;
        Print("Partial close executed: ", current_position.ticket);
    }
}

//+------------------------------------------------------------------+
//| Apply trailing stop                                             |
//+------------------------------------------------------------------+
void ApplyTrailingStop(double current_price, double profit_pips)
{
    double new_sl = 0;
    double pip_value = SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
    
    if(current_position.type == POSITION_TYPE_BUY)
    {
        new_sl = current_price - TrailStepPips * pip_value;
        
        // Only move SL up
        if(new_sl > current_position.trail_level)
        {
            current_position.trail_level = new_sl;
            ModifyStopLoss(new_sl);
        }
    }
    else
    {
        new_sl = current_price + TrailStepPips * pip_value;
        
        // Only move SL down
        if(current_position.trail_level == 0 || new_sl < current_position.trail_level)
        {
            current_position.trail_level = new_sl;
            ModifyStopLoss(new_sl);
        }
    }
}

//+------------------------------------------------------------------+
//| Modify stop loss                                                |
//+------------------------------------------------------------------+
void ModifyStopLoss(double new_sl)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_SLTP;
    request.symbol = _Symbol;
    request.position = current_position.ticket;
    request.sl = new_sl;
    request.tp = current_position.initial_tp;
    
    if(OrderSend(request, result))
    {
        Print("Trailing stop updated: ", current_position.ticket, " New SL: ", new_sl);
    }
}

//+------------------------------------------------------------------+
//| Check for fractal-based exit                                   |
//+------------------------------------------------------------------+
void CheckFractalExit()
{
    // Get recent fractal values
    if(!GetFractalValues())
        return;
    
    bool should_exit = false;
    
    // Check for opposite fractal signal
    for(int i = 2; i < 8; i++)
    {
        if(current_position.type == POSITION_TYPE_BUY)
        {
            // Look for upper fractal (sell signal) to exit buy
            if(fractal_upper[i] != EMPTY_VALUE && fractal_upper[i] > 0)
            {
                datetime fractal_time = iTime(_Symbol, _Period, i);
                if(fractal_time > current_position.open_time)
                {
                    should_exit = true;
                    Print("Exit signal: Upper fractal found for BUY position");
                    break;
                }
            }
        }
        else
        {
            // Look for lower fractal (buy signal) to exit sell
            if(fractal_lower[i] != EMPTY_VALUE && fractal_lower[i] > 0)
            {
                datetime fractal_time = iTime(_Symbol, _Period, i);
                if(fractal_time > current_position.open_time)
                {
                    should_exit = true;
                    Print("Exit signal: Lower fractal found for SELL position");
                    break;
                }
            }
        }
    }
    
    if(should_exit)
    {
        ClosePosition("Fractal exit signal");
    }
}

//+------------------------------------------------------------------+
//| Close position                                                  |
//+------------------------------------------------------------------+
void ClosePosition(string reason)
{
    if(!has_position)
        return;
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = PositionGetDouble(POSITION_VOLUME);
    request.type = (current_position.type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
    request.position = current_position.ticket;
    request.price = (current_position.type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = reason;
    request.type_filling = ORDER_FILLING_FOK;
    
    if(OrderSend(request, result))
    {
        Print("Position closed: ", current_position.ticket, " Reason: ", reason);
        has_position = false;
    }
}
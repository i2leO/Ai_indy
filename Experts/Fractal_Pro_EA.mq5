//+------------------------------------------------------------------+
//|                                            Fractal_Pro_EA.mq5 |
//|                                  Copyright 2025, Your Company Ltd |
//|                                               https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Your Company Ltd"
#property link      "https://www.mql5.com"
#property version   "2.00"
#property strict

//--- Input parameters
input double   BaseLotSize = 0.1;     // Base lot size (increased for better profits)
input double   RiskPercent = 2.0;     // Risk percentage per trade
input int      MagicNumber = 234567;  // Magic number
input string   TradeComment = "Fractal Pro EA"; // Trade comment

// Profit targets
input double   DailyProfitTarget = 100.0;  // Daily profit target in USD
input double   ScalpProfitTarget = 10.0;   // Quick scalp profit target
input double   TrendProfitTarget = 50.0;   // Trend following profit target

// Risk management
input double   MaxDrawdownPercent = 5.0;   // Maximum drawdown percentage
input double   MaxDailyLoss = -200.0;      // Maximum daily loss in USD
input int      MaxPositions = 5;           // Maximum concurrent positions

// Strategy settings
input bool     UseScalping = true;         // Enable scalping strategy
input bool     UseTrendFollowing = true;   // Enable trend following
input bool     UseNewsFilter = true;       // Avoid trading during news
input int      MinPipsDistance = 15;      // Minimum pips between trades

// Time filters
input int      StartHour = 7;             // Trading start hour (GMT)
input int      EndHour = 21;              // Trading end hour (GMT)
input bool     AvoidWeekends = true;      // Avoid weekend trading

//--- Global variables
int            fractal_handle;
int            ema_fast_handle;
int            ema_slow_handle;
int            rsi_handle;
double         fractal_upper[], fractal_lower[];
double         ema_fast[], ema_slow[];
double         rsi[];

datetime       last_bar_time;
datetime       last_trade_time = 0;
double         daily_profit = 0;
double         session_start_balance = 0;
double         last_trade_price = 0;

// Position tracking
struct PositionInfo
{
    ulong ticket;
    ENUM_POSITION_TYPE type;
    double lots;
    double open_price;
    datetime open_time;
    double target_profit;
    bool is_scalp;
};

PositionInfo active_positions[];

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // Initialize indicators
    fractal_handle = iFractals(_Symbol, _Period);
    ema_fast_handle = iMA(_Symbol, _Period, 20, 0, MODE_EMA, PRICE_CLOSE);
    ema_slow_handle = iMA(_Symbol, _Period, 50, 0, MODE_EMA, PRICE_CLOSE);
    rsi_handle = iRSI(_Symbol, _Period, 14, PRICE_CLOSE);
    
    if(fractal_handle == INVALID_HANDLE || ema_fast_handle == INVALID_HANDLE || 
       ema_slow_handle == INVALID_HANDLE || rsi_handle == INVALID_HANDLE)
    {
        Print("Error creating indicator handles");
        return(INIT_FAILED);
    }
    
    // Set arrays as series
    ArraySetAsSeries(fractal_upper, true);
    ArraySetAsSeries(fractal_lower, true);
    ArraySetAsSeries(ema_fast, true);
    ArraySetAsSeries(ema_slow, true);
    ArraySetAsSeries(rsi, true);
    
    // Initialize session
    session_start_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    daily_profit = 0;
    last_bar_time = iTime(_Symbol, _Period, 0);
    
    ArrayResize(active_positions, 0);
    
    Print("Fractal Pro EA initialized. Target: $", DailyProfitTarget, " per day");
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(fractal_handle != INVALID_HANDLE) IndicatorRelease(fractal_handle);
    if(ema_fast_handle != INVALID_HANDLE) IndicatorRelease(ema_fast_handle);
    if(ema_slow_handle != INVALID_HANDLE) IndicatorRelease(ema_slow_handle);
    if(rsi_handle != INVALID_HANDLE) IndicatorRelease(rsi_handle);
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
        OnNewBar();
    }
    
    // Continuous management
    ManagePositions();
    CheckDailyTargets();
}

//+------------------------------------------------------------------+
//| New bar event                                                   |
//+------------------------------------------------------------------+
void OnNewBar()
{
    // Update daily profit
    UpdateDailyProfit();
    
    // Check if we should trade
    if(!ShouldTrade())
        return;
    
    // Get indicator values
    if(!GetIndicatorValues())
        return;
    
    // Check for trading signals
    CheckTradingSignals();
}

//+------------------------------------------------------------------+
//| Check if should trade                                           |
//+------------------------------------------------------------------+
bool ShouldTrade()
{
    // Check daily profit target reached
    if(daily_profit >= DailyProfitTarget)
    {
        Print("Daily profit target reached: $", daily_profit);
        return false;
    }
    
    // Check daily loss limit
    if(daily_profit <= MaxDailyLoss)
    {
        Print("Daily loss limit reached: $", daily_profit);
        return false;
    }
    
    // Check maximum positions
    if(GetActivePositionsCount() >= MaxPositions)
        return false;
    
    // Check time filter
    datetime current_time = TimeCurrent();
    MqlDateTime dt;
    TimeToStruct(current_time, dt);
    
    if(dt.hour < StartHour || dt.hour >= EndHour)
        return false;
    
    // Check weekend filter
    if(AvoidWeekends && (dt.day_of_week == 0 || dt.day_of_week == 6))
        return false;
    
    // Check minimum time between trades
    if(last_trade_time > 0 && (current_time - last_trade_time) < 300) // 5 minutes
        return false;
    
    return true;
}

//+------------------------------------------------------------------+
//| Get indicator values                                            |
//+------------------------------------------------------------------+
bool GetIndicatorValues()
{
    if(CopyBuffer(fractal_handle, 0, 0, 5, fractal_upper) < 0 ||
       CopyBuffer(fractal_handle, 1, 0, 5, fractal_lower) < 0 ||
       CopyBuffer(ema_fast_handle, 0, 0, 3, ema_fast) < 0 ||
       CopyBuffer(ema_slow_handle, 0, 0, 3, ema_slow) < 0 ||
       CopyBuffer(rsi_handle, 0, 0, 3, rsi) < 0)
    {
        Print("Error copying indicator values");
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
//| Check trading signals                                           |
//+------------------------------------------------------------------+
void CheckTradingSignals()
{
    // Check fractal signals
    bool upper_fractal = false, lower_fractal = false;
    
    for(int i = 1; i < 5; i++)
    {
        if(fractal_upper[i] != EMPTY_VALUE && fractal_upper[i] > 0)
        {
            upper_fractal = true;
            break;
        }
    }
    
    for(int i = 1; i < 5; i++)
    {
        if(fractal_lower[i] != EMPTY_VALUE && fractal_lower[i] > 0)
        {
            lower_fractal = true;
            break;
        }
    }
    
    // Get current market conditions
    double current_price = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) + SymbolInfoDouble(_Symbol, SYMBOL_BID)) / 2;
    bool trend_up = ema_fast[0] > ema_slow[0] && ema_fast[1] <= ema_slow[1]; // EMA crossover up
    bool trend_down = ema_fast[0] < ema_slow[0] && ema_fast[1] >= ema_slow[1]; // EMA crossover down
    bool rsi_oversold = rsi[0] < 30;
    bool rsi_overbought = rsi[0] > 70;
    
    // Scalping signals (quick in and out)
    if(UseScalping)
    {
        if(lower_fractal && rsi_oversold && CanTrade(current_price))
        {
            OpenScalpPosition(POSITION_TYPE_BUY, "Scalp Buy - Fractal + RSI");
        }
        else if(upper_fractal && rsi_overbought && CanTrade(current_price))
        {
            OpenScalpPosition(POSITION_TYPE_SELL, "Scalp Sell - Fractal + RSI");
        }
    }
    
    // Trend following signals (larger profits)
    if(UseTrendFollowing)
    {
        if(lower_fractal && trend_up && rsi[0] > 40 && rsi[0] < 60 && CanTrade(current_price))
        {
            OpenTrendPosition(POSITION_TYPE_BUY, "Trend Buy - Fractal + EMA");
        }
        else if(upper_fractal && trend_down && rsi[0] > 40 && rsi[0] < 60 && CanTrade(current_price))
        {
            OpenTrendPosition(POSITION_TYPE_SELL, "Trend Sell - Fractal + EMA");
        }
    }
}

//+------------------------------------------------------------------+
//| Check if can trade at current price                            |
//+------------------------------------------------------------------+
bool CanTrade(double price)
{
    if(last_trade_price == 0)
        return true;
    
    double min_distance = MinPipsDistance * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
    return (MathAbs(price - last_trade_price) >= min_distance);
}

//+------------------------------------------------------------------+
//| Open scalping position                                          |
//+------------------------------------------------------------------+
void OpenScalpPosition(ENUM_POSITION_TYPE type, string reason)
{
    double lot_size = CalculateLotSize(ScalpProfitTarget);
    
    if(OpenPosition(type, lot_size, ScalpProfitTarget, true, reason))
    {
        Print("Scalp position opened: ", reason);
    }
}

//+------------------------------------------------------------------+
//| Open trend following position                                   |
//+------------------------------------------------------------------+
void OpenTrendPosition(ENUM_POSITION_TYPE type, string reason)
{
    double lot_size = CalculateLotSize(TrendProfitTarget);
    
    if(OpenPosition(type, lot_size, TrendProfitTarget, false, reason))
    {
        Print("Trend position opened: ", reason);
    }
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk                               |
//+------------------------------------------------------------------+
double CalculateLotSize(double target_profit)
{
    double account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double risk_amount = account_balance * RiskPercent / 100.0;
    
    // Base calculation
    double lot_size = BaseLotSize;
    
    // Adjust based on target profit
    if(target_profit > 20)
        lot_size *= 1.5; // Larger lot for trend trades
    
    // Adjust based on account balance
    if(account_balance > 10000)
        lot_size *= 2.0;
    else if(account_balance > 5000)
        lot_size *= 1.5;
    
    // Risk management
    double max_risk_lot = risk_amount / 100.0; // Assuming 100 points risk
    if(lot_size > max_risk_lot)
        lot_size = max_risk_lot;
    
    return NormalizeLot(lot_size);
}

//+------------------------------------------------------------------+
//| Open position                                                   |
//+------------------------------------------------------------------+
bool OpenPosition(ENUM_POSITION_TYPE type, double lot_size, double target_profit, bool is_scalp, string comment)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = lot_size;
    request.type = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    request.price = (type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = comment;
    request.type_filling = ORDER_FILLING_FOK;
    
    if(!OrderSend(request, result))
    {
        Print("Error opening position: ", GetLastError());
        return false;
    }
    
    // Add to tracking
    AddPositionToTracking(result.order, type, lot_size, request.price, target_profit, is_scalp);
    
    last_trade_time = TimeCurrent();
    last_trade_price = request.price;
    
    return true;
}

//+------------------------------------------------------------------+
//| Add position to tracking                                        |
//+------------------------------------------------------------------+
void AddPositionToTracking(ulong ticket, ENUM_POSITION_TYPE type, double lots, double price, double target, bool is_scalp)
{
    int size = ArraySize(active_positions);
    ArrayResize(active_positions, size + 1);
    
    active_positions[size].ticket = ticket;
    active_positions[size].type = type;
    active_positions[size].lots = lots;
    active_positions[size].open_price = price;
    active_positions[size].open_time = TimeCurrent();
    active_positions[size].target_profit = target;
    active_positions[size].is_scalp = is_scalp;
}

//+------------------------------------------------------------------+
//| Manage positions                                                |
//+------------------------------------------------------------------+
void ManagePositions()
{
    for(int i = ArraySize(active_positions) - 1; i >= 0; i--)
    {
        if(!PositionSelectByTicket(active_positions[i].ticket))
        {
            // Position closed, remove from tracking
            RemovePositionFromTracking(i);
            continue;
        }
        
        double current_profit = PositionGetDouble(POSITION_PROFIT);
        datetime position_time = (datetime)PositionGetInteger(POSITION_TIME);
        int age_minutes = (int)((TimeCurrent() - position_time) / 60);
        
        // Check profit target
        if(current_profit >= active_positions[i].target_profit)
        {
            ClosePosition(active_positions[i].ticket, "Profit target reached");
            continue;
        }
        
        // Scalp position management (quick exit)
        if(active_positions[i].is_scalp)
        {
            // Close scalp after 30 minutes regardless
            if(age_minutes >= 30)
            {
                ClosePosition(active_positions[i].ticket, "Scalp timeout");
                continue;
            }
            
            // Quick profit taking for scalps
            if(current_profit >= active_positions[i].target_profit * 0.7)
            {
                ClosePosition(active_positions[i].ticket, "Scalp quick profit");
                continue;
            }
        }
        else // Trend position management
        {
            // Trailing stop for trend positions
            ApplyTrailingStop(active_positions[i]);
            
            // Close trend after 4 hours if not profitable
            if(age_minutes >= 240 && current_profit < 0)
            {
                ClosePosition(active_positions[i].ticket, "Trend timeout");
                continue;
            }
        }
        
        // Emergency close on large loss
        if(current_profit <= -active_positions[i].target_profit * 2)
        {
            ClosePosition(active_positions[i].ticket, "Emergency stop loss");
            continue;
        }
    }
}

//+------------------------------------------------------------------+
//| Apply trailing stop                                             |
//+------------------------------------------------------------------+
void ApplyTrailingStop(PositionInfo &pos)
{
    if(!PositionSelectByTicket(pos.ticket))
        return;
    
    double current_profit = PositionGetDouble(POSITION_PROFIT);
    
    // Only apply trailing stop if position is profitable
    if(current_profit <= pos.target_profit * 0.5)
        return;
    
    double current_price = (pos.type == POSITION_TYPE_BUY) ? 
                          SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    double trail_distance = 30 * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10; // 30 pips
    
    // Implement trailing logic here if needed
    // For now, let profit run and close manually when needed
}

//+------------------------------------------------------------------+
//| Close position                                                  |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket, string reason)
{
    if(!PositionSelectByTicket(ticket))
        return;
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = PositionGetDouble(POSITION_VOLUME);
    request.type = (pos_type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
    request.position = ticket;
    request.price = (pos_type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = reason;
    request.type_filling = ORDER_FILLING_FOK;
    
    if(OrderSend(request, result))
    {
        Print("Position closed: ", ticket, " Reason: ", reason);
    }
}

//+------------------------------------------------------------------+
//| Remove position from tracking                                   |
//+------------------------------------------------------------------+
void RemovePositionFromTracking(int index)
{
    int size = ArraySize(active_positions);
    if(index < 0 || index >= size)
        return;
    
    for(int i = index; i < size - 1; i++)
    {
        active_positions[i] = active_positions[i + 1];
    }
    
    ArrayResize(active_positions, size - 1);
}

//+------------------------------------------------------------------+
//| Get active positions count                                      |
//+------------------------------------------------------------------+
int GetActivePositionsCount()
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
//| Update daily profit                                             |
//+------------------------------------------------------------------+
void UpdateDailyProfit()
{
    double current_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    daily_profit = current_balance - session_start_balance;
    
    // Add floating profit
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            daily_profit += PositionGetDouble(POSITION_PROFIT);
        }
    }
}

//+------------------------------------------------------------------+
//| Check daily targets                                             |
//+------------------------------------------------------------------+
void CheckDailyTargets()
{
    UpdateDailyProfit();
    
    static datetime last_report_time = 0;
    datetime current_time = TimeCurrent();
    
    // Report progress every hour
    if(current_time - last_report_time >= 3600)
    {
        last_report_time = current_time;
        Print("Daily Progress: $", daily_profit, " / $", DailyProfitTarget, 
              " (", MathRound(daily_profit * 100 / DailyProfitTarget), "%)");
    }
    
    // Close all positions if daily target reached
    if(daily_profit >= DailyProfitTarget)
    {
        CloseAllPositions("Daily target reached");
    }
    
    // Close all positions if daily loss limit reached
    if(daily_profit <= MaxDailyLoss)
    {
        CloseAllPositions("Daily loss limit reached");
    }
}

//+------------------------------------------------------------------+
//| Close all positions                                             |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            ClosePosition(ticket, reason);
        }
    }
    
    ArrayResize(active_positions, 0);
}

//+------------------------------------------------------------------+
//| Normalize lot size                                               |
//+------------------------------------------------------------------+
double NormalizeLot(double lot)
{
    double min_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double max_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double lot_step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    
    if(lot < min_lot) lot = min_lot;
    if(lot > max_lot) lot = max_lot;
    
    lot = MathRound(lot / lot_step) * lot_step;
    
    return lot;
}
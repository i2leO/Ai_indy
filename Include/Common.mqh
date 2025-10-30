//+------------------------------------------------------------------+
//|                                                     Common.mqh |
//|                                  Common functions and constants |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Ai_Indy"
#property version   "1.00"

//--- Color constants (matching Pine Script theme)
#define BULL_COLOR    C'255,219,0'     // #00dbff
#define BEAR_COLOR    C'190,181,178'   // #b2b5be
#define GREEN_COLOR   C'0,255,0'
#define RED_COLOR     C'255,0,0'

//--- Trading constants
#define MAX_RETRIES   3
#define RETRY_DELAY   1000  // milliseconds

//--- Dashboard constants
#define DASHBOARD_PREFIX "AI_DASH_"

//+------------------------------------------------------------------+
//| Structure for signal information                                 |
//+------------------------------------------------------------------+
struct SignalInfo
{
    bool              is_buy;
    bool              is_sell;
    bool              is_strong;
    double            confidence;
    datetime          signal_time;
    double            entry_price;
    double            stop_loss;
    double            take_profit;
};

//+------------------------------------------------------------------+
//| Structure for trend analysis                                     |
//+------------------------------------------------------------------+
struct TrendInfo
{
    bool              bullish_trend;
    bool              bearish_trend;
    double            trend_strength;
    string            trend_description;
    bool              multi_timeframe_alignment;
};

//+------------------------------------------------------------------+
//| Structure for risk management                                    |
//+------------------------------------------------------------------+
struct RiskInfo
{
    double            position_size;
    double            risk_percent;
    double            stop_loss_distance;
    double            take_profit_distance;
    bool              use_trailing_stop;
};

//+------------------------------------------------------------------+
//| Normalize price to symbol digits                                |
//+------------------------------------------------------------------+
double NormalizePrice(string symbol, double price)
{
    return NormalizeDouble(price, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));
}

//+------------------------------------------------------------------+
//| Calculate position size based on risk                           |
//+------------------------------------------------------------------+
double CalculatePositionSize(string symbol, double risk_percent, double entry_price, double stop_loss)
{
    double account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double risk_amount = account_balance * (risk_percent / 100.0);
    double stop_distance = MathAbs(entry_price - stop_loss);
    
    if(stop_distance <= 0) return 0;
    
    double tick_value = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
    double tick_size = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
    double point_value = tick_value * (SymbolInfoDouble(symbol, SYMBOL_POINT) / tick_size);
    
    double position_size = risk_amount / (stop_distance / SymbolInfoDouble(symbol, SYMBOL_POINT) * point_value);
    
    // Normalize to minimum lot size
    double min_lot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
    double lot_step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
    
    position_size = MathFloor(position_size / lot_step) * lot_step;
    
    return MathMax(position_size, min_lot);
}

//+------------------------------------------------------------------+
//| Check if market is in trading session                           |
//+------------------------------------------------------------------+
bool IsMarketOpen(string symbol)
{
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    
    // Simple market hours check (can be expanded)
    if(dt.day_of_week == 0 || dt.day_of_week == 6) // Weekend
        return false;
        
    return true;
}

//+------------------------------------------------------------------+
//| Convert timeframe to string                                      |
//+------------------------------------------------------------------+
string TimeframeToString(ENUM_TIMEFRAMES timeframe)
{
    switch(timeframe)
    {
        case PERIOD_M1:  return "M1";
        case PERIOD_M5:  return "M5";
        case PERIOD_M15: return "M15";
        case PERIOD_M30: return "M30";
        case PERIOD_H1:  return "H1";
        case PERIOD_H4:  return "H4";
        case PERIOD_D1:  return "D1";
        case PERIOD_W1:  return "W1";
        case PERIOD_MN1: return "MN1";
        default:         return "Unknown";
    }
}

//+------------------------------------------------------------------+
//| Get current session name                                         |
//+------------------------------------------------------------------+
string GetCurrentSession()
{
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    
    int hour = dt.hour;
    
    // UTC time sessions
    if(hour >= 0 && hour < 9)
        return "Tokyo";
    else if(hour >= 7 && hour < 16)
        return "London";
    else if(hour >= 13 && hour < 22)
        return "New York";
    else if(hour >= 21 || hour < 6)
        return "Sydney";
    else
        return "Overlap";
}

//+------------------------------------------------------------------+
//| Calculate volatility percentage                                  |
//+------------------------------------------------------------------+
double CalculateVolatilityPercent(string symbol, ENUM_TIMEFRAMES timeframe, int period = 20)
{
    int atr_handle = iATR(symbol, timeframe, 10);
    if(atr_handle == INVALID_HANDLE) return 0;
    
    double atr[];
    if(CopyBuffer(atr_handle, 0, 0, period, atr) <= 0)
    {
        IndicatorRelease(atr_handle);
        return 0;
    }
    
    ArraySetAsSeries(atr, true);
    
    double atr_current = atr[0] * 3;
    double atr_avg = 0;
    for(int i = 0; i < period; i++)
        atr_avg += atr[i];
    atr_avg = atr_avg / period * 2;
    
    double std_dev = 0;
    for(int i = 0; i < period; i++)
        std_dev += MathPow(atr[i] - atr_avg, 2);
    std_dev = MathSqrt(std_dev / period) * 2;
    
    double top_dev = atr_avg + std_dev;
    double bottom_dev = atr_avg - std_dev;
    
    double calc_dev = 0;
    if(top_dev != bottom_dev)
        calc_dev = (atr_current - bottom_dev) / (top_dev - bottom_dev);
    
    IndicatorRelease(atr_handle);
    
    return MathMax(0, MathMin(100, 40 * calc_dev + 30));
}

//+------------------------------------------------------------------+
//| Check if volume is above average                                 |
//+------------------------------------------------------------------+
bool IsVolumeActive(string symbol, ENUM_TIMEFRAMES timeframe, int period = 21)
{
    long volume[];
    if(CopyTickVolume(symbol, timeframe, 0, period + 1, volume) <= 0)
        return false;
    
    ArraySetAsSeries(volume, true);
    
    double avg_volume = 0;
    for(int i = 1; i <= period; i++)
        avg_volume += volume[i];
    avg_volume = avg_volume / period;
    
    return (volume[0] > avg_volume * 1.44); // 144% filter from Pine Script
}

//+------------------------------------------------------------------+
//| Log trading activity                                             |
//+------------------------------------------------------------------+
void LogTrade(string action, string symbol, double price, double volume, string comment = "")
{
    string log_message = StringFormat("%s: %s %s at %.5f, Volume: %.2f %s", 
                                     TimeToString(TimeCurrent()), 
                                     action, 
                                     symbol, 
                                     price, 
                                     volume,
                                     comment);
    Print(log_message);
    
    // Optional: Write to file
    int file_handle = FileOpen("Ai_Indy_Trades.log", FILE_WRITE | FILE_TXT | FILE_ANSI, "\t");
    if(file_handle != INVALID_HANDLE)
    {
        FileWrite(file_handle, log_message);
        FileClose(file_handle);
    }
}

//+------------------------------------------------------------------+
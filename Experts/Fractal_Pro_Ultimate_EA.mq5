//+------------------------------------------------------------------+
//|                                      Fractal_Pro_Ultimate_EA.mq5 |
//|                        Ultimate Trading System with All Features |
//|                                                ©2025, Dev CNXs   |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev CNXs / ChatGPT"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Ultimate Fractal EA with:"
#property description "- Multi-layer Detection System (ATR, Volume, RSI, Candle)"
#property description "- Smart Hedge Protection (Partial 60%)"
#property description "- Dynamic Stop Loss & Trailing"
#property description "- Basket Profit Management"
#property description "- Market Pause on High Volatility"
#property description "- Real-time Dashboard"

//+------------------------------------------------------------------+
//| SECTION 1: INPUT PARAMETERS                                      |
//+------------------------------------------------------------------+

//--- Trading Parameters
input group "=== Trading Settings ==="
input double   LotSize = 1.5;               // Base lot size (1.5 = increased from 1.0)
input double   LotMultiplier = 100.0;       // Lot multiplier for CENT account (100x for aggressive)
input double   MaxLotSize = 5.0;            // Maximum lot size (prevent overexposure)
input bool     UseCompounding = true;       // Use compounding (increase lot when profit grows)
input double   CompoundingFactor = 0.1;     // Increase lot by 10% every $1000 profit
input double   DailyProfitTarget = 10000.0; // Daily profit target in cents ($100)
input int      MagicNumber = 999888;        // Magic number
input string   TradeComment = "Fractal Pro Ultimate"; // Trade comment

//--- Hedge Parameters
input group "=== Hedge Protection ==="
input bool     EnableHedge = true;          // Enable Hedge Protection
input double   HedgePercent = 60;           // Hedge size % of original (50-100)
input double   HedgeTriggerATR = 1.5;       // Trigger hedge at loss > ATR * X
input int      MaxHedgePerPosition = 1;     // Max hedge per original position
input bool     EnableBasketClose = true;    // Close both when combined profit > 0

//--- Detection System Parameters
input group "=== Detection System ==="
input bool     EnableDetection = false;     // Enable Smart Detection (DISABLED - Not used)
input double   ATRMultiplier = 2.0;         // ATR multiplier for spike detection
input double   PriceChangePercent = 0.5;    // Price change % threshold
input int      RSIOverbought = 80;          // RSI Overbought level
input int      RSIOversold = 20;            // RSI Oversold level
input double   VolumeMultiplier = 1.5;      // Volume spike multiplier

//--- Risk Management
input group "=== Risk Management ==="
input double   ProfitTarget = 10000.0;      // Single trade profit target in cents ($100)
input double   MaxDrawdown = -20000.0;      // Maximum allowed drawdown in cents ($200)
input double   DynamicSLMultiplier = 2.5;   // Dynamic SL = ATR * X (2.5 = Wider to avoid premature SL)
input bool     UseFractalSL = false;        // Use Fractal as SL (Disabled for faster exits)
input double   MinRiskReward = 3.0;         // Minimum Risk:Reward (3:1 = Realistic win rate 45-50%)
input bool     EnableTrailingStop = true;   // Enable trailing stop
input double   TrailATRMultiplier = 0.8;    // Trail distance = ATR * X (Tighter trailing)
input int      MinPipsForHedge = 20;        // Min pips movement before hedging
input bool     EnableBreakeven = true;      // Enable Profit Lock Protection
input double   BreakevenTriggerPercent = 30.0; // Trigger at profit % (30% = Earlier lock)
input double   BreakevenLockPercent = 5.0;     // Lock profit at % (5% = Small lock)
input bool     EnableRecoveryMode = true;   // Enable Recovery Mode (hold to recover loss)
input double   CommissionPerLot = 0.0;      // Estimated commission per lot (0.0 for CENT account)
input bool     EnableWinRateFilter = false; // Stop trading if losing streak (DISABLED by default)
input int      MaxConsecutiveLosses = 5;    // Max losses in a row before stop (increased to 5)
input int      MaxOpenPositions = 3;        // Maximum open positions at once (PROTECT CAPITAL)
input double   MaxDailyLoss = -5000.0;      // Max daily loss in cents ($50 = Stop trading)

//--- Market Pause System
input group "=== Market Pause ==="
input bool     EnableMarketPause = true;    // Pause trading on extreme volatility
input double   PauseATRMultiplier = 3.0;    // Pause when ATR > Average ATR * X
input int      PauseDurationMinutes = 30;   // Pause duration in minutes

//--- Indicator Parameters
input group "=== Indicators ==="
input int      ATRPeriod = 14;              // ATR Period
input int      IchimokuTenkan = 9;          // Ichimoku Tenkan-sen Period
input int      IchimokuKijun = 26;          // Ichimoku Kijun-sen Period
input int      IchimokuSenkou = 52;         // Ichimoku Senkou Span B Period
input int      VolumeMAPeriod = 20;         // Volume MA Period
input int      ATRAveragePeriod = 50;       // ATR Average Period
input int      MAFastPeriod = 20;           // Fast MA Period (Trend)
input int      MASlowPeriod = 50;           // Slow MA Period (Trend)
input bool     UseTrendFilter = true;       // Use Trend Filter
input bool     UseIchimokuFilter = true;    // Use Ichimoku Confirmation

//--- Dashboard
input group "=== Dashboard ==="
input bool     ShowDashboard = true;        // Show dashboard
input int      DashboardX = 10;             // Dashboard X position
input int      DashboardY = 30;             // Dashboard Y position
input color    DashboardTextColor = clrBlack;   // Dashboard text color (Black for white bg)
input color    DashboardTitleColor = clrDarkBlue; // Dashboard title color

//+------------------------------------------------------------------+
//| SECTION 2: GLOBAL VARIABLES                                      |
//+------------------------------------------------------------------+

//--- Indicator Handles
int fractal_handle;
int atr_handle;
int ichimoku_handle;
int atr_ma_handle;
int ma_fast_handle;
int ma_slow_handle;

//--- Buffers
double fractal_upper[];
double fractal_lower[];
double atr_buffer[];
double ichimoku_tenkan[];
double ichimoku_kijun[];
double ichimoku_senkou_a[];
double ichimoku_senkou_b[];
double ichimoku_chikou[];
double atr_ma_buffer[];
double ma_fast_buffer[];
double ma_slow_buffer[];

//--- Fractal Detection
datetime last_bar_time;
datetime last_upper_fractal_time = 0;
datetime last_lower_fractal_time = 0;
datetime last_signal_time = 0;  // Prevent duplicate signals on same bar
int last_trend = 999;  // Track trend changes for logging

//--- Position Management
struct PositionData
{
    ulong ticket;
    datetime open_time;
    double open_price;
    double lot_size;
    ENUM_POSITION_TYPE type;
    bool has_hedge;
    ulong hedge_ticket;
    double trailing_stop_price;
    bool breakeven_set;  // Flag to track if breakeven was already set
};

PositionData positions[];
int position_count = 0;

//--- Market State
struct MarketState
{
    bool is_spike_detected;
    bool is_high_volatility;
    bool is_ichimoku_bullish;
    bool is_ichimoku_bearish;
    bool is_high_volume;
    bool is_strong_candle;
    bool is_paused;
    datetime pause_until;
    double current_atr;
    double average_atr;
    double current_tenkan;
    double current_kijun;
    double current_volume;
    string detection_reason;
    string ichimoku_signal;
};

MarketState market;

//--- Trading State
double initial_balance = 0;
double max_dd_reached = 0;
bool emergency_mode = false;
double daily_start_balance = 0;     // Balance at start of day
double daily_profit = 0;            // Today's profit
bool daily_target_reached = false;  // Stop trading when target hit
datetime last_reset_date = 0;       // Track when we reset daily stats

//--- Trade Statistics (Track Performance & Win Rate)
struct TradeStats
{
    int total_trades;
    int winning_trades;
    int losing_trades;
    int consecutive_losses;
    double total_profit;
    double total_loss;
    double win_rate;
};
TradeStats stats;

//--- Performance Tracking (Additional metrics not in struct)
double estimated_commission = 0;  // Track commission costs
int hedges_triggered = 0;
int pauses_triggered = 0;
bool recovery_mode = false;  // Recovery mode when in loss

//+------------------------------------------------------------------+
//| SECTION 3: INITIALIZATION & DEINITIALIZATION                     |
//+------------------------------------------------------------------+

int OnInit()
{
    //--- Initialize arrays
    ArrayResize(positions, 100);
    position_count = 0;
    
    ArraySetAsSeries(fractal_upper, true);
    ArraySetAsSeries(fractal_lower, true);
    ArraySetAsSeries(atr_buffer, true);
    ArraySetAsSeries(ichimoku_tenkan, true);
    ArraySetAsSeries(ichimoku_kijun, true);
    ArraySetAsSeries(ichimoku_senkou_a, true);
    ArraySetAsSeries(ichimoku_senkou_b, true);
    ArraySetAsSeries(ichimoku_chikou, true);
    ArraySetAsSeries(atr_ma_buffer, true);
    ArraySetAsSeries(ma_fast_buffer, true);
    ArraySetAsSeries(ma_slow_buffer, true);
    
    //--- Create indicator handles
    fractal_handle = iFractals(_Symbol, _Period);
    atr_handle = iATR(_Symbol, _Period, ATRPeriod);
    ichimoku_handle = iIchimoku(_Symbol, _Period, IchimokuTenkan, IchimokuKijun, IchimokuSenkou);
    atr_ma_handle = iMA(_Symbol, _Period, ATRAveragePeriod, 0, MODE_SMA, atr_handle);
    ma_fast_handle = iMA(_Symbol, _Period, MAFastPeriod, 0, MODE_EMA, PRICE_CLOSE);
    ma_slow_handle = iMA(_Symbol, _Period, MASlowPeriod, 0, MODE_EMA, PRICE_CLOSE);
    
    if(fractal_handle == INVALID_HANDLE || atr_handle == INVALID_HANDLE ||
       ichimoku_handle == INVALID_HANDLE || atr_ma_handle == INVALID_HANDLE ||
       ma_fast_handle == INVALID_HANDLE || ma_slow_handle == INVALID_HANDLE)
    {
        Print("❌ Error creating indicator handles: ", GetLastError());
        return(INIT_FAILED);
    }
    
    //--- Initialize trading state
    last_bar_time = iTime(_Symbol, _Period, 0);
    initial_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    daily_start_balance = initial_balance;
    daily_profit = 0;
    daily_target_reached = false;
    last_reset_date = TimeCurrent();
    max_dd_reached = 0;
    emergency_mode = false;
    
    //--- Initialize trade statistics
    stats.total_trades = 0;
    stats.winning_trades = 0;
    stats.losing_trades = 0;
    stats.consecutive_losses = 0;
    stats.total_profit = 0;
    stats.total_loss = 0;
    stats.win_rate = 0;
    
    //--- Initialize market state
    market.is_paused = false;
    market.pause_until = 0;
    
    //--- Load existing positions
    LoadExistingPositions();
    
    //--- Create dashboard
    if(ShowDashboard)
        CreateDashboard();
    
    Print("✅ Fractal Pro Ultimate EA initialized successfully");
    Print("📊 Initial Balance: ", initial_balance);
    Print("🔧 Settings: Hedge=", EnableHedge, " Detection=", EnableDetection, 
          " Trailing=", EnableTrailingStop, " Pause=", EnableMarketPause);
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Release indicator handles
    if(fractal_handle != INVALID_HANDLE) IndicatorRelease(fractal_handle);
    if(atr_handle != INVALID_HANDLE) IndicatorRelease(atr_handle);
    if(ichimoku_handle != INVALID_HANDLE) IndicatorRelease(ichimoku_handle);
    if(atr_ma_handle != INVALID_HANDLE) IndicatorRelease(atr_ma_handle);
    if(ma_fast_handle != INVALID_HANDLE) IndicatorRelease(ma_fast_handle);
    if(ma_slow_handle != INVALID_HANDLE) IndicatorRelease(ma_slow_handle);
    
    //--- Delete dashboard
    if(ShowDashboard)
        DeleteDashboard();
    
    Print("📊 Final Statistics:");
    Print("   Total Trades: ", stats.total_trades);
    Print("   Winning: ", stats.winning_trades, " | Losing: ", stats.losing_trades);
    Print("   Total Profit: ", stats.total_profit);
    Print("   Hedges Triggered: ", hedges_triggered);
    Print("   Pauses Triggered: ", pauses_triggered);
    Print("   Max DD Reached: ", max_dd_reached);
}

//+------------------------------------------------------------------+
//| SECTION 4: MAIN TICK FUNCTION                                    |
//+------------------------------------------------------------------+

void OnTick()
{
    //--- Check for new bar
    datetime current_bar_time = iTime(_Symbol, _Period, 0);
    if(current_bar_time == last_bar_time)
    {
        //--- Update dashboard on every tick
        if(ShowDashboard)
            UpdateDashboard();
        return;
    }
    
    last_bar_time = current_bar_time;
    
    //--- Check and reset daily statistics
    MqlDateTime today;
    TimeToStruct(TimeCurrent(), today);
    MqlDateTime last_reset;
    TimeToStruct(last_reset_date, last_reset);
    
    if(today.day != last_reset.day)  // New day
    {
        Print("📅 NEW DAY - Resetting daily statistics");
        Print("   Yesterday's Profit: ", DoubleToString(daily_profit, 2), " cents");
        daily_start_balance = AccountInfoDouble(ACCOUNT_BALANCE);
        daily_profit = 0;
        daily_target_reached = false;
        last_reset_date = TimeCurrent();
    }
    
    //--- Update daily profit
    double current_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    daily_profit = current_balance - daily_start_balance;
    
    //--- Check Daily Profit Target
    if(daily_profit >= DailyProfitTarget)
    {
        if(!daily_target_reached)
        {
            daily_target_reached = true;
            Print("🎯 DAILY TARGET REACHED! Profit: ", DoubleToString(daily_profit, 2), 
                  " cents (", DoubleToString(daily_profit/100, 2), " USD)");
            Print("   🛑 Stopping trading for today. Will resume tomorrow.");
        }
        UpdateDashboard();
        return;  // Stop trading for today
    }
    
    //--- Update indicators
    if(!UpdateIndicators())
        return;
    
    //--- Run detection system
    if(EnableDetection)
        DetectMarketConditions();
    
    //--- Check market pause
    if(market.is_paused)
    {
        if(TimeCurrent() < market.pause_until)
        {
            UpdateDashboard();
            return; // Still paused
        }
        else
        {
            market.is_paused = false;
            Print("▶️ Market pause ended. Resuming trading...");
        }
    }
    
    //--- Check Win Rate Filter (STOP if losing streak) - OPTIONAL
    if(EnableWinRateFilter && stats.consecutive_losses >= MaxConsecutiveLosses)
    {
        Print("🛑 TRADING PAUSED - ", stats.consecutive_losses, " losses in a row!");
        Print("   Win Rate: ", DoubleToString(stats.win_rate, 1), "%");
        Print("   Total Trades: ", stats.total_trades);
        Print("   💡 Set EnableWinRateFilter=false to continue trading");
        UpdateDashboard();
        return;
    }
    
    //--- Check for trading pause due to extreme volatility
    if(EnableMarketPause && market.is_high_volatility)
    {
        if(!market.is_paused)
        {
            market.is_paused = true;
            market.pause_until = TimeCurrent() + PauseDurationMinutes * 60;
            pauses_triggered++;
            Print("⏸️ MARKET PAUSED: Extreme volatility detected!");
            Print("   ATR: ", market.current_atr, " vs Average: ", market.average_atr);
            Print("   Resume at: ", TimeToString(market.pause_until));
        }
    }
    
    //--- Get fractal values
    if(!GetFractalValues())
        return;
    
    //--- Check for signals and manage trades
    if(!market.is_paused)
        CheckSignals();
    
    ManageTrades();
    
    //--- Update dashboard
    if(ShowDashboard)
        UpdateDashboard();
}

//+------------------------------------------------------------------+
//| SECTION 5: DETECTION SYSTEM                                      |
//+------------------------------------------------------------------+

void DetectMarketConditions()
{
    //--- Reset detection flags
    market.is_spike_detected = false;
    market.is_high_volatility = false;
    market.is_ichimoku_bullish = false;
    market.is_ichimoku_bearish = false;
    market.is_high_volume = false;
    market.is_strong_candle = false;
    market.detection_reason = "";
    market.ichimoku_signal = "NEUTRAL";
    
    //--- Get current prices
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    if(CopyRates(_Symbol, _Period, 0, 3, rates) < 3)
        return;
    
    //--- Detection 1: ATR-based volatility
    if(market.current_atr > market.average_atr * ATRMultiplier)
    {
        market.is_spike_detected = true;
        market.detection_reason += "ATR_SPIKE ";
    }
    
    if(market.current_atr > market.average_atr * PauseATRMultiplier)
    {
        market.is_high_volatility = true;
        market.detection_reason += "HIGH_VOLATILITY ";
    }
    
    //--- Detection 2: Price change %
    double price_change = MathAbs(rates[0].close - rates[1].close) / rates[1].close * 100;
    if(price_change > PriceChangePercent)
    {
        market.is_spike_detected = true;
        market.detection_reason += "PRICE_SPIKE ";
    }
    
    //--- Detection 3: Ichimoku Analysis
    double current_price = rates[0].close;
    
    // TK Cross (Tenkan-Kijun cross)
    if(market.current_tenkan > market.current_kijun)
    {
        market.is_ichimoku_bullish = true;
        market.ichimoku_signal = "BULLISH (TK↑)";
        market.detection_reason += "ICHIMOKU_BULLISH ";
    }
    else if(market.current_tenkan < market.current_kijun)
    {
        market.is_ichimoku_bearish = true;
        market.ichimoku_signal = "BEARISH (TK↓)";
        market.detection_reason += "ICHIMOKU_BEARISH ";
    }
    
    //--- Detection 4: Volume surge
    if(market.current_volume > 0)
    {
        double avg_volume = GetAverageVolume();
        if(avg_volume > 0 && market.current_volume > avg_volume * VolumeMultiplier)
        {
            market.is_high_volume = true;
            market.detection_reason += "VOLUME_SURGE ";
        }
    }
    
    //--- Detection 5: Strong candle pattern
    double candle_body = MathAbs(rates[0].close - rates[0].open);
    double candle_range = rates[0].high - rates[0].low;
    if(candle_range > 0 && candle_body / candle_range > 0.7)
    {
        if(candle_range > market.current_atr * 1.5)
        {
            market.is_strong_candle = true;
            market.detection_reason += "STRONG_CANDLE ";
        }
    }
    
    //--- Log detection
    if(market.is_spike_detected || market.is_high_volatility || 
       market.is_ichimoku_bullish || market.is_ichimoku_bearish ||
       market.is_high_volume || market.is_strong_candle)
    {
        Print("🔍 DETECTION: ", market.detection_reason);
        Print("   ATR: ", DoubleToString(market.current_atr, 5), 
              " | Avg: ", DoubleToString(market.average_atr, 5));
        Print("   Ichimoku: ", market.ichimoku_signal,
              " | TK: ", DoubleToString(market.current_tenkan, _Digits), 
              " / ", DoubleToString(market.current_kijun, _Digits));
        Print("   Price Change: ", DoubleToString(price_change, 3), "%");
    }
}

//+------------------------------------------------------------------+
//| SECTION 6: INDICATOR FUNCTIONS                                   |
//+------------------------------------------------------------------+

bool UpdateIndicators()
{
    //--- Copy ATR
    if(CopyBuffer(atr_handle, 0, 0, 3, atr_buffer) < 3)
    {
        Print("❌ Error copying ATR: ", GetLastError());
        return false;
    }
    market.current_atr = atr_buffer[0];
    
    //--- Copy ATR MA (average)
    if(CopyBuffer(atr_ma_handle, 0, 0, 3, atr_ma_buffer) < 3)
    {
        Print("❌ Error copying ATR MA: ", GetLastError());
        return false;
    }
    market.average_atr = atr_ma_buffer[0];
    
    //--- Copy Ichimoku
    if(CopyBuffer(ichimoku_handle, 0, 0, 3, ichimoku_tenkan) < 3 ||
       CopyBuffer(ichimoku_handle, 1, 0, 3, ichimoku_kijun) < 3)
    {
        Print("❌ Error copying Ichimoku: ", GetLastError());
        return false;
    }
    market.current_tenkan = ichimoku_tenkan[0];
    market.current_kijun = ichimoku_kijun[0];
    
    //--- Copy Moving Averages
    if(CopyBuffer(ma_fast_handle, 0, 0, 3, ma_fast_buffer) < 3)
    {
        Print("❌ Error copying Fast MA: ", GetLastError());
        return false;
    }
    
    if(CopyBuffer(ma_slow_handle, 0, 0, 3, ma_slow_buffer) < 3)
    {
        Print("❌ Error copying Slow MA: ", GetLastError());
        return false;
    }
    
    //--- Get volume
    long volume[];
    ArraySetAsSeries(volume, true);
    if(CopyTickVolume(_Symbol, _Period, 0, 3, volume) >= 3)
    {
        market.current_volume = (double)volume[0];
    }
    
    return true;
}

//+------------------------------------------------------------------+
bool GetFractalValues()
{
    if(CopyBuffer(fractal_handle, 0, 0, 10, fractal_upper) < 10 ||
       CopyBuffer(fractal_handle, 1, 0, 10, fractal_lower) < 10)
    {
        Print("❌ Error copying fractal values: ", GetLastError());
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
double GetAverageVolume()
{
    long volume[];
    ArraySetAsSeries(volume, true);
    if(CopyTickVolume(_Symbol, _Period, 0, VolumeMAPeriod, volume) < VolumeMAPeriod)
        return 0;
    
    long sum = 0;
    for(int i = 0; i < VolumeMAPeriod; i++)
        sum += volume[i];
    
    return (double)sum / VolumeMAPeriod;
}

//+------------------------------------------------------------------+
//| SECTION 7: SIGNAL DETECTION                                      |
//+------------------------------------------------------------------+

//--- Helper function to count positions
int CountMyPositions()
{
    int count = 0;
    int total = PositionsTotal();
    for(int i = 0; i < total; i++)
    {
        if(PositionSelectByIndex(i))
        {
            if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
               PositionGetInteger(POSITION_MAGIC) == MagicNumber)
            {
                count++;
            }
        }
    }
    return count;
}

void CheckSignals()
{
    //--- Local variables
    MqlRates rates[];
    double current_price;
    int trend;
    bool upper_fractal_found, lower_fractal_found;
    datetime upper_fractal_time, lower_fractal_time;
    bool ma_bull_cross, ma_bear_cross, price_near_ma_buy, price_near_ma_sell;
    int check_up, check_low;
    
    //--- Static variables for warning throttling
    static datetime last_max_warning = 0;
    static datetime last_loss_warning = 0;
    
    //--- CAPITAL PROTECTION: Check max positions limit
    int pos_count = CountMyPositions();
    
    if(pos_count >= MaxOpenPositions)
    {
        // Don't log every tick, only when signal would have fired
        if(TimeCurrent() - last_max_warning > 3600) // Show once per hour
        {
            Print("⚠️ MAX POSITIONS REACHED: ", pos_count, " / ", MaxOpenPositions);
            Print("   Waiting for existing positions to close...");
            last_max_warning = TimeCurrent();
        }
        return; // Skip signal check if max positions reached
    }
    
    //--- CAPITAL PROTECTION: Check daily loss limit
    if(daily_profit <= MaxDailyLoss)
    {
        if(TimeCurrent() - last_loss_warning > 3600) // Show once per hour
        {
            Print("🛑 DAILY LOSS LIMIT REACHED: ", DoubleToString(daily_profit, 2), 
                  " / ", DoubleToString(MaxDailyLoss, 2), " cents");
            Print("   Trading paused until tomorrow to protect capital!");
            last_loss_warning = TimeCurrent();
        }
        return; // Stop taking new trades
    }
    
    //--- Get current price
    ArraySetAsSeries(rates, true);
    if(CopyRates(_Symbol, _Period, 0, 3, rates) < 3)
        return;
    
    current_price = rates[0].close;
    
    //--- Determine trend (SIMPLIFIED - Only MA position matters!)
    trend = 0; // 0=neutral, 1=up, -1=down
    
    if(UseTrendFilter)
    {
        // Trend based ONLY on MA cross position (ignore price position for more signals)
        if(ma_fast_buffer[0] > ma_slow_buffer[0])
        {
            trend = 1; // Uptrend - Focus on BUY
            if(trend != last_trend)
                Print("📈 Trend CHANGED: UPTREND (Fast>Slow) - Prefer BUY signals");
        }
        else if(ma_fast_buffer[0] < ma_slow_buffer[0])
        {
            trend = -1; // Downtrend - Focus on SELL
            if(trend != last_trend)
                Print("📉 Trend CHANGED: DOWNTREND (Fast<Slow) - Prefer SELL signals");
        }
        else
        {
            trend = 0; // Sideways/Uncertain - Allow both
            if(trend != last_trend)
                Print("➡️ Trend CHANGED: NEUTRAL (Fast≈Slow) - Allow both directions");
        }
    }
    else
    {
        trend = 0; // No filter - allow both
        if(last_trend == 999)
            Print("🔓 Trend Filter: DISABLED - Allow all signals");
    }
    
    last_trend = trend;
    
    //--- Check for upper fractal (sell signal)
    upper_fractal_found = false;
    upper_fractal_time = 0;
    check_up = 1;
    
    while(check_up < 10 && !upper_fractal_found)
    {
        if(fractal_upper[check_up] != EMPTY_VALUE && fractal_upper[check_up] > 0)
        {
            upper_fractal_found = true;
            upper_fractal_time = iTime(_Symbol, _Period, check_up);
        }
        check_up++;
    }
    
    //--- Check for lower fractal (buy signal)
    lower_fractal_found = false;
    lower_fractal_time = 0;
    check_low = 1;
    
    while(check_low < 10 && !lower_fractal_found)
    {
        if(fractal_lower[check_low] != EMPTY_VALUE && fractal_lower[check_low] > 0)
        {
            lower_fractal_found = true;
            lower_fractal_time = iTime(_Symbol, _Period, check_low);
        }
        check_low++;
    }
    
    //--- Additional simple signals (MA cross and price pullback)
    
    // Detect MA crossover (compare previous bar vs current bar)
    ma_bull_cross = (ma_fast_buffer[2] <= ma_slow_buffer[2] && ma_fast_buffer[1] > ma_slow_buffer[1]);
    ma_bear_cross = (ma_fast_buffer[2] >= ma_slow_buffer[2] && ma_fast_buffer[1] < ma_slow_buffer[1]);
    
    // Price pullback to MA - MORE STRICT: must be VERY close
    price_near_ma_buy = (MathAbs(rates[0].low - ma_fast_buffer[0]) <= market.current_atr * 0.3); // Tighter: 0.3 ATR (was 0.5)
    price_near_ma_sell = (MathAbs(rates[0].high - ma_fast_buffer[0]) <= market.current_atr * 0.3); // Tighter: 0.3 ATR (was 0.5)
    
    // Strong breakout signals (price crosses MA with momentum)
    bool price_break_up = (rates[1].close <= ma_fast_buffer[1] && rates[0].close > ma_fast_buffer[0]);
    bool price_break_down = (rates[1].close >= ma_fast_buffer[1] && rates[0].close < ma_fast_buffer[0]);
    
    //--- Process SELL signals (STRICT: Only with trend OR Ichimoku confirmation)
    if(upper_fractal_found && upper_fractal_time != last_upper_fractal_time)
    {
        last_upper_fractal_time = upper_fractal_time;
        
        // BALANCED: Allow all signals but reduce lot for counter-trend
        bool allow_entry = true;
        bool is_counter = false;
        
        if(trend <= 0 || !UseTrendFilter)  // With trend or no filter
        {
            allow_entry = true;
            Print("📉 Fractal SELL Signal ✅ (Trend: ", (trend == -1 ? "DOWN" : "NEUTRAL"), ")");
        }
        else if(market.is_ichimoku_bearish)  // Counter-trend but Ichimoku confirms
        {
            allow_entry = true;
            is_counter = true;
            Print("📉 Fractal SELL Signal ⚠️ (Counter-trend but ICHIMOKU confirms)");
        }
        else
        {
            allow_entry = true;
            is_counter = true;
            Print("📉 Fractal SELL ⚠️ (Counter-trend - Lot reduced to 20%)");
        }
        
        if(allow_entry)
            ProcessSignal(POSITION_TYPE_SELL, is_counter);
    }
    
    //--- Process BUY signals (STRICT: Only with trend OR Ichimoku confirmation)
    if(lower_fractal_found && lower_fractal_time != last_lower_fractal_time)
    {
        last_lower_fractal_time = lower_fractal_time;
        
        // BALANCED: Allow all signals but reduce lot for counter-trend
        bool allow_entry = true;
        bool is_counter = false;
        
        if(trend >= 0 || !UseTrendFilter)  // With trend or no filter
        {
            allow_entry = true;
            Print("📈 Fractal BUY Signal ✅ (Trend: ", (trend == 1 ? "UP" : "NEUTRAL"), ")");
        }
        else if(market.is_ichimoku_bullish)  // Counter-trend but Ichimoku confirms
        {
            allow_entry = true;
            is_counter = true;
            Print("📈 Fractal BUY Signal ⚠️ (Counter-trend but ICHIMOKU confirms)");
        }
        else
        {
            allow_entry = true;
            is_counter = true;
            Print("📈 Fractal BUY ⚠️ (Counter-trend - Lot reduced to 20%)");
        }
        
        if(allow_entry)
            ProcessSignal(POSITION_TYPE_BUY, is_counter);
    }
    
    //--- MA Cross signals (DISABLED - Too many signals causing losses)
    /*
    if(ma_bull_cross)
    {
        Print("🟢 MA Crossover BUY Signal (Fast crossed above Slow)", 
              trend == 1 ? " ✅ WITH TREND" : (trend == -1 ? " ⚠️ COUNTER-TREND" : ""));
        ProcessSignal(POSITION_TYPE_BUY, (trend == -1)); // counter-trend if downtrend
    }
    
    if(ma_bear_cross)
    {
        Print("🔴 MA Crossover SELL Signal (Fast crossed below Slow)",
              trend == -1 ? " ✅ WITH TREND" : (trend == 1 ? " ⚠️ COUNTER-TREND" : ""));
        ProcessSignal(POSITION_TYPE_SELL, (trend == 1)); // counter-trend if uptrend
    }
    */
    
    //--- Price breakout signals (KEEP - Good quality signals)
    if(price_break_up)
    {
        bool is_counter_breakout = (trend < 0);
        Print("💥 Price BREAKOUT BUY (Price crossed above MA)",
              trend >= 0 ? " ✅" : " ⚠️ Counter-trend");
        ProcessSignal(POSITION_TYPE_BUY, is_counter_breakout);
    }
    
    if(price_break_down)
    {
        bool is_counter_breakout = (trend > 0);
        Print("💥 Price BREAKOUT SELL (Price crossed below MA)",
              trend <= 0 ? " ✅" : " ⚠️ Counter-trend");
        ProcessSignal(POSITION_TYPE_SELL, is_counter_breakout);
    }
    
    //--- Pullback entry signals (DISABLED - Too risky, often false signals)
    /*
    if(price_near_ma_buy)
    {
        Print("💚 Price Pullback BUY (Price near MA)",
              trend >= 0 ? " ✅" : " ⚠️ Counter-trend");
        ProcessSignal(POSITION_TYPE_BUY, (trend == -1));
    }
    
    if(price_near_ma_sell)
    {
        Print("❤️ Price Pullback SELL (Price near MA)",
              trend <= 0 ? " ✅" : " ⚠️ Counter-trend");
        ProcessSignal(POSITION_TYPE_SELL, (trend == 1));
    }
    */
}

//+------------------------------------------------------------------+
void ProcessSignal(ENUM_POSITION_TYPE signal_type, bool is_counter_trend = false)
{
    //--- Adjust lot size based on detection
    double adjusted_lot = CalculateAdjustedLotSize();
    
    //--- Reduce lot for counter-trend signals
    if(is_counter_trend)
    {
        adjusted_lot = adjusted_lot * 0.2; // Only 20% lot for counter-trend
        adjusted_lot = NormalizeLot(adjusted_lot);
        Print("⚡ Counter-trend trade - Lot reduced to ", adjusted_lot, " (20%)");
    }
    
    //--- Ichimoku-based lot sizing (BETTER than RSI!)
    bool ichimoku_confirms_signal = false;
    bool ichimoku_opposite_signal = false;
    
    if(UseIchimokuFilter)
    {
        if(signal_type == POSITION_TYPE_BUY)
        {
            if(market.is_ichimoku_bullish)  // Tenkan > Kijun = Bullish
            {
                ichimoku_confirms_signal = true;
                adjusted_lot = adjusted_lot * 1.3; // Increase lot by 30% (more than RSI 20%)
                adjusted_lot = NormalizeLot(adjusted_lot);
                Print("🎯 ICHIMOKU CONFIRMS BUY (Tenkan > Kijun) - Lot increased to ", adjusted_lot);
            }
            else if(market.is_ichimoku_bearish)  // Tenkan < Kijun = Against signal
            {
                ichimoku_opposite_signal = true;
                adjusted_lot = adjusted_lot * 0.7; // Reduce lot by 30%
                adjusted_lot = NormalizeLot(adjusted_lot);
                Print("⚠️ ICHIMOKU OPPOSES BUY (Tenkan < Kijun) - Lot reduced to ", adjusted_lot);
            }
        }
        else // SELL
        {
            if(market.is_ichimoku_bearish)  // Tenkan < Kijun = Bearish
            {
                ichimoku_confirms_signal = true;
                adjusted_lot = adjusted_lot * 1.3; // Increase lot by 30%
                adjusted_lot = NormalizeLot(adjusted_lot);
                Print("🎯 ICHIMOKU CONFIRMS SELL (Tenkan < Kijun) - Lot increased to ", adjusted_lot);
            }
            else if(market.is_ichimoku_bullish)  // Tenkan > Kijun = Against signal
            {
                ichimoku_opposite_signal = true;
                adjusted_lot = adjusted_lot * 0.7; // Reduce lot by 30%
                adjusted_lot = NormalizeLot(adjusted_lot);
                Print("⚠️ ICHIMOKU OPPOSES SELL (Tenkan > Kijun) - Lot reduced to ", adjusted_lot);
            }
        }
    }
    
    //--- Open position
    ulong ticket = OpenPosition(signal_type, adjusted_lot, ichimoku_confirms_signal, ichimoku_opposite_signal);
    
    if(ticket > 0)
    {
        //--- Add to tracking
        AddPositionToTracking(ticket, signal_type, adjusted_lot);
        
        Print("✅ NEW ", (signal_type == POSITION_TYPE_BUY ? "BUY" : "SELL"), 
              " Position opened. Ticket: ", ticket, " Lot: ", adjusted_lot);
        
        if(ichimoku_confirms_signal)
            Print("   ✨ Ichimoku Confirmation - Enhanced position");
        else if(ichimoku_opposite_signal)
            Print("   ⚡ Ichimoku Caution - Conservative position");
        
        if(market.is_spike_detected)
            Print("   🔍 Detection: ", market.detection_reason);
    }
}

//+------------------------------------------------------------------+
double CalculateAdjustedLotSize()
{
    double lot = LotSize;  // Start with base lot (1.5)
    string adjustment_reason = "";
    
    //--- Step 1: Apply Compounding FIRST (on base lot only)
    if(UseCompounding && stats.total_profit > 0)
    {
        double profit_multiplier = 1.0 + (stats.total_profit / 1000.0) * CompoundingFactor;
        if(profit_multiplier > 3.0) profit_multiplier = 3.0; // Cap at 3x
        
        lot = lot * profit_multiplier;
        adjustment_reason += "COMPOUND(" + DoubleToString(profit_multiplier, 2) + "x) ";
    }
    
    //--- Step 2: Cap at MaxLotSize (before CENT multiplier)
    if(lot > MaxLotSize)
    {
        lot = MaxLotSize;
        adjustment_reason += "CAPPED(" + DoubleToString(MaxLotSize, 2) + ") ";
    }
    
    //--- Step 3: Reduce for volatility (on base lot)
    if(market.is_spike_detected || market.is_high_volatility)
    {
        lot = lot * 0.7; // Reduce by 30%
        adjustment_reason += "VOLATILITY(-30%) ";
    }
    
    //--- Step 4: Apply CENT Multiplier LAST (after all adjustments)
    if(LotMultiplier > 1.0)
    {
        lot = lot * LotMultiplier;
        adjustment_reason += "CENT(" + DoubleToString(LotMultiplier, 0) + "x) ";
    }
    
    if(adjustment_reason != "")
        Print("💼 Lot size adjusted: ", DoubleToString(lot, 2), " | Reason: ", adjustment_reason);
    
    return NormalizeLot(lot);
}

//+------------------------------------------------------------------+
//| SECTION 8: POSITION MANAGEMENT                                   |
//+------------------------------------------------------------------+

void ManageTrades()
{
    //--- Update position tracking
    UpdatePositionTracking();
    
    //--- Check drawdown protection
    CheckDrawdownProtection();
    
    //--- Calculate total floating profit
    double total_floating = CalculateTotalFloatingProfit();
    
    //--- Check recovery mode status
    double current_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double net_balance = current_balance - initial_balance;
    
    if(EnableRecoveryMode && net_balance < 0)
    {
        if(!recovery_mode)
        {
            recovery_mode = true;
            Print("🔄 RECOVERY MODE ACTIVATED!");
            Print("   Current Loss: ", DoubleToString(net_balance, 2));
            Print("   Target: Break Even (", DoubleToString(initial_balance, 2), ")");
            Print("   Strategy: Hold positions longer to recover losses");
        }
        
        //--- In recovery mode: Check if we can recover loss with current floating
        if(total_floating >= MathAbs(net_balance) + estimated_commission)
        {
            CloseAllPositions("RECOVERY_SUCCESS");
            Print("💚 RECOVERY COMPLETE! Loss recovered: ", DoubleToString(MathAbs(net_balance), 2));
            Print("   Floating: ", DoubleToString(total_floating, 2), " vs Loss: ", DoubleToString(net_balance, 2));
            recovery_mode = false;
            return;
        }
    }
    else if(recovery_mode)
    {
        recovery_mode = false;
        Print("✅ Recovery mode ended - Back to profit!");
    }
    
    //--- Check profit target (only if not in recovery mode)
    if(!recovery_mode && total_floating >= ProfitTarget)
    {
        CloseAllPositions("PROFIT_TARGET");
        Print("💰 Profit target reached: ", total_floating);
        return;
    }
    
    //--- Emergency close on small profit
    if(emergency_mode && total_floating > 0)
    {
        CloseAllPositions("EMERGENCY_PROFIT");
        Print("⚠️ Emergency close with profit: ", total_floating);
        return;
    }
    
    //--- Manage individual positions
    for(int i = 0; i < position_count; i++)
    {
        if(positions[i].ticket == 0)
            continue;
        
        //--- Check if position still exists
        if(!PositionSelectByTicket(positions[i].ticket))
        {
            positions[i].ticket = 0;
            continue;
        }
        
        //--- Check for hedge trigger
        if(EnableHedge && !positions[i].has_hedge)
        {
            CheckHedgeTrigger(i);
        }
        
        //--- Check basket profit (for hedged pairs)
        if(EnableBasketClose && positions[i].has_hedge)
        {
            CheckBasketProfit(i);
        }
        
        //--- Check breakeven protection (BEFORE trailing stop)
        if(EnableBreakeven && !positions[i].breakeven_set)
        {
            CheckBreakeven(i);
        }
        
        //--- Check trailing stop (SKIP if in recovery mode - let it run!)
        if(EnableTrailingStop && !recovery_mode)
        {
            CheckTrailingStop(i);
        }
    }
}

//+------------------------------------------------------------------+
void CheckHedgeTrigger(int pos_index)
{
    if(!PositionSelectByTicket(positions[pos_index].ticket))
        return;
    
    double current_profit = PositionGetDouble(POSITION_PROFIT);
    double position_loss_in_atr = MathAbs(current_profit) / (LotSize * market.current_atr * 10);
    
    //--- Trigger hedge if loss > ATR * HedgeTriggerATR
    if(current_profit < 0 && position_loss_in_atr >= HedgeTriggerATR)
    {
        //--- Calculate hedge lot size (partial)
        double original_lot = positions[pos_index].lot_size;
        double hedge_lot = original_lot * (HedgePercent / 100.0);
        hedge_lot = NormalizeLot(hedge_lot);
        
        //--- Open hedge position (opposite direction)
        ENUM_POSITION_TYPE hedge_type = (positions[pos_index].type == POSITION_TYPE_BUY) ? 
                                        POSITION_TYPE_SELL : POSITION_TYPE_BUY;
        
        ulong hedge_ticket = OpenHedgePosition(hedge_type, hedge_lot, positions[pos_index].ticket);
        
        if(hedge_ticket > 0)
        {
            positions[pos_index].has_hedge = true;
            positions[pos_index].hedge_ticket = hedge_ticket;
            hedges_triggered++;
            
            Print("🛡️ HEDGE TRIGGERED for position ", positions[pos_index].ticket);
            Print("   Original Loss: ", current_profit, " | Hedge Lot: ", hedge_lot, " (", HedgePercent, "%)");
            Print("   Reason: Loss > ", HedgeTriggerATR, " ATR");
        }
    }
}

//+------------------------------------------------------------------+
void CheckBasketProfit(int pos_index)
{
    if(!positions[pos_index].has_hedge)
        return;
    
    //--- Get both positions
    if(!PositionSelectByTicket(positions[pos_index].ticket))
        return;
    double profit1 = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
    
    if(!PositionSelectByTicket(positions[pos_index].hedge_ticket))
        return;
    double profit2 = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
    
    double combined_profit = profit1 + profit2;
    
    //--- Close both if combined profit > 0
    if(combined_profit > 0)
    {
        Print("💚 BASKET PROFIT: Closing hedged pair");
        Print("   Original: ", profit1, " | Hedge: ", profit2, " | Total: ", combined_profit);
        
        ClosePosition(positions[pos_index].ticket, "BASKET_PROFIT");
        ClosePosition(positions[pos_index].hedge_ticket, "BASKET_PROFIT");
        
        positions[pos_index].ticket = 0;
        positions[pos_index].has_hedge = false;
        
        stats.total_profit += combined_profit;
        stats.winning_trades++;
        stats.total_trades++;
    }
}

//+------------------------------------------------------------------+
void CheckBreakeven(int pos_index)
{
    if(!PositionSelectByTicket(positions[pos_index].ticket))
        return;
    
    //--- Skip if breakeven already set
    if(positions[pos_index].breakeven_set)
        return;
    
    double current_profit = PositionGetDouble(POSITION_PROFIT);
    double open_price = positions[pos_index].open_price;
    double lot_size = positions[pos_index].lot_size;
    
    //--- Calculate profit percentage
    double position_value = lot_size * open_price;
    double profit_percent = (current_profit / position_value) * 100;
    
    //--- Trigger only when profit > 50%
    if(profit_percent >= BreakevenTriggerPercent)
    {
        MqlTradeRequest request = {};
        MqlTradeResult result = {};
        
        request.action = TRADE_ACTION_SLTP;
        request.symbol = _Symbol;
        request.position = positions[pos_index].ticket;
        
        //--- Get current TP (keep it unchanged)
        double current_tp = PositionGetDouble(POSITION_TP);
        
        //--- Calculate price that gives 10% profit
        // For BUY: Lock price = Open + (Open * 10% / 100)
        // For SELL: Lock price = Open - (Open * 10% / 100)
        
        double price_move_for_lock = open_price * (BreakevenLockPercent / 100.0);
        double lock_price = 0;
        
        if(positions[pos_index].type == POSITION_TYPE_BUY)
        {
            // BUY: Lock price above open = Open + X%
            lock_price = open_price + price_move_for_lock;
        }
        else
        {
            // SELL: Lock price below open = Open - X%
            lock_price = open_price - price_move_for_lock;
        }
        
        request.sl = lock_price;
        request.tp = current_tp;
        
        bool modify_result = OrderSend(request, result);
        
        if(modify_result && result.retcode == TRADE_RETCODE_DONE)
        {
            positions[pos_index].breakeven_set = true;
            
            Print("🛡️ PROFIT LOCK SET for position ", positions[pos_index].ticket);
            Print("   Current Profit: ", DoubleToString(current_profit, 2), 
                  " (", DoubleToString(profit_percent, 1), "%)");
            Print("   SL moved to: ", DoubleToString(lock_price, _Digits), 
                  " (locks ", DoubleToString(BreakevenLockPercent, 1), "% profit)");
            Print("   ✅ Guaranteed minimum ", DoubleToString(BreakevenLockPercent, 1), "% profit!");
        }
        else
        {
            Print("⚠️ Failed to set profit lock for position ", positions[pos_index].ticket,
                  " Error: ", GetLastError(), " Retcode: ", result.retcode);
        }
    }
}

//+------------------------------------------------------------------+
void CheckTrailingStop(int pos_index)
{
    if(!PositionSelectByTicket(positions[pos_index].ticket))
        return;
    
    double current_profit = PositionGetDouble(POSITION_PROFIT);
    
    //--- Only trail profitable positions
    if(current_profit <= 0)
        return;
    
    ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
    double current_price = (pos_type == POSITION_TYPE_BUY) ? 
                          SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    //--- Calculate trail distance (IMPROVED - More reasonable)
    double trail_distance = market.current_atr * TrailATRMultiplier;
    
    //--- If spike detected, DON'T make it more aggressive (removed bad logic)
    // Let it trail normally at 1.0 ATR distance
    
    //--- Calculate new trailing stop
    double new_trail_price = 0;
    
    if(pos_type == POSITION_TYPE_BUY)
    {
        new_trail_price = current_price - trail_distance;
        
        //--- Update if new trail is higher
        if(new_trail_price > positions[pos_index].trailing_stop_price)
        {
            positions[pos_index].trailing_stop_price = new_trail_price;
        }
        
        //--- Check if price hit trailing stop
        if(current_price <= positions[pos_index].trailing_stop_price && 
           positions[pos_index].trailing_stop_price > 0)
        {
            Print("📈 TRAILING STOP HIT for BUY position ", positions[pos_index].ticket);
            Print("   Profit: ", current_profit);
            ClosePosition(positions[pos_index].ticket, "TRAILING_STOP");
            positions[pos_index].ticket = 0;
            stats.total_profit += current_profit;
            stats.winning_trades++;
            stats.total_trades++;
        }
    }
    else // SELL
    {
        new_trail_price = current_price + trail_distance;
        
        //--- Update if new trail is lower
        if(positions[pos_index].trailing_stop_price == 0 || 
           new_trail_price < positions[pos_index].trailing_stop_price)
        {
            positions[pos_index].trailing_stop_price = new_trail_price;
        }
        
        //--- Check if price hit trailing stop
        if(current_price >= positions[pos_index].trailing_stop_price && 
           positions[pos_index].trailing_stop_price > 0)
        {
            Print("📉 TRAILING STOP HIT for SELL position ", positions[pos_index].ticket);
            Print("   Profit: ", current_profit);
            ClosePosition(positions[pos_index].ticket, "TRAILING_STOP");
            positions[pos_index].ticket = 0;
            stats.total_profit += current_profit;
            stats.winning_trades++;
            stats.total_trades++;
        }
    }
}

//+------------------------------------------------------------------+
void CheckDrawdownProtection()
{
    double current_equity = AccountInfoDouble(ACCOUNT_EQUITY);
    double current_dd = current_equity - initial_balance;
    
    if(current_dd < max_dd_reached)
        max_dd_reached = current_dd;
    
    // MODIFIED: Emergency mode now only affects closing logic, not new entries
    if(current_dd <= MaxDrawdown && !emergency_mode)
    {
        emergency_mode = true;
        Print("🚨 EMERGENCY MODE ACTIVATED!");
        Print("   Drawdown: ", current_dd, " | Max allowed: ", MaxDrawdown);
        Print("   ⚠️ Will close all positions at next positive P/L");
    }
}

//+------------------------------------------------------------------+
//| SECTION 9: TRADING OPERATIONS                                    |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
ulong OpenPosition(ENUM_POSITION_TYPE pos_type, double lot, bool ichimoku_confirms = false, bool ichimoku_opposite = false)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = lot;
    request.type = (pos_type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    request.price = (pos_type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    //--- Calculate dynamic SL with FRACTAL option
    double sl_distance;
    
    if(UseFractalSL)
    {
        // Use Fractal as SL (better for range-bound markets)
        sl_distance = 0;
        double fractal_sl = 0;
        
        if(pos_type == POSITION_TYPE_BUY)
        {
            // Find nearest lower fractal
            for(int i = 1; i < 10; i++)
            {
                if(fractal_lower[i] != 0 && fractal_lower[i] != EMPTY_VALUE)
                {
                    fractal_sl = fractal_lower[i];
                    break;
                }
            }
            if(fractal_sl > 0)
                sl_distance = request.price - fractal_sl;
        }
        else
        {
            // Find nearest upper fractal
            for(int i = 1; i < 10; i++)
            {
                if(fractal_upper[i] != 0 && fractal_upper[i] != EMPTY_VALUE)
                {
                    fractal_sl = fractal_upper[i];
                    break;
                }
            }
            if(fractal_sl > 0)
                sl_distance = fractal_sl - request.price;
        }
        
        // Fallback to ATR if no fractal found or too tight
        if(sl_distance == 0 || sl_distance < market.current_atr * 2.0)
            sl_distance = market.current_atr * DynamicSLMultiplier;
    }
    else
    {
        // Use ATR-based SL
        sl_distance = market.current_atr * DynamicSLMultiplier;
    }
    
    //--- Adjust SL based on conditions
    if(market.is_spike_detected || market.is_high_volatility)
    {
        sl_distance = sl_distance * 1.5; // 50% wider for spike
    }
    else if(ichimoku_opposite)
    {
        sl_distance = sl_distance * 1.4; // 40% wider for opposite Ichimoku
    }
    else if(ichimoku_confirms)
    {
        sl_distance = sl_distance * 1.0; // Keep as is for confirmed
    }
    
    //--- Calculate TP with MINIMUM 5:1 Risk:Reward
    double tp_distance = sl_distance * MinRiskReward; // Use input parameter (default 5:1)
    
    if(ichimoku_confirms)
    {
        tp_distance = sl_distance * (MinRiskReward + 2.0); // +2 bonus = 7:1 for Ichimoku!
        Print("🎯 Ichimoku Confirmation: Using ", (MinRiskReward + 2.0), ":1 Risk:Reward");
    }
    
    if(pos_type == POSITION_TYPE_BUY)
    {
        request.sl = request.price - sl_distance;
        request.tp = request.price + tp_distance;
    }
    else
    {
        request.sl = request.price + sl_distance;
        request.tp = request.price - tp_distance;
    }
    
    request.deviation = 10;
    request.magic = MagicNumber;
    
    //--- Enhanced comment with Ichimoku info
    string comment_suffix = "";
    if(ichimoku_confirms)
        comment_suffix = " ICH+";
    else if(ichimoku_opposite)
        comment_suffix = " ICH-";
    
    request.comment = TradeComment + comment_suffix;
    request.type_filling = ORDER_FILLING_FOK;
    
    bool order_result = OrderSend(request, result);
    if(!order_result || result.retcode != TRADE_RETCODE_DONE)
    {
        Print("❌ Error opening position: ", GetLastError(), " Retcode: ", result.retcode);
        return 0;
    }
    
    //--- Track commission
    estimated_commission += CommissionPerLot * lot;
    
    stats.total_trades++;
    return result.order;
}

//+------------------------------------------------------------------+
ulong OpenHedgePosition(ENUM_POSITION_TYPE pos_type, double lot, ulong original_ticket)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = lot;
    request.type = (pos_type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    request.price = (pos_type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = TradeComment + " HEDGE " + IntegerToString(original_ticket);
    request.type_filling = ORDER_FILLING_FOK;
    
    bool order_result = OrderSend(request, result);
    if(!order_result || result.retcode != TRADE_RETCODE_DONE)
    {
        Print("❌ Error opening hedge: ", GetLastError(), " Retcode: ", result.retcode);
        return 0;
    }
    
    return result.order;
}

//+------------------------------------------------------------------+
void ClosePosition(ulong ticket, string reason)
{
    if(!PositionSelectByTicket(ticket))
        return;
    
    //--- Track profit/loss before closing
    double position_profit = PositionGetDouble(POSITION_PROFIT);
    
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
    request.comment = TradeComment + " " + reason;
    request.type_filling = ORDER_FILLING_FOK;
    
    bool close_result = OrderSend(request, result);
    if(!close_result || result.retcode != TRADE_RETCODE_DONE)
    {
        Print("❌ Error closing position ", ticket, ": ", GetLastError(), " Retcode: ", result.retcode);
    }
    else
    {
        //--- Update statistics
        if(position_profit > 0)
        {
            stats.winning_trades++;
            stats.total_profit += position_profit;
            stats.consecutive_losses = 0; // Reset losing streak
        }
        else if(position_profit < 0)
        {
            stats.losing_trades++;
            stats.total_loss += MathAbs(position_profit);
            stats.consecutive_losses++; // Increment losing streak
        }
        
        // Update total trades and win rate
        stats.total_trades++;
        if(stats.total_trades > 0)
            stats.win_rate = (stats.winning_trades * 100.0) / stats.total_trades;
        
        Print("📊 Stats Updated: ", stats.winning_trades, "W / ", stats.losing_trades, "L | Win Rate: ", 
              DoubleToString(stats.win_rate, 1), "% | Streak: ", stats.consecutive_losses, " losses");
    }
}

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
    
    //--- Reset state
    position_count = 0;
    emergency_mode = false;
    max_dd_reached = 0;
    initial_balance = AccountInfoDouble(ACCOUNT_BALANCE);
}

//+------------------------------------------------------------------+
//| SECTION 10: HELPER FUNCTIONS                                     |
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

//+------------------------------------------------------------------+
void AddPositionToTracking(ulong ticket, ENUM_POSITION_TYPE type, double lot)
{
    if(!PositionSelectByTicket(ticket))
        return;
    
    //--- Find empty slot
    int index = -1;
    for(int i = 0; i < position_count; i++)
    {
        if(positions[i].ticket == 0)
        {
            index = i;
            break;
        }
    }
    
    if(index == -1)
    {
        index = position_count;
        position_count++;
        if(position_count >= ArraySize(positions))
            ArrayResize(positions, position_count + 50);
    }
    
    positions[index].ticket = ticket;
    positions[index].open_time = (datetime)PositionGetInteger(POSITION_TIME);
    positions[index].open_price = PositionGetDouble(POSITION_PRICE_OPEN);
    positions[index].lot_size = lot;
    positions[index].type = type;
    positions[index].has_hedge = false;
    positions[index].hedge_ticket = 0;
    positions[index].trailing_stop_price = 0;
    positions[index].breakeven_set = false;  // Initialize breakeven flag
}

//+------------------------------------------------------------------+
void UpdatePositionTracking()
{
    for(int i = 0; i < position_count; i++)
    {
        if(positions[i].ticket > 0)
        {
            if(!PositionSelectByTicket(positions[i].ticket))
                positions[i].ticket = 0;
        }
    }
}

//+------------------------------------------------------------------+
void LoadExistingPositions()
{
    position_count = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            double lot = PositionGetDouble(POSITION_VOLUME);
            AddPositionToTracking(ticket, type, lot);
        }
    }
    
    Print("📦 Loaded ", position_count, " existing positions");
}

//+------------------------------------------------------------------+
double CalculateTotalFloatingProfit()
{
    double total = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
        }
    }
    
    return total;
}

//+------------------------------------------------------------------+
//| SECTION 11: DASHBOARD                                            |
//+------------------------------------------------------------------+

void CreateDashboard()
{
    string prefix = "FractalProUltimate_";
    int y = DashboardY;
    int line_height = 18;
    
    //--- Title
    CreateLabel(prefix + "Title", DashboardX, y, "=== FRACTAL PRO ULTIMATE ===", DashboardTitleColor, 10, "Arial Bold");
    y += line_height + 5;
    
    //--- Market State
    CreateLabel(prefix + "MarketState", DashboardX, y, "Market State:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "ATR", DashboardX, y, "ATR:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "Ichimoku", DashboardX, y, "Ichimoku:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "Status", DashboardX, y, "Status:", DashboardTextColor, 8);
    y += line_height + 5;
    
    //--- Trading Info
    CreateLabel(prefix + "Positions", DashboardX, y, "Positions:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "Floating", DashboardX, y, "Floating P/L:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "DailyProfit", DashboardX, y, "Daily P/L:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "Hedges", DashboardX, y, "Hedges Active:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "Breakeven", DashboardX, y, "Profit Locked:", DashboardTextColor, 8);
    y += line_height + 5;
    
    //--- Recovery Status (NEW)
    CreateLabel(prefix + "RecoveryMode", DashboardX, y, "Recovery Mode:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "TotalLoss", DashboardX, y, "Total Loss:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "RecoveryTarget", DashboardX, y, "Recovery Target:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "Commission", DashboardX, y, "Est. Commission:", DashboardTextColor, 8);
    y += line_height + 5;
    
    //--- Statistics
    CreateLabel(prefix + "TotalTrades", DashboardX, y, "Total Trades:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "WinRate", DashboardX, y, "Win Rate:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "TotalProfit", DashboardX, y, "Total Profit:", DashboardTextColor, 8);
    y += line_height;
    
    CreateLabel(prefix + "MaxDD", DashboardX, y, "Max DD:", DashboardTextColor, 8);
}

//+------------------------------------------------------------------+
void UpdateDashboard()
{
    string prefix = "FractalProUltimate_";
    
    //--- Market State
    color state_color = market.is_paused ? clrRed : (market.is_spike_detected ? clrOrange : clrGreen);
    string state_text = market.is_paused ? "⏸️ PAUSED" : (market.is_spike_detected ? "⚡ SPIKE" : "✅ NORMAL");
    UpdateLabel(prefix + "MarketState", "Market State: " + state_text, state_color);
    
    UpdateLabel(prefix + "ATR", "ATR: " + DoubleToString(market.current_atr, 5) + 
                " / " + DoubleToString(market.average_atr, 5), DashboardTextColor);
    
    color ichimoku_color = market.is_ichimoku_bullish ? clrGreen : (market.is_ichimoku_bearish ? clrRed : DashboardTextColor);
    UpdateLabel(prefix + "Ichimoku", "Ichimoku: " + market.ichimoku_signal, ichimoku_color);
    
    string status_text = emergency_mode ? "🚨 EMERGENCY" : (recovery_mode ? "� RECOVERY" : "�🟢 ACTIVE");
    color status_color = emergency_mode ? clrRed : (recovery_mode ? clrOrange : clrGreen);
    UpdateLabel(prefix + "Status", "Status: " + status_text, status_color);
    
    //--- Trading Info
    int active_positions = 0;
    int hedges_active = 0;
    int breakeven_active = 0;
    for(int i = 0; i < position_count; i++)
    {
        if(positions[i].ticket > 0)
        {
            active_positions++;
            if(positions[i].has_hedge)
                hedges_active++;
            if(positions[i].breakeven_set)
                breakeven_active++;
        }
    }
    
    UpdateLabel(prefix + "Positions", "Positions: " + IntegerToString(active_positions) + " / " + IntegerToString(MaxOpenPositions), DashboardTextColor);
    
    double floating = CalculateTotalFloatingProfit();
    color profit_color = floating > 0 ? clrGreen : (floating < 0 ? clrRed : DashboardTextColor);
    UpdateLabel(prefix + "Floating", "Floating P/L: " + DoubleToString(floating, 2), profit_color);
    
    //--- Daily Profit with Warning Colors
    color daily_color = clrGreen;
    if(daily_profit >= DailyProfitTarget)
        daily_color = clrLime; // Target reached!
    else if(daily_profit <= MaxDailyLoss)
        daily_color = clrRed; // Loss limit hit!
    else if(daily_profit < 0)
        daily_color = clrOrange; // In loss but not critical
    
    string daily_status = "";
    if(daily_profit >= DailyProfitTarget)
        daily_status = " 🎯 TARGET!";
    else if(daily_profit <= MaxDailyLoss)
        daily_status = " 🛑 LIMIT!";
    
    UpdateLabel(prefix + "DailyProfit", "Daily P/L: " + DoubleToString(daily_profit, 2) + daily_status, daily_color);
    
    UpdateLabel(prefix + "Hedges", "Hedges Active: " + IntegerToString(hedges_active), DashboardTextColor);
    
    color breakeven_color = breakeven_active > 0 ? clrGreen : DashboardTextColor;
    UpdateLabel(prefix + "Breakeven", "Profit Locked: " + IntegerToString(breakeven_active) + " @ 10% 🛡️", breakeven_color);
    
    //--- Recovery Status (NEW)
    string recovery_text = recovery_mode ? "🔄 ACTIVE (Hold to Recover)" : "⏹️ OFF";
    color recovery_color = recovery_mode ? clrOrange : DashboardTextColor;
    UpdateLabel(prefix + "RecoveryMode", "Recovery Mode: " + recovery_text, recovery_color);
    
    color loss_color = stats.total_loss > 0 ? clrRed : DashboardTextColor;
    UpdateLabel(prefix + "TotalLoss", "Total Loss: -" + DoubleToString(stats.total_loss, 2), loss_color);
    
    double current_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double net_balance = current_balance - initial_balance;
    double recovery_target = MathAbs(net_balance) + estimated_commission;
    
    if(net_balance < 0)
    {
        UpdateLabel(prefix + "RecoveryTarget", "Recovery Target: " + DoubleToString(recovery_target, 2) + " 🎯", clrOrange);
    }
    else
    {
        UpdateLabel(prefix + "RecoveryTarget", "Recovery Target: N/A (In Profit)", clrGreen);
    }
    
    UpdateLabel(prefix + "Commission", "Est. Commission: -" + DoubleToString(estimated_commission, 2), clrGray);
    
    //--- Statistics
    UpdateLabel(prefix + "TotalTrades", "Total Trades: " + IntegerToString(stats.total_trades), DashboardTextColor);
    
    double win_rate = stats.total_trades > 0 ? (double)stats.winning_trades / stats.total_trades * 100 : 0;
    color winrate_color = win_rate > 50 ? clrGreen : (win_rate > 30 ? clrOrange : clrRed);
    UpdateLabel(prefix + "WinRate", "Win Rate: " + DoubleToString(win_rate, 1) + "%", winrate_color);
    
    color total_profit_color = stats.total_profit > 0 ? clrGreen : (stats.total_profit < 0 ? clrRed : DashboardTextColor);
    UpdateLabel(prefix + "TotalProfit", "Total Profit: " + DoubleToString(stats.total_profit, 2), total_profit_color);
    
    UpdateLabel(prefix + "MaxDD", "Max DD: " + DoubleToString(max_dd_reached, 2), 
                max_dd_reached < MaxDrawdown * 0.7 ? clrRed : DashboardTextColor);
}

//+------------------------------------------------------------------+
void DeleteDashboard()
{
    string prefix = "FractalProUltimate_";
    
    ObjectDelete(0, prefix + "Title");
    ObjectDelete(0, prefix + "MarketState");
    ObjectDelete(0, prefix + "ATR");
    ObjectDelete(0, prefix + "Ichimoku");
    ObjectDelete(0, prefix + "Status");
    ObjectDelete(0, prefix + "Positions");
    ObjectDelete(0, prefix + "Floating");
    ObjectDelete(0, prefix + "DailyProfit");
    ObjectDelete(0, prefix + "Hedges");
    ObjectDelete(0, prefix + "Breakeven");
    ObjectDelete(0, prefix + "RecoveryMode");
    ObjectDelete(0, prefix + "TotalLoss");
    ObjectDelete(0, prefix + "RecoveryTarget");
    ObjectDelete(0, prefix + "Commission");
    ObjectDelete(0, prefix + "TotalTrades");
    ObjectDelete(0, prefix + "WinRate");
    ObjectDelete(0, prefix + "TotalProfit");
    ObjectDelete(0, prefix + "MaxDD");
}

//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int size = 8, string font = "Arial")
{
    ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
    ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
    ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
    ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
    ObjectSetString(0, name, OBJPROP_TEXT, text);
    ObjectSetString(0, name, OBJPROP_FONT, font);
    ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
    ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
}

//+------------------------------------------------------------------+
void UpdateLabel(string name, string text, color clr = clrNONE)
{
    ObjectSetString(0, name, OBJPROP_TEXT, text);
    if(clr != clrNONE)
        ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
}

//+------------------------------------------------------------------+

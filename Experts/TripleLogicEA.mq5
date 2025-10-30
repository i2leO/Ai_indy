//+------------------------------------------------------------------+
//|                                                TripleLogicEA.mq5 |
//|                        Triple Strategy: LOS + OBR + FVG Scalping |
//|                                                ©2025, Dev CNXs   |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev CNXs"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Triple Logic EA combining:"
#property description "- London Open Liquidity Sweep (LOS)"
#property description "- Order Block Retest (OBR)"
#property description "- Fair Value Gap (FVG) Scalping"

#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+

//--- Symbol & Timeframe
input group "=== Symbol & Timeframe ==="
input string InpSymbol = "";                    // Symbol (empty = current)
input ENUM_TIMEFRAMES TF_Exec = PERIOD_M15;     // Execution Timeframe
input ENUM_TIMEFRAMES TF_HTF = PERIOD_H1;       // Higher Timeframe for Bias

//--- Bias Settings
input group "=== Bias Settings ==="
input int EMAfast = 20;                         // Fast EMA Period
input int EMAslow = 50;                         // Slow EMA Period

//--- Session Times (Broker Server Time)
input group "=== Session Times ==="
input string AsianStart = "07:00";              // Asian Session Start
input string AsianEnd = "13:00";                // Asian Session End
input string LOpen = "14:00";                   // London Open Time
input string LClose = "16:00";                  // London Close Time

//--- Strategy Toggles
input group "=== Strategy Selection ==="
input bool UseLOS = true;                       // Use London Open Sweep
input bool UseOBR = true;                       // Use Order Block Retest
input bool UseFVG = true;                       // Use Fair Value Gap

//--- FVG Settings
input group "=== FVG Settings ==="
input ENUM_TIMEFRAMES FVG_TF = PERIOD_M15;      // FVG Timeframe
input double FVG_MinATR = 0.5;                  // Min FVG Size (ATR multiplier)
input int FVG_EntryMode = 1;                    // Entry Mode (0=front, 1=50%, 2=back)
input int FVG_ExpireBars = 40;                  // FVG Expiration (bars)

//--- Liquidity Trap Filter (NEW)
input group "=== Liquidity Trap Filter ==="
input bool UseLiquidityFilter = true;           // Use Liquidity Trap Detection
input double TrapWickRatio = 0.618;             // Min Wick/Body Ratio (0.618 = Fibonacci)
input int TrapLookback = 3;                     // Bars to check for trap pattern

//--- Order Block Settings
input group "=== Order Block Settings ==="
input double OB_ATR_K = 1.2;                    // OB Displacement (ATR multiplier)
input int OB_Mitigation = 50;                   // OB Mitigation Level (%)
input int OB_ExpireBars = 100;                  // OB Expiration (bars)
input int OB_AllowRetests = 1;                  // Max Retests per OB

//--- Risk Management
input group "=== Risk Management ==="
input double RiskPercent = 0.5;                 // Risk per trade (%)
input double LotMultiplier = 100.0;             // Lot Multiplier for Cent Account (10-100)
input double BreakEvenAtR = 1.0;                // Move to BE at R multiple
input int MaxTradesPerDay = 3;                  // Max trades per day
input int MaxConcurrent = 1;                    // Max concurrent positions
input double MinRR = 1.5;                       // Minimum Risk:Reward ratio
input int MaxSpread = 25;                       // Max spread (points)
input int CooldownBarsAfterLoss = 5;            // Cooldown after loss (bars)

//--- Trade Management
input group "=== Trade Management ==="
input int TrailMode = 1;                        // Trail Mode (0=off, 1=ATR, 2=Step)
input int ATR_Period = 14;                      // ATR Period
input double ATR_Mult = 1.0;                    // ATR Multiplier for Trail
input int StepTrailPoints = 200;                // Step Trail Distance (points)
input bool UsePartialTP = true;                 // Use Partial Take Profit
input double PartialAtR = 1.0;                  // Partial TP at R multiple
input double PartialClosePct = 50.0;            // Partial Close Percentage

//--- Magic Number
input group "=== EA Settings ==="
input int MagicNumber = 777333;                 // Magic Number
input string TradeComment = "TripleLogic";      // Trade Comment

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES & STRUCTURES                                    |
//+------------------------------------------------------------------+

//--- Trade object
CTrade trade;

//--- Zone structure (for OB, FVG, Asian Box)
struct Zone
{
    datetime t0;           // Time of creation
    double lo;             // Low boundary
    double hi;             // High boundary
    int expireBars;        // Bars until expiration
    bool active;           // Is active
    int type;              // Type: 0=OB_BULL, 1=OB_BEAR, 2=FVG_BULL, 3=FVG_BEAR, 4=ASIAN
    int retests;           // Number of retests (for OB)
    double mid;            // Middle level (50%)
};

//--- Signal structure
struct Signal
{
    bool valid;            // Is signal valid
    ENUM_ORDER_TYPE side;  // ORDER_TYPE_BUY or ORDER_TYPE_SELL
    double entry;          // Entry price
    double sl;             // Stop loss
    double tp;             // Take profit
    string tag;            // Signal tag (LOS/OBR/FVG)
    int score;             // Confluence score
};

//--- Arrays for zones
Zone OBs[];              // Order Blocks
Zone FVGs[];             // Fair Value Gaps
Zone AsianBox;           // Asian session box

//--- Indicator handles
int handle_ema_fast_exec;
int handle_ema_slow_exec;
int handle_ema_fast_htf;
int handle_ema_slow_htf;
int handle_atr;

//--- Buffers
double ema_fast_exec[];
double ema_slow_exec[];
double ema_fast_htf[];
double ema_slow_htf[];
double atr_buffer[];

//--- Session time variables
int asian_start_hour, asian_start_min;
int asian_end_hour, asian_end_min;
int london_open_hour, london_open_min;
int london_close_hour, london_close_min;

//--- State tracking
datetime last_bar_time;
datetime last_daily_reset;
int trades_today = 0;
datetime last_loss_time = 0;
bool asian_box_valid = false;

//--- Performance tracking
int total_trades = 0;
int winning_trades = 0;
double total_profit = 0;

//--- Symbol helper macro
#define GET_SYMBOL() ((InpSymbol == "") ? _Symbol : InpSymbol)

//+------------------------------------------------------------------+
//| INITIALIZATION                                                    |
//+------------------------------------------------------------------+

int OnInit()
{
    //--- Set symbol
    trade.SetSymbol(GET_SYMBOL());
    trade.SetExpertMagicNumber(MagicNumber);
    trade.SetDeviationInPoints(10);
    trade.SetTypeFilling(ORDER_FILLING_FOK);
    
    //--- Parse session times
    if(!ParseTime(AsianStart, asian_start_hour, asian_start_min) ||
       !ParseTime(AsianEnd, asian_end_hour, asian_end_min) ||
       !ParseTime(LOpen, london_open_hour, london_open_min) ||
       !ParseTime(LClose, london_close_hour, london_close_min))
    {
        Print("❌ Error parsing session times!");
        return INIT_FAILED;
    }
    
    //--- Initialize arrays
    ArrayResize(OBs, 50);
    ArrayResize(FVGs, 50);
    for(int i = 0; i < 50; i++)
    {
        OBs[i].active = false;
        FVGs[i].active = false;
    }
    
    AsianBox.active = false;
    AsianBox.type = 4; // ASIAN type
    
    ArraySetAsSeries(ema_fast_exec, true);
    ArraySetAsSeries(ema_slow_exec, true);
    ArraySetAsSeries(ema_fast_htf, true);
    ArraySetAsSeries(ema_slow_htf, true);
    ArraySetAsSeries(atr_buffer, true);
    
    //--- Create indicator handles
    handle_ema_fast_exec = iMA(GET_SYMBOL(), TF_Exec, EMAfast, 0, MODE_EMA, PRICE_CLOSE);
    handle_ema_slow_exec = iMA(GET_SYMBOL(), TF_Exec, EMAslow, 0, MODE_EMA, PRICE_CLOSE);
    handle_ema_fast_htf = iMA(GET_SYMBOL(), TF_HTF, EMAfast, 0, MODE_EMA, PRICE_CLOSE);
    handle_ema_slow_htf = iMA(GET_SYMBOL(), TF_HTF, EMAslow, 0, MODE_EMA, PRICE_CLOSE);
    handle_atr = iATR(GET_SYMBOL(), TF_Exec, ATR_Period);
    
    if(handle_ema_fast_exec == INVALID_HANDLE || handle_ema_slow_exec == INVALID_HANDLE ||
       handle_ema_fast_htf == INVALID_HANDLE || handle_ema_slow_htf == INVALID_HANDLE ||
       handle_atr == INVALID_HANDLE)
    {
        Print("❌ Error creating indicator handles: ", GetLastError());
        return INIT_FAILED;
    }
    
    //--- Initialize state
    last_bar_time = iTime(GET_SYMBOL(), TF_Exec, 0);
    last_daily_reset = TimeCurrent();
    
    Print("✅ TripleLogicEA initialized successfully");
    Print("📊 Strategies: LOS=", UseLOS, " OBR=", UseOBR, " FVG=", UseFVG);
    Print("⏰ Asian: ", AsianStart, "-", AsianEnd, " | London: ", LOpen, "-", LClose);
    
    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Release indicators
    if(handle_ema_fast_exec != INVALID_HANDLE) IndicatorRelease(handle_ema_fast_exec);
    if(handle_ema_slow_exec != INVALID_HANDLE) IndicatorRelease(handle_ema_slow_exec);
    if(handle_ema_fast_htf != INVALID_HANDLE) IndicatorRelease(handle_ema_fast_htf);
    if(handle_ema_slow_htf != INVALID_HANDLE) IndicatorRelease(handle_ema_slow_htf);
    if(handle_atr != INVALID_HANDLE) IndicatorRelease(handle_atr);
    
    Print("📊 Final Stats: Trades=", total_trades, " Win=", winning_trades, " Profit=", total_profit);
}

//+------------------------------------------------------------------+
//| MAIN TICK FUNCTION                                                |
//+------------------------------------------------------------------+

void OnTick()
{
    //--- Check for new bar
    datetime current_bar_time = iTime(GET_SYMBOL(), TF_Exec, 0);
    if(current_bar_time == last_bar_time)
    {
        UpdateComment();
        return;
    }
    last_bar_time = current_bar_time;
    
    //--- Daily reset
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    if(dt.hour == 0 && dt.min == 0 && TimeCurrent() - last_daily_reset > 3600)
    {
        trades_today = 0;
        last_daily_reset = TimeCurrent();
        Print("🔄 Daily reset - Trades counter reset");
    }
    
    //--- Update indicators
    if(!UpdateIndicators())
        return;
    
    //--- Check spread
    double spread = (SymbolInfoDouble(GET_SYMBOL(), SYMBOL_ASK) - SymbolInfoDouble(GET_SYMBOL(), SYMBOL_BID)) / _Point;
    if(spread > MaxSpread)
    {
        UpdateComment();
        return;
    }
    
    //--- Update Asian Box
    UpdateAsianBox();
    
    //--- Scan and update zones
    if(UseOBR)
        ScanOrderBlocks();
    
    if(UseFVG)
        ScanFVGs();
    
    //--- Manage existing positions
    ManageOpenPositions();
    
    //--- Check if we can take new trades
    if(!CanTakeNewTrade())
    {
        UpdateComment();
        return;
    }
    
    //--- Get bias
    int bias = BiasHTF();
    
    //--- Detect signals
    Signal sig_los, sig_obr, sig_fvg;
    sig_los.valid = false;
    sig_obr.valid = false;
    sig_fvg.valid = false;
    
    if(UseLOS)
        DetectLOS(sig_los);
    
    if(UseOBR)
        DetectOBR(sig_obr);
    
    if(UseFVG)
        DetectFVG(sig_fvg);
    
    //--- Priority: LOS > OBR > FVG
    Signal final_signal;
    final_signal.valid = false;
    
    if(sig_los.valid)
    {
        final_signal = sig_los;
        final_signal.score = ConfluenceScore(sig_los, bias);
    }
    else if(sig_obr.valid)
    {
        final_signal = sig_obr;
        final_signal.score = ConfluenceScore(sig_obr, bias);
    }
    else if(sig_fvg.valid)
    {
        final_signal = sig_fvg;
        final_signal.score = ConfluenceScore(sig_fvg, bias);
    }
    
    //--- Execute signal if confluence score >= 2
    if(final_signal.valid && final_signal.score >= 2)
    {
        double rr = MathAbs((final_signal.tp - final_signal.entry) / (final_signal.entry - final_signal.sl));
        
        if(rr >= MinRR)
        {
            Print("🎯 SIGNAL: ", final_signal.tag, " | Score: ", final_signal.score, " | RR: ", rr);
            PlaceOrderByRisk(final_signal);
        }
        else
        {
            Print("⚠️ Signal rejected - RR too low: ", rr, " < ", MinRR);
        }
    }
    
    //--- Update comment
    UpdateComment();
}

//+------------------------------------------------------------------+
//| BIAS CALCULATION (HTF)                                            |
//| Returns: +1 (bullish), -1 (bearish), 0 (neutral)                 |
//+------------------------------------------------------------------+

int BiasHTF()
{
    if(CopyBuffer(handle_ema_fast_htf, 0, 0, 3, ema_fast_htf) < 3 ||
       CopyBuffer(handle_ema_slow_htf, 0, 0, 3, ema_slow_htf) < 3)
        return 0;
    
    //--- EMA position
    bool fast_above = ema_fast_htf[0] > ema_slow_htf[0];
    
    //--- EMA slope (fast EMA)
    double slope = ema_fast_htf[0] - ema_fast_htf[2];
    bool slope_up = slope > 0;
    
    //--- Combine conditions
    if(fast_above && slope_up)
        return 1;  // Bullish
    else if(!fast_above && !slope_up)
        return -1; // Bearish
    
    return 0; // Neutral
}

//+------------------------------------------------------------------+
//| UPDATE ASIAN SESSION BOX                                          |
//| Calculates High/Low during Asian session hours                   |
//+------------------------------------------------------------------+

void UpdateAsianBox()
{
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    
    int current_minutes = dt.hour * 60 + dt.min;
    int asian_start_minutes = asian_start_hour * 60 + asian_start_min;
    int asian_end_minutes = asian_end_hour * 60 + asian_end_min;
    
    //--- Check if in Asian session
    bool in_asian = false;
    if(asian_start_minutes < asian_end_minutes)
        in_asian = (current_minutes >= asian_start_minutes && current_minutes < asian_end_minutes);
    else // Cross midnight
        in_asian = (current_minutes >= asian_start_minutes || current_minutes < asian_end_minutes);
    
    if(in_asian)
    {
        //--- Update Asian box
        MqlRates rates[];
        ArraySetAsSeries(rates, true);
        
        if(CopyRates(GET_SYMBOL(), TF_Exec, 0, 50, rates) > 0)
        {
            if(!asian_box_valid)
            {
                AsianBox.hi = rates[0].high;
                AsianBox.lo = rates[0].low;
                AsianBox.t0 = rates[0].time;
                asian_box_valid = true;
            }
            else
            {
                if(rates[0].high > AsianBox.hi) AsianBox.hi = rates[0].high;
                if(rates[0].low < AsianBox.lo) AsianBox.lo = rates[0].low;
            }
            
            AsianBox.mid = (AsianBox.hi + AsianBox.lo) / 2;
            AsianBox.active = true;
        }
    }
    else if(asian_box_valid && current_minutes >= asian_end_minutes)
    {
        //--- Asian session ended - box is ready for LOS detection
        AsianBox.active = true;
    }
}

//+------------------------------------------------------------------+
//| DETECT LONDON OPEN SWEEP (LOS)                                    |
//| Detects sweep above/below Asian box during London session        |
//+------------------------------------------------------------------+

bool DetectLOS(Signal &sig)
{
    if(!AsianBox.active)
        return false;
    
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    
    int current_minutes = dt.hour * 60 + dt.min;
    int london_open_minutes = london_open_hour * 60 + london_open_min;
    int london_close_minutes = london_close_hour * 60 + london_close_min;
    
    //--- Check if in London window
    bool in_london = (current_minutes >= london_open_minutes && current_minutes < london_close_minutes);
    if(!in_london)
        return false;
    
    //--- Get recent bars
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    if(CopyRates(GET_SYMBOL(), TF_Exec, 0, 5, rates) < 5)
        return false;
    
    double current_atr = atr_buffer[0];
    double buffer = current_atr * 0.5;
    
    //--- Check for sweep above Asian high (bearish signal)
    if(rates[1].high > AsianBox.hi + buffer && rates[0].close < AsianBox.hi)
    {
        // Check for liquidity trap confirmation
        if(IsLiquidityTrap(ORDER_TYPE_SELL))
        {
            sig.valid = true;
            sig.side = ORDER_TYPE_SELL;
            sig.entry = rates[0].close;
            sig.sl = rates[1].high + current_atr;
            sig.tp = AsianBox.mid; // First target = Asian mid
            sig.tag = "LOS_SELL";
            
            Print("📉 LOS SELL detected - Sweep above Asian High: ", AsianBox.hi, " + Liquidity Trap ✓");
            return true;
        }
    }
    
    //--- Check for sweep below Asian low (bullish signal)
    if(rates[1].low < AsianBox.lo - buffer && rates[0].close > AsianBox.lo)
    {
        // Check for liquidity trap confirmation
        if(IsLiquidityTrap(ORDER_TYPE_BUY))
        {
            sig.valid = true;
            sig.side = ORDER_TYPE_BUY;
            sig.entry = rates[0].close;
            sig.sl = rates[1].low - current_atr;
            sig.tp = AsianBox.mid; // First target = Asian mid
            sig.tag = "LOS_BUY";
            
            Print("📈 LOS BUY detected - Sweep below Asian Low: ", AsianBox.lo, " + Liquidity Trap ✓");
            return true;
        }
    }
    
    return false;
}

//+------------------------------------------------------------------+
//| SCAN ORDER BLOCKS                                                 |
//| Finds and updates Order Block zones based on displacement        |
//+------------------------------------------------------------------+

void ScanOrderBlocks()
{
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    
    if(CopyRates(GET_SYMBOL(), TF_Exec, 0, 100, rates) < 100)
        return;
    
    double current_atr = atr_buffer[0];
    double displacement_threshold = current_atr * OB_ATR_K;
    
    //--- Scan for displacement moves
    for(int i = 3; i < 50; i++)
    {
        //--- Bullish displacement (strong move up)
        double bullish_move = rates[i-1].close - rates[i+1].low;
        if(bullish_move >= displacement_threshold)
        {
            //--- Last bearish candle before move = Bullish OB
            if(rates[i].close < rates[i].open)
            {
                //--- Check if OB already exists
                bool exists = false;
                for(int j = 0; j < ArraySize(OBs); j++)
                {
                    if(OBs[j].active && OBs[j].type == 0 && 
                       MathAbs(OBs[j].t0 - rates[i].time) < PeriodSeconds(TF_Exec) * 5)
                    {
                        exists = true;
                        break;
                    }
                }
                
                if(!exists)
                {
                    //--- Add new bullish OB
                    int slot = FindEmptySlot(OBs);
                    if(slot >= 0)
                    {
                        OBs[slot].active = true;
                        OBs[slot].type = 0; // Bullish OB
                        OBs[slot].t0 = rates[i].time;
                        OBs[slot].lo = rates[i].low;
                        OBs[slot].hi = rates[i].high;
                        OBs[slot].mid = (rates[i].low + rates[i].high) / 2;
                        OBs[slot].expireBars = OB_ExpireBars;
                        OBs[slot].retests = 0;
                        
                        Print("📦 New Bullish OB created at ", rates[i].time, " | ", OBs[slot].lo, "-", OBs[slot].hi);
                    }
                }
            }
        }
        
        //--- Bearish displacement (strong move down)
        double bearish_move = rates[i+1].high - rates[i-1].close;
        if(bearish_move >= displacement_threshold)
        {
            //--- Last bullish candle before move = Bearish OB
            if(rates[i].close > rates[i].open)
            {
                //--- Check if OB already exists
                bool exists = false;
                for(int j = 0; j < ArraySize(OBs); j++)
                {
                    if(OBs[j].active && OBs[j].type == 1 && 
                       MathAbs(OBs[j].t0 - rates[i].time) < PeriodSeconds(TF_Exec) * 5)
                    {
                        exists = true;
                        break;
                    }
                }
                
                if(!exists)
                {
                    //--- Add new bearish OB
                    int slot = FindEmptySlot(OBs);
                    if(slot >= 0)
                    {
                        OBs[slot].active = true;
                        OBs[slot].type = 1; // Bearish OB
                        OBs[slot].t0 = rates[i].time;
                        OBs[slot].lo = rates[i].low;
                        OBs[slot].hi = rates[i].high;
                        OBs[slot].mid = (rates[i].low + rates[i].high) / 2;
                        OBs[slot].expireBars = OB_ExpireBars;
                        OBs[slot].retests = 0;
                        
                        Print("📦 New Bearish OB created at ", rates[i].time, " | ", OBs[slot].lo, "-", OBs[slot].hi);
                    }
                }
            }
        }
    }
    
    //--- Clean expired OBs
    CleanExpiredZones(OBs);
}

//+------------------------------------------------------------------+
//| DETECT ORDER BLOCK RETEST                                         |
//| Checks for price retesting active OB with confirmation           |
//+------------------------------------------------------------------+

bool DetectOBR(Signal &sig)
{
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    
    if(CopyRates(GET_SYMBOL(), TF_Exec, 0, 5, rates) < 5)
        return false;
    
    double current_price = rates[0].close;
    double current_atr = atr_buffer[0];
    
    //--- Check each active OB
    for(int i = 0; i < ArraySize(OBs); i++)
    {
        if(!OBs[i].active || OBs[i].retests >= OB_AllowRetests)
            continue;
        
        double mitigation_level = 0;
        if(OB_Mitigation == 50)
            mitigation_level = OBs[i].mid;
        else
            mitigation_level = OBs[i].lo + (OBs[i].hi - OBs[i].lo) * (OB_Mitigation / 100.0);
        
        //--- Bullish OB retest (price touches, then closes above)
        if(OBs[i].type == 0)
        {
            if(rates[1].low <= mitigation_level && rates[0].close > OBs[i].mid)
            {
                sig.valid = true;
                sig.side = ORDER_TYPE_BUY;
                sig.entry = rates[0].close;
                sig.sl = OBs[i].lo - current_atr * 0.5;
                sig.tp = rates[0].close + (rates[0].close - sig.sl) * 2.0; // 2R
                sig.tag = "OBR_BUY";
                
                OBs[i].retests++;
                Print("📈 OBR BUY - Bullish OB retest at ", mitigation_level);
                return true;
            }
        }
        
        //--- Bearish OB retest (price touches, then closes below)
        if(OBs[i].type == 1)
        {
            if(rates[1].high >= mitigation_level && rates[0].close < OBs[i].mid)
            {
                sig.valid = true;
                sig.side = ORDER_TYPE_SELL;
                sig.entry = rates[0].close;
                sig.sl = OBs[i].hi + current_atr * 0.5;
                sig.tp = rates[0].close - (sig.sl - rates[0].close) * 2.0; // 2R
                sig.tag = "OBR_SELL";
                
                OBs[i].retests++;
                Print("📉 OBR SELL - Bearish OB retest at ", mitigation_level);
                return true;
            }
        }
    }
    
    return false;
}

//+------------------------------------------------------------------+
//| SCAN FAIR VALUE GAPS                                              |
//| Detects 3-bar FVG patterns and stores active gaps                |
//+------------------------------------------------------------------+

void ScanFVGs()
{
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    
    if(CopyRates(GET_SYMBOL(), FVG_TF, 0, 50, rates) < 50)
        return;
    
    double current_atr = atr_buffer[0];
    double min_gap_size = current_atr * FVG_MinATR;
    
    //--- Scan for FVG patterns (bars 1, 2, 3)
    for(int i = 2; i < 20; i++)
    {
        //--- Bullish FVG: bar[i+1].high < bar[i-1].low
        double bull_gap = rates[i-1].low - rates[i+1].high;
        if(bull_gap >= min_gap_size)
        {
            //--- Check if FVG already exists
            bool exists = false;
            for(int j = 0; j < ArraySize(FVGs); j++)
            {
                if(FVGs[j].active && FVGs[j].type == 2 && 
                   MathAbs(FVGs[j].t0 - rates[i].time) < PeriodSeconds(FVG_TF) * 3)
                {
                    exists = true;
                    break;
                }
            }
            
            if(!exists)
            {
                int slot = FindEmptySlot(FVGs);
                if(slot >= 0)
                {
                    FVGs[slot].active = true;
                    FVGs[slot].type = 2; // Bullish FVG
                    FVGs[slot].t0 = rates[i].time;
                    FVGs[slot].lo = rates[i+1].high;
                    FVGs[slot].hi = rates[i-1].low;
                    FVGs[slot].mid = (FVGs[slot].lo + FVGs[slot].hi) / 2;
                    FVGs[slot].expireBars = FVG_ExpireBars;
                    FVGs[slot].retests = 0;
                    
                    Print("💚 Bullish FVG found at ", rates[i].time, " | Gap: ", FVGs[slot].lo, "-", FVGs[slot].hi);
                }
            }
        }
        
        //--- Bearish FVG: bar[i+1].low > bar[i-1].high
        double bear_gap = rates[i+1].low - rates[i-1].high;
        if(bear_gap >= min_gap_size)
        {
            //--- Check if FVG already exists
            bool exists = false;
            for(int j = 0; j < ArraySize(FVGs); j++)
            {
                if(FVGs[j].active && FVGs[j].type == 3 && 
                   MathAbs(FVGs[j].t0 - rates[i].time) < PeriodSeconds(FVG_TF) * 3)
                {
                    exists = true;
                    break;
                }
            }
            
            if(!exists)
            {
                int slot = FindEmptySlot(FVGs);
                if(slot >= 0)
                {
                    FVGs[slot].active = true;
                    FVGs[slot].type = 3; // Bearish FVG
                    FVGs[slot].t0 = rates[i].time;
                    FVGs[slot].lo = rates[i-1].high;
                    FVGs[slot].hi = rates[i+1].low;
                    FVGs[slot].mid = (FVGs[slot].lo + FVGs[slot].hi) / 2;
                    FVGs[slot].expireBars = FVG_ExpireBars;
                    FVGs[slot].retests = 0;
                    
                    Print("❤️ Bearish FVG found at ", rates[i].time, " | Gap: ", FVGs[slot].lo, "-", FVGs[slot].hi);
                }
            }
        }
    }
    
    //--- Clean expired FVGs
    CleanExpiredZones(FVGs);
}

//+------------------------------------------------------------------+
//| DETECT FVG ENTRY                                                  |
//| Checks for price entering FVG at specified entry mode            |
//+------------------------------------------------------------------+

bool DetectFVG(Signal &sig)
{
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    
    if(CopyRates(GET_SYMBOL(), TF_Exec, 0, 3, rates) < 3)
        return false;
    
    double current_price = rates[0].close;
    double current_atr = atr_buffer[0];
    int bias = BiasHTF();
    
    //--- Check each active FVG
    for(int i = 0; i < ArraySize(FVGs); i++)
    {
        if(!FVGs[i].active)
            continue;
        
        double entry_level = 0;
        
        //--- Calculate entry level based on mode
        if(FVG_EntryMode == 0) // Front
            entry_level = (FVGs[i].type == 2) ? FVGs[i].lo : FVGs[i].hi;
        else if(FVG_EntryMode == 1) // 50%
            entry_level = FVGs[i].mid;
        else // Back
            entry_level = (FVGs[i].type == 2) ? FVGs[i].hi : FVGs[i].lo;
        
        //--- Bullish FVG (only if bias allows)
        if(FVGs[i].type == 2 && bias >= 0)
        {
            if(rates[1].low <= entry_level && rates[0].close > entry_level)
            {
                sig.valid = true;
                sig.side = ORDER_TYPE_BUY;
                sig.entry = rates[0].close;
                sig.sl = FVGs[i].lo - current_atr * 0.3;
                sig.tp = rates[0].close + (rates[0].close - sig.sl) * 1.5; // 1.5R
                sig.tag = "FVG_BUY";
                
                FVGs[i].active = false; // Deactivate after entry
                Print("📈 FVG BUY - Price entered bullish gap at ", entry_level);
                return true;
            }
        }
        
        //--- Bearish FVG (only if bias allows)
        if(FVGs[i].type == 3 && bias <= 0)
        {
            if(rates[1].high >= entry_level && rates[0].close < entry_level)
            {
                sig.valid = true;
                sig.side = ORDER_TYPE_SELL;
                sig.entry = rates[0].close;
                sig.sl = FVGs[i].hi + current_atr * 0.3;
                sig.tp = rates[0].close - (sig.sl - rates[0].close) * 1.5; // 1.5R
                sig.tag = "FVG_SELL";
                
                FVGs[i].active = false; // Deactivate after entry
                Print("📉 FVG SELL - Price entered bearish gap at ", entry_level);
                return true;
            }
        }
    }
    
    return false;
}

//+------------------------------------------------------------------+
//| CALCULATE CONFLUENCE SCORE                                        |
//| Evaluates signal quality based on multiple factors               |
//+------------------------------------------------------------------+

int ConfluenceScore(const Signal &s, int bias)
{
    int score = 0;
    
    //--- Strategy weight
    if(StringFind(s.tag, "LOS") >= 0)
        score += 2; // LOS gets +2
    else if(StringFind(s.tag, "OBR") >= 0)
        score += 1; // OBR gets +1
    else if(StringFind(s.tag, "FVG") >= 0)
        score += 1; // FVG gets +1
    
    //--- Bias alignment
    if((s.side == ORDER_TYPE_BUY && bias > 0) || (s.side == ORDER_TYPE_SELL && bias < 0))
        score += 2; // With bias +2
    else if(bias == 0)
        score += 0; // Neutral bias = no penalty/bonus
    else
        score -= 1; // Against bias -1
    
    //--- Spread check
    double spread = (SymbolInfoDouble(GET_SYMBOL(), SYMBOL_ASK) - SymbolInfoDouble(GET_SYMBOL(), SYMBOL_BID)) / _Point;
    if(spread > MaxSpread * 0.8)
        score -= 1; // High spread penalty
    
    return score;
}

//+------------------------------------------------------------------+
//| PLACE ORDER BY RISK                                               |
//| Calculates lot size based on risk % and executes trade           |
//+------------------------------------------------------------------+

bool PlaceOrderByRisk(const Signal &s)
{
    //--- Calculate lot size
    double risk_amount = AccountInfoDouble(ACCOUNT_BALANCE) * (RiskPercent / 100.0);
    double sl_distance = MathAbs(s.entry - s.sl);
    
    double tick_value = SymbolInfoDouble(GET_SYMBOL(), SYMBOL_TRADE_TICK_VALUE);
    double tick_size = SymbolInfoDouble(GET_SYMBOL(), SYMBOL_TRADE_TICK_SIZE);
    double lot_step = SymbolInfoDouble(GET_SYMBOL(), SYMBOL_VOLUME_STEP);
    double min_lot = SymbolInfoDouble(GET_SYMBOL(), SYMBOL_VOLUME_MIN);
    double max_lot = SymbolInfoDouble(GET_SYMBOL(), SYMBOL_VOLUME_MAX);
    
    double sl_in_ticks = sl_distance / tick_size;
    double lot_size = risk_amount / (sl_in_ticks * tick_value);
    
    //--- Apply Cent Account multiplier
    lot_size = lot_size * LotMultiplier;
    
    //--- Normalize lot
    lot_size = MathFloor(lot_size / lot_step) * lot_step;
    if(lot_size < min_lot) lot_size = min_lot;
    if(lot_size > max_lot) lot_size = max_lot;
    
    //--- Execute trade
    bool result = false;
    
    if(s.side == ORDER_TYPE_BUY)
    {
        result = trade.Buy(lot_size, GET_SYMBOL(), 0, s.sl, s.tp, TradeComment + " " + s.tag);
    }
    else if(s.side == ORDER_TYPE_SELL)
    {
        result = trade.Sell(lot_size, GET_SYMBOL(), 0, s.sl, s.tp, TradeComment + " " + s.tag);
    }
    
    if(result)
    {
        trades_today++;
        total_trades++;
        
        Print("✅ Order placed: ", s.tag, " | Lot: ", lot_size, " | Entry: ", s.entry, 
              " | SL: ", s.sl, " | TP: ", s.tp);
        return true;
    }
    else
    {
        Print("❌ Order failed: ", trade.ResultRetcodeDescription());
        return false;
    }
}

//+------------------------------------------------------------------+
//| MANAGE OPEN POSITIONS                                             |
//| Handles BE, trailing, partial TP for all positions               |
//+------------------------------------------------------------------+

void ManageOpenPositions()
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(!PositionSelectByIndex(i)) continue;
        
        if(PositionGetString(POSITION_SYMBOL) != GET_SYMBOL() || 
           PositionGetInteger(POSITION_MAGIC) != MagicNumber)
            continue;
        
        ulong ticket = PositionGetInteger(POSITION_TICKET);
        
        double pos_open = PositionGetDouble(POSITION_PRICE_OPEN);
        double pos_sl = PositionGetDouble(POSITION_SL);
        double pos_tp = PositionGetDouble(POSITION_TP);
        double pos_profit = PositionGetDouble(POSITION_PROFIT);
        ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
        
        double current_price = (pos_type == POSITION_TYPE_BUY) ? 
                               SymbolInfoDouble(GET_SYMBOL(), SYMBOL_BID) : 
                               SymbolInfoDouble(GET_SYMBOL(), SYMBOL_ASK);
        
        double risk_distance = MathAbs(pos_open - pos_sl);
        if(risk_distance == 0) continue;
        
        double current_r = 0;
        if(pos_type == POSITION_TYPE_BUY)
            current_r = (current_price - pos_open) / risk_distance;
        else
            current_r = (pos_open - current_price) / risk_distance;
        
        //--- Break Even
        if(BreakEvenAtR > 0 && current_r >= BreakEvenAtR)
        {
            if((pos_type == POSITION_TYPE_BUY && pos_sl < pos_open) ||
               (pos_type == POSITION_TYPE_SELL && pos_sl > pos_open))
            {
                trade.PositionModify(GET_SYMBOL(), pos_open, pos_tp);
                Print("🛡️ Position ", ticket, " moved to Break Even");
            }
        }
        
        //--- Partial TP
        if(UsePartialTP && current_r >= PartialAtR)
        {
            string comment = PositionGetString(POSITION_COMMENT);
            if(StringFind(comment, "PARTIAL") < 0)
            {
                double current_volume = PositionGetDouble(POSITION_VOLUME);
                double close_volume = current_volume * (PartialClosePct / 100.0);
                double lot_step = SymbolInfoDouble(GET_SYMBOL(), SYMBOL_VOLUME_STEP);
                close_volume = MathFloor(close_volume / lot_step) * lot_step;
                
                if(close_volume >= SymbolInfoDouble(GET_SYMBOL(), SYMBOL_VOLUME_MIN))
                {
                    if(trade.PositionClosePartial(GET_SYMBOL(), close_volume))
                    {
                        Print("💰 Partial TP ", PartialClosePct, "% at ", current_r, "R for ticket ", ticket);
                        
                        // Mark as partial closed (no need to modify after partial close)
                    }
                }
            }
        }
        
        //--- Trailing Stop
        if(TrailMode == 1 && current_r > 0.5) // ATR trailing
        {
            double trail_distance = atr_buffer[0] * ATR_Mult;
            double new_sl = 0;
            
            if(pos_type == POSITION_TYPE_BUY)
            {
                new_sl = current_price - trail_distance;
                if(new_sl > pos_sl && new_sl < current_price)
                    trade.PositionModify(GET_SYMBOL(), new_sl, pos_tp);
            }
            else
            {
                new_sl = current_price + trail_distance;
                if(new_sl < pos_sl && new_sl > current_price)
                    trade.PositionModify(GET_SYMBOL(), new_sl, pos_tp);
            }
        }
        else if(TrailMode == 2 && current_r > 1.0) // Step trailing
        {
            double step_distance = StepTrailPoints * _Point;
            double new_sl = 0;
            
            if(pos_type == POSITION_TYPE_BUY)
            {
                new_sl = current_price - step_distance;
                if(new_sl > pos_sl + step_distance)
                    trade.PositionModify(GET_SYMBOL(), new_sl, pos_tp);
            }
            else
            {
                new_sl = current_price + step_distance;
                if(new_sl < pos_sl - step_distance)
                    trade.PositionModify(GET_SYMBOL(), new_sl, pos_tp);
            }
        }
        
        //--- Track closed position stats
        if(pos_profit != 0)
        {
            if(pos_profit > 0)
            {
                winning_trades++;
                total_profit += pos_profit;
            }
            else
            {
                last_loss_time = TimeCurrent();
                total_profit += pos_profit;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| HELPER FUNCTIONS                                                  |
//+------------------------------------------------------------------+

//--- Check if recent price action shows liquidity trap (rejection)
bool IsLiquidityTrap(ENUM_ORDER_TYPE direction)
{
    if(!UseLiquidityFilter) return false;
    
    MqlRates rates[];
    ArraySetAsSeries(rates, true);
    if(CopyRates(GET_SYMBOL(), TF_Exec, 0, TrapLookback + 1, rates) < TrapLookback + 1)
        return false;
    
    for(int i = 0; i < TrapLookback; i++)
    {
        double body = MathAbs(rates[i].close - rates[i].open);
        double total_range = rates[i].high - rates[i].low;
        
        if(total_range == 0) continue;
        
        if(direction == ORDER_TYPE_BUY)
        {
            // Check for bearish trap (long wick below)
            double lower_wick = MathMin(rates[i].open, rates[i].close) - rates[i].low;
            if(lower_wick / body >= TrapWickRatio && rates[i].close > rates[i].open)
                return true; // Bullish rejection found
        }
        else if(direction == ORDER_TYPE_SELL)
        {
            // Check for bullish trap (long wick above)
            double upper_wick = rates[i].high - MathMax(rates[i].open, rates[i].close);
            if(upper_wick / body >= TrapWickRatio && rates[i].close < rates[i].open)
                return true; // Bearish rejection found
        }
    }
    
    return false;
}

//+------------------------------------------------------------------+
bool ParseTime(string time_str, int &hour, int &minute)
{
    string parts[];
    int count = StringSplit(time_str, ':', parts);
    if(count != 2) return false;
    
    hour = (int)StringToInteger(parts[0]);
    minute = (int)StringToInteger(parts[1]);
    
    return (hour >= 0 && hour < 24 && minute >= 0 && minute < 60);
}

//+------------------------------------------------------------------+
bool UpdateIndicators()
{
    if(CopyBuffer(handle_ema_fast_exec, 0, 0, 3, ema_fast_exec) < 3 ||
       CopyBuffer(handle_ema_slow_exec, 0, 0, 3, ema_slow_exec) < 3 ||
       CopyBuffer(handle_atr, 0, 0, 3, atr_buffer) < 3)
    {
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
bool CanTakeNewTrade()
{
    //--- Check daily limit
    if(trades_today >= MaxTradesPerDay)
        return false;
    
    //--- Check concurrent positions
    int open_count = 0;
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(!PositionSelectByIndex(i)) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == GET_SYMBOL() && 
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
            open_count++;
    }
    
    if(open_count >= MaxConcurrent)
        return false;
    
    //--- Check cooldown after loss
    if(CooldownBarsAfterLoss > 0)
    {
        datetime current_time = iTime(GET_SYMBOL(), TF_Exec, 0);
        int bars_since_loss = (int)((current_time - last_loss_time) / PeriodSeconds(TF_Exec));
        
        if(bars_since_loss < CooldownBarsAfterLoss)
            return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
int FindEmptySlot(Zone &zones[])
{
    for(int i = 0; i < ArraySize(zones); i++)
    {
        if(!zones[i].active)
            return i;
    }
    return -1;
}

//+------------------------------------------------------------------+
void CleanExpiredZones(Zone &zones[])
{
    datetime current_time = iTime(GET_SYMBOL(), TF_Exec, 0);
    
    for(int i = 0; i < ArraySize(zones); i++)
    {
        if(zones[i].active)
        {
            int bars_age = (int)((current_time - zones[i].t0) / PeriodSeconds(TF_Exec));
            if(bars_age >= zones[i].expireBars)
            {
                zones[i].active = false;
            }
        }
    }
}

//+------------------------------------------------------------------+
void UpdateComment()
{
    int bias = BiasHTF();
    string bias_str = (bias > 0) ? "BULLISH 📈" : (bias < 0) ? "BEARISH 📉" : "NEUTRAL ➡️";
    
    int active_obs = 0, active_fvgs = 0;
    for(int i = 0; i < ArraySize(OBs); i++)
        if(OBs[i].active) active_obs++;
    for(int i = 0; i < ArraySize(FVGs); i++)
        if(FVGs[i].active) active_fvgs++;
    
    string asian_status = asian_box_valid ? 
                         StringFormat("H: %.5f | L: %.5f", AsianBox.hi, AsianBox.lo) : 
                         "Not Ready";
    
    string comment = "=== TRIPLE LOGIC EA ===\n";
    comment += "Bias: " + bias_str + "\n";
    comment += "Asian Box: " + asian_status + "\n";
    comment += StringFormat("Active Zones: OB=%d | FVG=%d\n", active_obs, active_fvgs);
    comment += StringFormat("Trades Today: %d/%d\n", trades_today, MaxTradesPerDay);
    comment += StringFormat("Total: %d | Win: %d | Profit: %.2f\n", 
                           total_trades, winning_trades, total_profit);
    comment += "Strategies: ";
    if(UseLOS) comment += "LOS ";
    if(UseOBR) comment += "OBR ";
    if(UseFVG) comment += "FVG ";
    
    Comment(comment);
}

//+------------------------------------------------------------------+
// TODO: Add news filter integration here
// - Connect to economic calendar API
// - Check high-impact news before placing trades
// - Pause trading X minutes before/after major news
//+------------------------------------------------------------------+

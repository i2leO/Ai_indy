//+------------------------------------------------------------------+
//|                                           Ai_Indy_Indicator.mq5 |
//|                           Custom indicator based on Pine Script |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Ai_Indy"
#property link      ""
#property version   "1.00"
#property description "Mutanabby_AI Fresh Algo V24 Indicator"

#property indicator_chart_window
#property indicator_buffers 8
#property indicator_plots   6

//--- Plot settings
#property indicator_label1  "Buy Signal"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrAqua
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#property indicator_label2  "Sell Signal"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrSilver
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

#property indicator_label3  "EMA 150"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrBlue
#property indicator_style3  STYLE_SOLID
#property indicator_width3  1

#property indicator_label4  "EMA 250"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrRed
#property indicator_style4  STYLE_SOLID
#property indicator_width4  1

#property indicator_label5  "Supertrend"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrYellow
#property indicator_style5  STYLE_SOLID
#property indicator_width5  2

#property indicator_label6  "Reversal Dots"
#property indicator_type6   DRAW_ARROW
#property indicator_color6  clrWhite
#property indicator_style6  STYLE_SOLID
#property indicator_width6  1

//--- Input parameters
input group "=== Signal Settings ==="
input bool                InpShowSignals = true;           // Show Signals
input double              InpSensitivity = 2.4;            // Sensitivity
input int                 InpSTuner = 10;                  // Signal Tuner (1-25)
input bool                InpShowTrendCloud = true;        // Show Trend Cloud
input int                 InpMSTuner = 8;                  // Reversal Dot Tuner (2-30)

input group "=== Display Settings ==="
input bool                InpShowEMAs = true;              // Show EMAs
input bool                InpShowReversalDots = true;      // Show Reversal Dots
input bool                InpShowSupertrend = true;        // Show Supertrend

//--- Indicator buffers
double                    BuySignalBuffer[];
double                    SellSignalBuffer[];
double                    EMA150Buffer[];
double                    EMA250Buffer[];
double                    SupertrendBuffer[];
double                    ReversalDotsBuffer[];
double                    TempBuffer1[];
double                    TempBuffer2[];

//--- Global variables
int                       g_ema150_handle;
int                       g_ema250_handle;
int                       g_rsi_handle;
int                       g_atr_handle;
int                       g_macd_handle;

//--- Wavetrend variables for reversal dots
double                    wt1[], wt2[];

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Indicator buffers mapping
    SetIndexBuffer(0, BuySignalBuffer, INDICATOR_DATA);
    SetIndexBuffer(1, SellSignalBuffer, INDICATOR_DATA);
    SetIndexBuffer(2, EMA150Buffer, INDICATOR_DATA);
    SetIndexBuffer(3, EMA250Buffer, INDICATOR_DATA);
    SetIndexBuffer(4, SupertrendBuffer, INDICATOR_DATA);
    SetIndexBuffer(5, ReversalDotsBuffer, INDICATOR_DATA);
    SetIndexBuffer(6, TempBuffer1, INDICATOR_CALCULATIONS);
    SetIndexBuffer(7, TempBuffer2, INDICATOR_CALCULATIONS);
    
    //--- Set array directions
    ArraySetAsSeries(BuySignalBuffer, true);
    ArraySetAsSeries(SellSignalBuffer, true);
    ArraySetAsSeries(EMA150Buffer, true);
    ArraySetAsSeries(EMA250Buffer, true);
    ArraySetAsSeries(SupertrendBuffer, true);
    ArraySetAsSeries(ReversalDotsBuffer, true);
    ArraySetAsSeries(TempBuffer1, true);
    ArraySetAsSeries(TempBuffer2, true);
    
    //--- Set arrow codes
    PlotIndexSetInteger(0, PLOT_ARROW, 233); // Up arrow for buy
    PlotIndexSetInteger(1, PLOT_ARROW, 234); // Down arrow for sell
    PlotIndexSetInteger(5, PLOT_ARROW, 159); // Circle for reversal dots
    
    //--- Initialize indicators
    g_ema150_handle = iMA(_Symbol, _Period, 150, 0, MODE_EMA, PRICE_CLOSE);
    g_ema250_handle = iMA(_Symbol, _Period, 250, 0, MODE_EMA, PRICE_CLOSE);
    g_rsi_handle = iRSI(_Symbol, _Period, 50, PRICE_CLOSE);
    g_atr_handle = iATR(_Symbol, _Period, 14);
    g_macd_handle = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);
    
    //--- Check handles
    if(g_ema150_handle == INVALID_HANDLE || g_ema250_handle == INVALID_HANDLE ||
       g_rsi_handle == INVALID_HANDLE || g_atr_handle == INVALID_HANDLE ||
       g_macd_handle == INVALID_HANDLE)
    {
        Print("Failed to create indicator handles");
        return INIT_FAILED;
    }
    
    //--- Set indicator name
    IndicatorSetString(INDICATOR_SHORTNAME, "Ai_Indy_Indicator");
    
    //--- Set number of decimal places
    IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
    
    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Clean up handles
    if(g_ema150_handle != INVALID_HANDLE) IndicatorRelease(g_ema150_handle);
    if(g_ema250_handle != INVALID_HANDLE) IndicatorRelease(g_ema250_handle);
    if(g_rsi_handle != INVALID_HANDLE) IndicatorRelease(g_rsi_handle);
    if(g_atr_handle != INVALID_HANDLE) IndicatorRelease(g_atr_handle);
    if(g_macd_handle != INVALID_HANDLE) IndicatorRelease(g_macd_handle);
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
    //--- Check for sufficient data
    if(rates_total < 300) return 0;
    
    //--- Set arrays as series
    ArraySetAsSeries(open, true);
    ArraySetAsSeries(high, true);
    ArraySetAsSeries(low, true);
    ArraySetAsSeries(close, true);
    ArraySetAsSeries(time, true);
    
    //--- Calculate start position
    int start = prev_calculated > 0 ? prev_calculated - 1 : 300;
    
    //--- Main calculation loop
    for(int i = start; i < rates_total && !IsStopped(); i++)
    {
        int pos = rates_total - 1 - i;
        
        //--- Initialize buffers
        BuySignalBuffer[pos] = EMPTY_VALUE;
        SellSignalBuffer[pos] = EMPTY_VALUE;
        ReversalDotsBuffer[pos] = EMPTY_VALUE;
        
        //--- Calculate EMAs
        if(InpShowEMAs)
        {
            double ema150[], ema250[];
            if(CopyBuffer(g_ema150_handle, 0, pos, 1, ema150) > 0 && 
               CopyBuffer(g_ema250_handle, 0, pos, 1, ema250) > 0)
            {
                EMA150Buffer[pos] = ema150[0];
                EMA250Buffer[pos] = ema250[0];
            }
        }
        else
        {
            EMA150Buffer[pos] = EMPTY_VALUE;
            EMA250Buffer[pos] = EMPTY_VALUE;
        }
        
        //--- Calculate Supertrend
        if(InpShowSupertrend)
        {
            SupertrendBuffer[pos] = CalculateSupertrend(pos, high, low, close);
        }
        else
        {
            SupertrendBuffer[pos] = EMPTY_VALUE;
        }
        
        //--- Calculate signals
        if(InpShowSignals && pos < rates_total - 2)
        {
            bool buy_signal, sell_signal;
            CalculateSignals(pos, close, buy_signal, sell_signal);
            
            if(buy_signal)
                BuySignalBuffer[pos] = low[pos] - 10 * _Point;
            if(sell_signal)
                SellSignalBuffer[pos] = high[pos] + 10 * _Point;
        }
        
        //--- Calculate reversal dots
        if(InpShowReversalDots && pos < rates_total - 5)
        {
            if(CalculateReversalDots(pos, high, low, close))
            {
                // Check if it's a buy or sell reversal
                double wt1_current = CalculateWT1(pos, close);
                double wt2_current = CalculateWT2(pos, close);
                
                if(wt2_current <= -60 && wt1_current > wt2_current)
                    ReversalDotsBuffer[pos] = low[pos] - 5 * _Point;
                else if(wt2_current >= 60 && wt1_current < wt2_current)
                    ReversalDotsBuffer[pos] = high[pos] + 5 * _Point;
            }
        }
    }
    
    return rates_total;
}

//+------------------------------------------------------------------+
//| Calculate Supertrend                                             |
//+------------------------------------------------------------------+
double CalculateSupertrend(int pos, const double &high[], const double &low[], const double &close[])
{
    static double prev_supertrend = 0;
    static int prev_trend = 0;
    
    if(pos >= ArraySize(high) - 1) return close[pos];
    
    double atr[];
    if(CopyBuffer(g_atr_handle, 0, pos, 1, atr) <= 0) return close[pos];
    
    double hl2 = (high[pos] + low[pos]) / 2;
    double factor = InpSensitivity;
    
    double upper_band = hl2 + (factor * atr[0]);
    double lower_band = hl2 - (factor * atr[0]);
    
    // Adjust bands based on previous values
    if(pos > 0)
    {
        if(lower_band > prev_supertrend || close[pos + 1] < prev_supertrend)
            lower_band = lower_band;
        else
            lower_band = prev_supertrend;
            
        if(upper_band < prev_supertrend || close[pos + 1] > prev_supertrend)
            upper_band = upper_band;
        else
            upper_band = prev_supertrend;
    }
    
    // Determine trend
    int trend = 0;
    if(prev_supertrend == upper_band)
        trend = close[pos] > upper_band ? 1 : -1;
    else
        trend = close[pos] < lower_band ? -1 : 1;
    
    double supertrend = (trend == 1) ? lower_band : upper_band;
    
    prev_supertrend = supertrend;
    prev_trend = trend;
    
    return supertrend;
}

//+------------------------------------------------------------------+
//| Calculate trading signals                                        |
//+------------------------------------------------------------------+
void CalculateSignals(int pos, const double &close[], bool &buy_signal, bool &sell_signal)
{
    buy_signal = false;
    sell_signal = false;
    
    if(pos >= ArraySize(close) - 2) return;
    
    double supertrend_current = SupertrendBuffer[pos];
    double supertrend_prev = SupertrendBuffer[pos + 1];
    
    double ema150[], ema250[], macd_main[], rsi[];
    
    if(CopyBuffer(g_ema150_handle, 0, pos, 2, ema150) <= 0 ||
       CopyBuffer(g_ema250_handle, 0, pos, 2, ema250) <= 0 ||
       CopyBuffer(g_macd_handle, 0, pos, 2, macd_main) <= 0 ||
       CopyBuffer(g_rsi_handle, 0, pos, 2, rsi) <= 0)
        return;
    
    // Trend conditions
    bool bullish_ema = ema150[0] > ema250[0];
    bool bearish_ema = ema150[0] < ema250[0];
    bool macd_bullish = macd_main[0] > 0 && macd_main[0] > macd_main[1];
    bool macd_bearish = macd_main[0] < 0 && macd_main[0] < macd_main[1];
    
    // Signal conditions (simplified from Pine Script)
    bool close_cross_above = close[pos + 1] <= supertrend_prev && close[pos] > supertrend_current;
    bool close_cross_below = close[pos + 1] >= supertrend_prev && close[pos] < supertrend_current;
    
    // Generate signals
    if(close_cross_above && macd_bullish && bullish_ema)
    {
        buy_signal = true;
    }
    
    if(close_cross_below && macd_bearish && bearish_ema)
    {
        sell_signal = true;
    }
}

//+------------------------------------------------------------------+
//| Calculate reversal dots                                          |
//+------------------------------------------------------------------+
bool CalculateReversalDots(int pos, const double &high[], const double &low[], const double &close[])
{
    // Simplified wavetrend calculation for reversal detection
    if(pos >= ArraySize(close) - 10) return false;
    
    double wt1_current = CalculateWT1(pos, close);
    double wt2_current = CalculateWT2(pos, close);
    double wt1_prev = CalculateWT1(pos + 1, close);
    double wt2_prev = CalculateWT2(pos + 1, close);
    
    // Check for crossovers
    bool buy_cross = wt1_prev <= wt2_prev && wt1_current > wt2_current && wt2_current <= -60;
    bool sell_cross = wt1_prev >= wt2_prev && wt1_current < wt2_current && wt2_current >= 60;
    
    return (buy_cross || sell_cross);
}

//+------------------------------------------------------------------+
//| Calculate WT1 (simplified)                                       |
//+------------------------------------------------------------------+
double CalculateWT1(int pos, const double &close[])
{
    if(pos >= ArraySize(close) - 10) return 0;
    
    // Simplified EMA calculation for WT1
    double esa = 0, d = 0;
    int chl_len = 5 * InpMSTuner;
    
    // Calculate ESA (EMA of close)
    for(int i = 0; i < chl_len && pos + i < ArraySize(close); i++)
    {
        esa += close[pos + i];
    }
    esa = esa / MathMin(chl_len, ArraySize(close) - pos);
    
    // Calculate D (EMA of absolute difference)
    for(int i = 0; i < chl_len && pos + i < ArraySize(close); i++)
    {
        d += MathAbs(close[pos + i] - esa);
    }
    d = d / MathMin(chl_len, ArraySize(close) - pos);
    
    // Calculate CI
    double ci = (d > 0) ? (close[pos] - esa) / (0.015 * d) : 0;
    
    return ci; // Simplified WT1
}

//+------------------------------------------------------------------+
//| Calculate WT2 (simplified)                                       |
//+------------------------------------------------------------------+
double CalculateWT2(int pos, const double &close[])
{
    double wt1 = CalculateWT1(pos, close);
    
    // Simple moving average of WT1 for WT2
    double sum = 0;
    int count = 0;
    for(int i = 0; i < 3 && pos + i < ArraySize(close); i++)
    {
        sum += CalculateWT1(pos + i, close);
        count++;
    }
    
    return (count > 0) ? sum / count : wt1;
}

//+------------------------------------------------------------------+
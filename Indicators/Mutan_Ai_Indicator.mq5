//+------------------------------------------------------------------+
//|                                           Mutan_Ai_Indicator.mq5 |
//|                        Converted from Pine Script "Mutanabby_AI" |
//|                                     ©2025, Dev CNXs / ChatGPT    |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev CNXs / ChatGPT"
#property version   "1.01"
#property indicator_chart_window
#property indicator_buffers 6
#property indicator_plots   4

// Plot buffers
#property indicator_label1  "SuperTrend"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrBlue,clrRed
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#property indicator_label2  "Buy Signal"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrLime
#property indicator_width2  4

#property indicator_label3  "Sell Signal"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrRed
#property indicator_width3  4

#property indicator_label4  "SMA Slow"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrMagenta
#property indicator_style4  STYLE_DOT
#property indicator_width4  1

// ====== Inputs ======
input int      Sensitivity     = 4;           // SuperTrend sensitivity (1-20)
input bool     ShowTPSL        = false;       // Show TP/SL Levels
input int      RiskPercent     = 1;           // Risk % for TP/SL calculation
input int      ATRLength       = 11;          // ATR Length for SuperTrend
input int      RSILength       = 14;          // RSI Length for candle coloring

// ====== Buffers ======
double SuperTrendBuffer[];
double SuperTrendColorBuffer[];
double BuySignalBuffer[];
double SellSignalBuffer[];
double SMASlowBuffer[];
double DirectionBuffer[];

// ====== Handles ======
int ATR_Handle;
int SMA_Slow_Handle;

// ====== Global Variables ======
datetime LastSignalTime = 0;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    // Set buffer arrays
    SetIndexBuffer(0, SuperTrendBuffer, INDICATOR_DATA);
    SetIndexBuffer(1, SuperTrendColorBuffer, INDICATOR_COLOR_INDEX);
    SetIndexBuffer(2, BuySignalBuffer, INDICATOR_DATA);
    SetIndexBuffer(3, SellSignalBuffer, INDICATOR_DATA);
    SetIndexBuffer(4, SMASlowBuffer, INDICATOR_DATA);
    SetIndexBuffer(5, DirectionBuffer, INDICATOR_CALCULATIONS);
    
    // Set drawing properties
    PlotIndexSetInteger(1, PLOT_ARROW, 233);  // Up arrow for Buy
    PlotIndexSetInteger(2, PLOT_ARROW, 234);  // Down arrow for Sell
    
    // Initialize indicator handles
    ATR_Handle = iATR(_Symbol, PERIOD_CURRENT, ATRLength);
    SMA_Slow_Handle = iMA(_Symbol, PERIOD_CURRENT, 13, 0, MODE_SMA, PRICE_CLOSE);
    
    if(ATR_Handle == INVALID_HANDLE || SMA_Slow_Handle == INVALID_HANDLE)
    {
        Print("Failed to create indicator handles");
        return(INIT_FAILED);
    }
    
    // Set empty values
    PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    
    // Set indicator name
    IndicatorSetString(INDICATOR_SHORTNAME, "Mutan_AI_Indicator(" + 
                      IntegerToString(Sensitivity) + ")");
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(ATR_Handle != INVALID_HANDLE) IndicatorRelease(ATR_Handle);
    if(SMA_Slow_Handle != INVALID_HANDLE) IndicatorRelease(SMA_Slow_Handle);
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
    if(rates_total < ATRLength + 20) return(0);
    
    int start = MathMax(prev_calculated - 1, ATRLength);
    
    // Get ATR data
    double atr[];
    ArraySetAsSeries(atr, true);
    if(CopyBuffer(ATR_Handle, 0, 0, rates_total, atr) <= 0) return(0);
    
    // Get SMA data
    double sma_slow[];
    ArraySetAsSeries(sma_slow, true);
    if(CopyBuffer(SMA_Slow_Handle, 0, 0, rates_total, sma_slow) <= 0) return(0);
    
    // Calculate SuperTrend
    for(int i = start; i < rates_total; i++)
    {
        int shift = rates_total - 1 - i;
        
        // Basic SuperTrend calculation
        double hl2 = (high[i] + low[i]) / 2.0;
        double factor = Sensitivity;
        double atr_value = (shift < ArraySize(atr)) ? atr[shift] : atr[0];
        
        double upperBand = hl2 + (factor * atr_value);
        double lowerBand = hl2 - (factor * atr_value);
        
        // SuperTrend logic
        if(i > 0)
        {
            double prevClose = close[i-1];
            double prevSuperTrend = SuperTrendBuffer[i-1];
            double prevDirection = DirectionBuffer[i-1];
            
            // Adjust bands
            double prevUpperBand = upperBand;
            double prevLowerBand = lowerBand;
            
            if(i > 1)
            {
                // Get previous bands (simplified)
                double prev_hl2 = (high[i-1] + low[i-1]) / 2.0;
                double prev_atr = (shift+1 < ArraySize(atr)) ? atr[shift+1] : atr[0];
                prevUpperBand = prev_hl2 + (factor * prev_atr);
                prevLowerBand = prev_hl2 - (factor * prev_atr);
            }
            
            if(lowerBand > prevLowerBand || prevClose < prevLowerBand)
                lowerBand = lowerBand;
            else
                lowerBand = prevLowerBand;
                
            if(upperBand < prevUpperBand || prevClose > prevUpperBand)
                upperBand = upperBand;
            else
                upperBand = prevUpperBand;
            
            // Determine direction and SuperTrend value
            double direction = prevDirection;
            
            if(prevSuperTrend == prevUpperBand && close[i] <= upperBand)
            {
                SuperTrendBuffer[i] = upperBand;
                direction = -1;
            }
            else if(prevSuperTrend == prevUpperBand && close[i] > upperBand)
            {
                SuperTrendBuffer[i] = lowerBand;
                direction = 1;
            }
            else if(prevSuperTrend == prevLowerBand && close[i] >= lowerBand)
            {
                SuperTrendBuffer[i] = lowerBand;
                direction = 1;
            }
            else if(prevSuperTrend == prevLowerBand && close[i] < lowerBand)
            {
                SuperTrendBuffer[i] = upperBand;
                direction = -1;
            }
            else
            {
                SuperTrendBuffer[i] = prevSuperTrend;
            }
            
            DirectionBuffer[i] = direction;
            SuperTrendColorBuffer[i] = (direction > 0) ? 0 : 1; // 0=blue, 1=red
        }
        else
        {
            SuperTrendBuffer[i] = lowerBand;
            DirectionBuffer[i] = 1;
            SuperTrendColorBuffer[i] = 0;
        }
        
        // Fill SMA buffer
        if(shift < ArraySize(sma_slow))
            SMASlowBuffer[i] = sma_slow[shift];
    }
    
    // Generate signals
    for(int i = start; i < rates_total; i++)
    {
        BuySignalBuffer[i] = EMPTY_VALUE;
        SellSignalBuffer[i] = EMPTY_VALUE;
        
        if(i < 2) continue;
        
        int shift = rates_total - 1 - i;
        
        // Buy signal: price crosses above SuperTrend and above slow SMA
        bool bullCross = (close[i] > SuperTrendBuffer[i] && close[i-1] <= SuperTrendBuffer[i-1]);
        bool bullSMA = (shift < ArraySize(sma_slow)) ? (close[i] >= sma_slow[shift]) : false;
        
        // Sell signal: price crosses below SuperTrend and below slow SMA  
        bool bearCross = (close[i] < SuperTrendBuffer[i] && close[i-1] >= SuperTrendBuffer[i-1]);
        bool bearSMA = (shift < ArraySize(sma_slow)) ? (close[i] <= sma_slow[shift]) : false;
        
        if(bullCross && bullSMA)
        {
            BuySignalBuffer[i] = low[i] - (30 * _Point);
            
            if(ShowTPSL)
            {
                CreateTPSLLevels(i, true, close[i], low[i], high[i], time[i]);
            }
        }
        
        if(bearCross && bearSMA)
        {
            SellSignalBuffer[i] = high[i] + (30 * _Point);
            
            if(ShowTPSL)
            {
                CreateTPSLLevels(i, false, close[i], low[i], high[i], time[i]);
            }
        }
    }
    
    return(rates_total);
}

//+------------------------------------------------------------------+
//| Create TP/SL Levels                                              |
//+------------------------------------------------------------------+
void CreateTPSLLevels(int bar_index, bool is_buy, double entry_price, 
                     double low_price, double high_price, datetime bar_time)
{
    double atr_buffer[];
    ArraySetAsSeries(atr_buffer, true);
    
    if(CopyBuffer(ATR_Handle, 0, 0, 1, atr_buffer) > 0)
    {
        double atr_risk = atr_buffer[0] * RiskPercent;
        
        if(is_buy)
        {
            double sl_price = low_price - atr_risk;
            double tp1_price = entry_price + (entry_price - sl_price) * 1.0;
            
            // Create text objects for levels
            string entry_name = "Entry_" + TimeToString(bar_time);
            string sl_name = "SL_" + TimeToString(bar_time);
            string tp1_name = "TP1_" + TimeToString(bar_time);
            
            ObjectCreate(0, entry_name, OBJ_TEXT, 0, bar_time, entry_price);
            ObjectSetString(0, entry_name, OBJPROP_TEXT, "ENTRY: " + DoubleToString(entry_price, _Digits));
            ObjectSetInteger(0, entry_name, OBJPROP_COLOR, clrCyan);
            ObjectSetInteger(0, entry_name, OBJPROP_FONTSIZE, 8);
            
            ObjectCreate(0, sl_name, OBJ_TEXT, 0, bar_time, sl_price);
            ObjectSetString(0, sl_name, OBJPROP_TEXT, "SL: " + DoubleToString(sl_price, _Digits));
            ObjectSetInteger(0, sl_name, OBJPROP_COLOR, clrRed);
            ObjectSetInteger(0, sl_name, OBJPROP_FONTSIZE, 8);
            
            ObjectCreate(0, tp1_name, OBJ_TEXT, 0, bar_time, tp1_price);
            ObjectSetString(0, tp1_name, OBJPROP_TEXT, "TP1: " + DoubleToString(tp1_price, _Digits));
            ObjectSetInteger(0, tp1_name, OBJPROP_COLOR, clrLime);
            ObjectSetInteger(0, tp1_name, OBJPROP_FONTSIZE, 8);
        }
        else
        {
            double sl_price = high_price + atr_risk;
            double tp1_price = entry_price - (sl_price - entry_price) * 1.0;
            
            // Create text objects for levels
            string entry_name = "Entry_" + TimeToString(bar_time);
            string sl_name = "SL_" + TimeToString(bar_time);
            string tp1_name = "TP1_" + TimeToString(bar_time);
            
            ObjectCreate(0, entry_name, OBJ_TEXT, 0, bar_time, entry_price);
            ObjectSetString(0, entry_name, OBJPROP_TEXT, "ENTRY: " + DoubleToString(entry_price, _Digits));
            ObjectSetInteger(0, entry_name, OBJPROP_COLOR, clrCyan);
            ObjectSetInteger(0, entry_name, OBJPROP_FONTSIZE, 8);
            
            ObjectCreate(0, sl_name, OBJ_TEXT, 0, bar_time, sl_price);
            ObjectSetString(0, sl_name, OBJPROP_TEXT, "SL: " + DoubleToString(sl_price, _Digits));
            ObjectSetInteger(0, sl_name, OBJPROP_COLOR, clrRed);
            ObjectSetInteger(0, sl_name, OBJPROP_FONTSIZE, 8);
            
            ObjectCreate(0, tp1_name, OBJ_TEXT, 0, bar_time, tp1_price);
            ObjectSetString(0, tp1_name, OBJPROP_TEXT, "TP1: " + DoubleToString(tp1_price, _Digits));
            ObjectSetInteger(0, tp1_name, OBJPROP_COLOR, clrLime);
            ObjectSetInteger(0, tp1_name, OBJPROP_FONTSIZE, 8);
        }
    }
}
//+------------------------------------------------------------------+
//|                                     Mutan_Ai_Simple_Indicator.mq5 |
//|                                     ©2025, Dev CNXs / ChatGPT     |
//+------------------------------------------------------------------+
#property copyright "©2025, Dev CNXs / ChatGPT"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 4
#property indicator_plots   4

#property indicator_label1  "SuperTrend"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrBlue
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

#property indicator_label4  "SMA"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrYellow
#property indicator_style4  STYLE_DOT

// Input parameters
input int      ATRPeriod      = 10;        // ATR Period
input double   ATRMultiplier  = 3.0;       // ATR Multiplier
input int      SMAPeriod      = 13;        // SMA Period

// Buffers
double SuperTrendBuffer[];
double BuyBuffer[];
double SellBuffer[];
double SMABuffer[];

// Handles
int atr_handle;
int sma_handle;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    // Set buffers
    SetIndexBuffer(0, SuperTrendBuffer, INDICATOR_DATA);
    SetIndexBuffer(1, BuyBuffer, INDICATOR_DATA);
    SetIndexBuffer(2, SellBuffer, INDICATOR_DATA);
    SetIndexBuffer(3, SMABuffer, INDICATOR_DATA);
    
    // Set arrow codes
    PlotIndexSetInteger(1, PLOT_ARROW, 233);
    PlotIndexSetInteger(2, PLOT_ARROW, 234);
    
    // Set empty values
    PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    
    // Create handles
    atr_handle = iATR(_Symbol, PERIOD_CURRENT, ATRPeriod);
    sma_handle = iMA(_Symbol, PERIOD_CURRENT, SMAPeriod, 0, MODE_SMA, PRICE_CLOSE);
    
    if(atr_handle == INVALID_HANDLE || sma_handle == INVALID_HANDLE)
    {
        Print("Failed to create handles");
        return(INIT_FAILED);
    }
    
    IndicatorSetString(INDICATOR_SHORTNAME, "Mutan_AI_Simple");
    return(INIT_SUCCEEDED);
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
    if(rates_total < ATRPeriod + SMAPeriod) return(0);
    
    int start = MathMax(prev_calculated - 1, ATRPeriod + SMAPeriod);
    
    // Get ATR values
    double atr[];
    if(CopyBuffer(atr_handle, 0, 0, rates_total, atr) <= 0) return(0);
    
    // Get SMA values
    if(CopyBuffer(sma_handle, 0, 0, rates_total, SMABuffer) <= 0) return(0);
    
    // Calculate SuperTrend
    for(int i = start; i < rates_total; i++)
    {
        double hl2 = (high[i] + low[i]) / 2.0;
        double upperBand = hl2 + (ATRMultiplier * atr[i]);
        double lowerBand = hl2 - (ATRMultiplier * atr[i]);
        
        if(i == start)
        {
            SuperTrendBuffer[i] = close[i] > hl2 ? lowerBand : upperBand;
        }
        else
        {
            double prevST = SuperTrendBuffer[i-1];
            
            if(close[i] > upperBand)
                SuperTrendBuffer[i] = lowerBand;
            else if(close[i] < lowerBand)
                SuperTrendBuffer[i] = upperBand;
            else
                SuperTrendBuffer[i] = prevST;
        }
        
        // Clear signals
        BuyBuffer[i] = EMPTY_VALUE;
        SellBuffer[i] = EMPTY_VALUE;
        
        // Generate signals
        if(i > start)
        {
            bool bullish = (close[i] > SuperTrendBuffer[i] && close[i-1] <= SuperTrendBuffer[i-1]);
            bool bearish = (close[i] < SuperTrendBuffer[i] && close[i-1] >= SuperTrendBuffer[i-1]);
            
            // Add SMA filter
            if(bullish && close[i] > SMABuffer[i])
                BuyBuffer[i] = low[i] - 20 * _Point;
                
            if(bearish && close[i] < SMABuffer[i])
                SellBuffer[i] = high[i] + 20 * _Point;
        }
    }
    
    return(rates_total);
}

//+------------------------------------------------------------------+
//| Deinitialization function                                        |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(atr_handle != INVALID_HANDLE) IndicatorRelease(atr_handle);
    if(sma_handle != INVALID_HANDLE) IndicatorRelease(sma_handle);
}
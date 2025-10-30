//+------------------------------------------------------------------+
//|                                          Ai_Indy_EA_Pro.mq5      |
//|                              by Dev.CNXs V.2 - PROFESSIONAL     |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Ai_Indy Pro"
#property link      ""
#property version   "2.00"
#property description "EA with Pullback Strategy + Support/Resistance + FVG Concept"

//--- Include files
#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

//--- Objects
CTrade         trade;
CPositionInfo  m_position;

//--- Input parameters
input group "=== Signal Settings ==="
input double              InpSensitivity = 2.4;                     // Supertrend Sensitivity
input ENUM_TIMEFRAMES     InpTimeframe = PERIOD_CURRENT;            // Timeframe

input group "=== Trading Settings ==="
input double              InpLotSize = 0.01;                       // Lot Size
input int                 InpMagicNumber = 12345;                   // Magic Number

input group "=== Risk Management ==="
input double              InpSLMultiplier = 3.5;                   // SL ATR Multiplier
input double              InpRiskReward = 2.0;                     // Risk:Reward Ratio (1:2)

input group "=== Dashboard ==="
input bool                InpShowDashboard = true;                 // Show Dashboard

//--- Global variables
int g_ema150, g_ema250, g_rsi, g_atr, g_macd;
double g_ema150_buf[], g_ema250_buf[], g_rsi_buf[], g_atr_buf[], g_macd_main[], g_macd_sig[];
double g_swing_high = 0, g_swing_low = 0;

//+------------------------------------------------------------------+
int OnInit()
{
    g_ema150 = iMA(NULL, InpTimeframe, 150, 0, MODE_EMA, PRICE_CLOSE);
    g_ema250 = iMA(NULL, InpTimeframe, 250, 0, MODE_EMA, PRICE_CLOSE);
    g_rsi = iRSI(NULL, InpTimeframe, 14, PRICE_CLOSE);
    g_atr = iATR(NULL, InpTimeframe, 14);
    g_macd = iMACD(NULL, InpTimeframe, 12, 26, 9, PRICE_CLOSE);
    
    if(g_ema150==INVALID_HANDLE || g_ema250==INVALID_HANDLE || g_rsi==INVALID_HANDLE || 
       g_atr==INVALID_HANDLE || g_macd==INVALID_HANDLE) return(INIT_FAILED);
    
    ArraySetAsSeries(g_ema150_buf, true); ArraySetAsSeries(g_ema250_buf, true);
    ArraySetAsSeries(g_rsi_buf, true); ArraySetAsSeries(g_atr_buf, true);
    ArraySetAsSeries(g_macd_main, true); ArraySetAsSeries(g_macd_sig, true);
    
    trade.SetExpertMagicNumber(InpMagicNumber);
    Print("Ai_Indy EA Pro v2.0 - READY");
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    ObjectsDeleteAll(0, "AI_");
}

//+------------------------------------------------------------------+
void OnTick()
{
    static datetime last_bar = 0;
    datetime current_bar = iTime(NULL, InpTimeframe, 0);
    if(current_bar == last_bar) return;
    last_bar = current_bar;
    
    if(!UpdateData()) return;
    UpdateSwingLevels();
    CheckSignals();
    if(InpShowDashboard) UpdateDashboard();
}

//+------------------------------------------------------------------+
bool UpdateData()
{
    if(CopyBuffer(g_ema150, 0, 0, 5, g_ema150_buf) <= 0) return false;
    if(CopyBuffer(g_ema250, 0, 0, 5, g_ema250_buf) <= 0) return false;
    if(CopyBuffer(g_rsi, 0, 0, 5, g_rsi_buf) <= 0) return false;
    if(CopyBuffer(g_atr, 0, 0, 5, g_atr_buf) <= 0) return false;
    if(CopyBuffer(g_macd, 0, 0, 5, g_macd_main) <= 0) return false;
    if(CopyBuffer(g_macd, 1, 0, 5, g_macd_sig) <= 0) return false;
    return true;
}

//+------------------------------------------------------------------+
void UpdateSwingLevels()
{
    int high_bar = iHighest(NULL, InpTimeframe, MODE_HIGH, 10, 1);
    int low_bar = iLowest(NULL, InpTimeframe, MODE_LOW, 10, 1);
    if(high_bar >= 0) g_swing_high = iHigh(NULL, InpTimeframe, high_bar);
    if(low_bar >= 0) g_swing_low = iLow(NULL, InpTimeframe, low_bar);
}

//+------------------------------------------------------------------+
void CheckSignals()
{
    if(HasPosition()) return;
    
    double c0 = iClose(NULL, InpTimeframe, 0), c1 = iClose(NULL, InpTimeframe, 1), c2 = iClose(NULL, InpTimeframe, 2);
    double h0 = iHigh(NULL, InpTimeframe, 0), h1 = iHigh(NULL, InpTimeframe, 1);
    double l0 = iLow(NULL, InpTimeframe, 0), l1 = iLow(NULL, InpTimeframe, 1);
    double o0 = iOpen(NULL, InpTimeframe, 0), o1 = iOpen(NULL, InpTimeframe, 1);
    
    double st = CalcSupertrend();
    bool bull_trend = g_ema150_buf[0] > g_ema250_buf[0];
    bool bear_trend = g_ema150_buf[0] < g_ema250_buf[0];
    
    //=== BUY: Pullback to Support + Bounce ===
    if(bull_trend)
    {
        bool pullback = (l1 <= g_ema150_buf[0] * 1.002 && c1 > g_ema150_buf[0]) || 
                        (l1 <= g_swing_low * 1.003 && c1 > g_swing_low);
        bool above_st = c0 > st && c1 > st;
        bool macd_up = g_macd_main[0] > 0 && g_macd_main[0] > g_macd_main[1] && g_macd_main[1] > g_macd_main[2];
        bool rsi_ok = g_rsi_buf[0] > 40 && g_rsi_buf[0] < 70;
        bool green = c0 > o0 && c1 > o1;
        bool strong = (c0 - o0) > g_atr_buf[0] * 0.3;
        
        if(pullback && above_st && macd_up && rsi_ok && green && strong)
            OpenBuy();
    }
    
    //=== SELL: Pullback to Resistance + Rejection ===
    if(bear_trend)
    {
        bool pullback = (h1 >= g_ema150_buf[0] * 0.998 && c1 < g_ema150_buf[0]) ||
                        (h1 >= g_swing_high * 0.997 && c1 < g_swing_high);
        bool below_st = c0 < st && c1 < st;
        bool macd_down = g_macd_main[0] < 0 && g_macd_main[0] < g_macd_main[1] && g_macd_main[1] < g_macd_main[2];
        bool rsi_ok = g_rsi_buf[0] > 30 && g_rsi_buf[0] < 60;
        bool red = c0 < o0 && c1 < o1;
        bool strong = (o0 - c0) > g_atr_buf[0] * 0.3;
        
        if(pullback && below_st && macd_down && rsi_ok && red && strong)
            OpenSell();
    }
}

//+------------------------------------------------------------------+
double CalcSupertrend()
{
    double hl2 = (iHigh(NULL, InpTimeframe, 1) + iLow(NULL, InpTimeframe, 1)) / 2.0;
    double atr = g_atr_buf[1];
    double upper = hl2 + (InpSensitivity * atr);
    double lower = hl2 - (InpSensitivity * atr);
    
    static int trend = 1;
    double close_prev = iClose(NULL, InpTimeframe, 1);
    
    if(close_prev > upper) trend = 1;
    else if(close_prev < lower) trend = -1;
    
    return (trend == 1) ? lower : upper;
}

//+------------------------------------------------------------------+
bool HasPosition()
{
    for(int i = 0; i < PositionsTotal(); i++)
        if(m_position.SelectByIndex(i))
            if(m_position.Magic() == InpMagicNumber)
                return true;
    return false;
}

//+------------------------------------------------------------------+
void OpenBuy()
{
    double price = SymbolInfoDouble(NULL, SYMBOL_ASK);
    double sl = g_swing_low - (g_atr_buf[0] * 0.5);
    double min_sl = price - (g_atr_buf[0] * InpSLMultiplier);
    if(sl > min_sl) sl = min_sl;
    
    double sl_dist = price - sl;
    double tp = price + (sl_dist * InpRiskReward);
    
    if(trade.Buy(InpLotSize, NULL, price, sl, tp, "AI_Buy"))
        Print("✓ BUY @ ", price, " | SL:", sl, " | TP:", tp, " | RR 1:", InpRiskReward);
}

//+------------------------------------------------------------------+
void OpenSell()
{
    double price = SymbolInfoDouble(NULL, SYMBOL_BID);
    double sl = g_swing_high + (g_atr_buf[0] * 0.5);
    double max_sl = price + (g_atr_buf[0] * InpSLMultiplier);
    if(sl < max_sl) sl = max_sl;
    
    double sl_dist = sl - price;
    double tp = price - (sl_dist * InpRiskReward);
    
    if(trade.Sell(InpLotSize, NULL, price, sl, tp, "AI_Sell"))
        Print("✓ SELL @ ", price, " | SL:", sl, " | TP:", tp, " | RR 1:", InpRiskReward);
}

//+------------------------------------------------------------------+
void UpdateDashboard()
{
    string trend = (g_ema150_buf[0] > g_ema250_buf[0]) ? "🔵 BULL" : "🔴 BEAR";
    string text = StringFormat("[Ai_Indy PRO] %s | RSI: %.0f | ATR: %.0f", 
                              trend, g_rsi_buf[0], g_atr_buf[0]);
    
    ObjectCreate(0, "AI_DASH", OBJ_LABEL, 0, 0, 0);
    ObjectSetInteger(0, "AI_DASH", OBJPROP_XDISTANCE, 50);
    ObjectSetInteger(0, "AI_DASH", OBJPROP_YDISTANCE, 50);
    ObjectSetInteger(0, "AI_DASH", OBJPROP_COLOR, clrAqua);
    ObjectSetInteger(0, "AI_DASH", OBJPROP_FONTSIZE, 12);
    ObjectSetString(0, "AI_DASH", OBJPROP_TEXT, text);
    ObjectSetString(0, "AI_DASH", OBJPROP_FONT, "Arial Bold");
}
//+------------------------------------------------------------------+
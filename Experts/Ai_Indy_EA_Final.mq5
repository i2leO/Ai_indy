//+------------------------------------------------------------------+
//|                                             Ai_Indy_EA_Final.mq5 |
//|                                                   by Dev.CNXs V.1|
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Ai_Indy"
#property link      ""
#property version   "1.00"
#property description "Expert Advisor based on Mutanabby_AI Fresh Algo V24 - FINAL VERSION"

//--- Include files
#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>

//--- Objects
CTrade         trade;
CPositionInfo  m_position;
COrderInfo     m_order;

//--- Input parameters
input group "=== Signal Settings ==="
input bool                InpShowSignals = true;                    // Show Signals
input double              InpSensitivity = 2.4;                     // Sensitivity
input int                 InpSTuner = 10;                           // Signal Tuner (1-25)
input ENUM_TIMEFRAMES     InpTimeframe = PERIOD_CURRENT;            // Timeframe

input group "=== Trading Settings ==="
input double              InpLotSize = 0.01;                       // Lot Size
input int                 InpMagicNumber = 12345;                   // Magic Number
input int                 InpSlippage = 3;                         // Slippage (points)

input group "=== Risk Management ==="
input bool                InpUsePercSL = false;                    // Use Percentage SL
input double              InpPercTrailingSL = 1.0;                 // Trailing SL %
input bool                InpUseTP1 = true;                        // Use TP1
input double              InpMultTP1 = 1.0;                        // TP1 Multiplier
input bool                InpUseTP2 = true;                        // Use TP2
input double              InpMultTP2 = 2.0;                        // TP2 Multiplier
input bool                InpUseTP3 = true;                        // Use TP3
input double              InpMultTP3 = 3.0;                        // TP3 Multiplier
input bool                InpShowTrailingSL = false;               // Show Trailing SL

input group "=== Dashboard Settings ==="
input bool                InpShowDashboard = true;                 // Show Dashboard
input int                 InpDashboardX = 50;                      // Dashboard X Position
input int                 InpDashboardY = 50;                      // Dashboard Y Position

//--- Global variables
int                       g_ema150_handle;
int                       g_ema250_handle;
int                       g_rsi_handle;
int                       g_atr_handle;
int                       g_macd_handle;

double                    g_ema150[];
double                    g_ema250[];
double                    g_rsi[];
double                    g_atr[];
double                    g_macd_main[];
double                    g_macd_signal[];

bool                      g_buy_signal = false;
bool                      g_sell_signal = false;
bool                      g_strong_buy = false;
bool                      g_strong_sell = false;

datetime                  g_last_signal_time = 0;
double                    g_entry_price = 0;
double                    g_stop_loss = 0;
double                    g_take_profit1 = 0;
double                    g_take_profit2 = 0;
double                    g_take_profit3 = 0;

string                    g_dashboard_text = "";

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Initialize indicators  
    g_ema150_handle = iMA(NULL, InpTimeframe, 150, 0, MODE_EMA, PRICE_CLOSE);
    g_ema250_handle = iMA(NULL, InpTimeframe, 250, 0, MODE_EMA, PRICE_CLOSE);
    g_rsi_handle = iRSI(NULL, InpTimeframe, 14, PRICE_CLOSE);
    g_atr_handle = iATR(NULL, InpTimeframe, 14);
    g_macd_handle = iMACD(NULL, InpTimeframe, 12, 26, 9, PRICE_CLOSE);
    
    //--- Check handles
    if(g_ema150_handle == INVALID_HANDLE || g_ema250_handle == INVALID_HANDLE ||
       g_rsi_handle == INVALID_HANDLE || g_atr_handle == INVALID_HANDLE ||
       g_macd_handle == INVALID_HANDLE)
    {
        Print("Failed to create indicator handles");
        return(INIT_FAILED);
    }
    
    //--- Set array directions
    ArraySetAsSeries(g_ema150, true);
    ArraySetAsSeries(g_ema250, true);
    ArraySetAsSeries(g_rsi, true);
    ArraySetAsSeries(g_atr, true);
    ArraySetAsSeries(g_macd_main, true);
    ArraySetAsSeries(g_macd_signal, true);
    
    //--- Set trade parameters
    trade.SetExpertMagicNumber(InpMagicNumber);
    trade.SetDeviationInPoints(InpSlippage);
    
    Print("Ai_Indy EA Final initialized successfully");
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Clean up handles
    if(g_ema150_handle != INVALID_HANDLE) IndicatorRelease(g_ema150_handle);
    if(g_ema250_handle != INVALID_HANDLE) IndicatorRelease(g_ema250_handle);
    if(g_rsi_handle != INVALID_HANDLE) IndicatorRelease(g_rsi_handle);
    if(g_atr_handle != INVALID_HANDLE) IndicatorRelease(g_atr_handle);
    if(g_macd_handle != INVALID_HANDLE) IndicatorRelease(g_macd_handle);
    
    //--- Remove dashboard
    ObjectsDeleteAll(0, "AI_DASHBOARD");
    
    Print("Ai_Indy EA Final deinitialized");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    //--- Check if new bar
    static datetime last_time = 0;
    datetime current_time = iTime(NULL, InpTimeframe, 0);
    if(current_time == last_time) return;
    last_time = current_time;
    
    //--- Update indicators
    if(!UpdateIndicators()) return;
    
    //--- Check for signals
    CheckSignals();
    
    //--- Manage open positions
    ManagePositions();
    
    //--- Update dashboard
    if(InpShowDashboard) UpdateDashboard();
}

//+------------------------------------------------------------------+
//| Update indicator values                                          |
//+------------------------------------------------------------------+
bool UpdateIndicators()
{
    //--- Copy indicator values
    if(CopyBuffer(g_ema150_handle, 0, 0, 3, g_ema150) <= 0) return(false);
    if(CopyBuffer(g_ema250_handle, 0, 0, 3, g_ema250) <= 0) return(false);
    if(CopyBuffer(g_rsi_handle, 0, 0, 3, g_rsi) <= 0) return(false);
    if(CopyBuffer(g_atr_handle, 0, 0, 3, g_atr) <= 0) return(false);
    if(CopyBuffer(g_macd_handle, 0, 0, 3, g_macd_main) <= 0) return(false);
    if(CopyBuffer(g_macd_handle, 1, 0, 3, g_macd_signal) <= 0) return(false);
    
    return(true);
}

//+------------------------------------------------------------------+
//| Check for trading signals                                        |
//+------------------------------------------------------------------+
void CheckSignals()
{
    //--- Reset signals
    g_buy_signal = false;
    g_sell_signal = false;
    g_strong_buy = false;
    g_strong_sell = false;
    
    //--- Get current prices
    double close_0 = iClose(NULL, InpTimeframe, 0);
    double close_1 = iClose(NULL, InpTimeframe, 1);
    double high_0 = iHigh(NULL, InpTimeframe, 0);
    double low_0 = iLow(NULL, InpTimeframe, 0);
    
    //--- Calculate Supertrend (simplified version)
    double supertrend = CalculateSupertrend();
    
    //--- Main trend conditions
    bool bullish_ema = g_ema150[0] > g_ema250[0];
    bool bearish_ema = g_ema150[0] < g_ema250[0];
    
    //--- MACD conditions (bullish when above signal OR positive and rising)
    bool macd_bullish = (g_macd_main[0] > g_macd_signal[0]) || 
                        (g_macd_main[0] > 0 && g_macd_main[0] > g_macd_main[1]);
    bool macd_bearish = (g_macd_main[0] < g_macd_signal[0]) || 
                        (g_macd_main[0] < 0 && g_macd_main[0] < g_macd_main[1]);
    
    //--- RSI conditions (not oversold/overbought)
    bool rsi_ok_for_buy = g_rsi[0] < 70;   // Not overbought
    bool rsi_ok_for_sell = g_rsi[0] > 30;  // Not oversold
    
    //--- Supertrend position (price relative to supertrend)
    bool price_above_supertrend = close_0 > supertrend;
    bool price_below_supertrend = close_0 < supertrend;
    
    //--- Price relative to EMA150 (main trend filter)
    bool price_above_ema150 = close_0 > g_ema150[0];
    bool price_below_ema150 = close_0 < g_ema150[0];
    
    //--- Bullish candle pattern
    bool is_green_candle = close_0 > iOpen(NULL, InpTimeframe, 0);
    bool is_red_candle = close_0 < iOpen(NULL, InpTimeframe, 0);
    
    //--- Check for BUY signals (Simplified but effective)
    // Condition: Bullish trend + Price structure supports buy + Indicators confirm
    if(bullish_ema && price_above_supertrend && macd_bullish && rsi_ok_for_buy)
    {
        // Additional filter: Price should be above EMA150 OR just bounced from it
        bool price_structure_ok = price_above_ema150 || 
                                 (low_0 <= g_ema150[0] && close_0 > g_ema150[0]);
        
        if(price_structure_ok && is_green_candle)
        {
            g_buy_signal = true;
            g_strong_buy = (close_0 - iOpen(NULL, InpTimeframe, 0)) > g_atr[0] * 0.3;
        }
    }
    
    //--- Check for SELL signals (Simplified but effective)
    // Condition: Bearish trend + Price structure supports sell + Indicators confirm
    if(bearish_ema && price_below_supertrend && macd_bearish && rsi_ok_for_sell)
    {
        // Additional filter: Price should be below EMA150 OR just rejected from it
        bool price_structure_ok = price_below_ema150 || 
                                 (high_0 >= g_ema150[0] && close_0 < g_ema150[0]);
        
        if(price_structure_ok && is_red_candle)
        {
            g_sell_signal = true;
            g_strong_sell = (iOpen(NULL, InpTimeframe, 0) - close_0) > g_atr[0] * 0.3;
        }
    }
    
    //--- Execute trades (DISABLED - No trading)
    // Trading is disabled by user request
    if(false)  // This will never execute
    {
        if(g_buy_signal && InpShowSignals)
        {
            if(PositionsTotal() == 0 || !HasOpenPosition())
            {
                OpenBuyPosition();
            }
        }
        
        if(g_sell_signal && InpShowSignals)
        {
            if(PositionsTotal() == 0 || !HasOpenPosition())
            {
                OpenSellPosition();
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Calculate Supertrend (simplified)                               |
//+------------------------------------------------------------------+
double CalculateSupertrend()
{
    double hl2 = (iHigh(NULL, InpTimeframe, 1) + iLow(NULL, InpTimeframe, 1)) / 2.0;
    double atr_value = g_atr[1];
    double factor = InpSensitivity;
    
    double upper_band = hl2 + (factor * atr_value);
    double lower_band = hl2 - (factor * atr_value);
    
    static double prev_supertrend = 0;
    static int trend = 1;
    
    double close_prev = iClose(NULL, InpTimeframe, 1);
    
    if(close_prev > upper_band)
        trend = 1;
    else if(close_prev < lower_band)
        trend = -1;
    
    double supertrend = (trend == 1) ? lower_band : upper_band;
    prev_supertrend = supertrend;
    
    return(supertrend);
}

//+------------------------------------------------------------------+
//| Check if there's an open position                               |
//+------------------------------------------------------------------+
bool HasOpenPosition()
{
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(m_position.SelectByIndex(i))
        {
            if(m_position.Magic() == InpMagicNumber)
                return(true);
        }
    }
    return(false);
}

//+------------------------------------------------------------------+
//| Open buy position                                                |
//+------------------------------------------------------------------+
void OpenBuyPosition()
{
    double price = SymbolInfoDouble(NULL, SYMBOL_ASK);
    double sl = CalculateStopLoss(ORDER_TYPE_BUY, price);
    double tp1 = CalculateTakeProfit(ORDER_TYPE_BUY, price, sl, InpMultTP1);
    
    if(trade.Buy(InpLotSize, NULL, price, sl, tp1, "Ai_Indy Buy"))
    {
        g_entry_price = price;
        g_stop_loss = sl;
        g_take_profit1 = tp1;
        g_last_signal_time = TimeCurrent();
        
        Print("Buy position opened at ", price, " SL: ", sl, " TP: ", tp1);
    }
}

//+------------------------------------------------------------------+
//| Open sell position                                               |
//+------------------------------------------------------------------+
void OpenSellPosition()
{
    double price = SymbolInfoDouble(NULL, SYMBOL_BID);
    double sl = CalculateStopLoss(ORDER_TYPE_SELL, price);
    double tp1 = CalculateTakeProfit(ORDER_TYPE_SELL, price, sl, InpMultTP1);
    
    if(trade.Sell(InpLotSize, NULL, price, sl, tp1, "Ai_Indy Sell"))
    {
        g_entry_price = price;
        g_stop_loss = sl;
        g_take_profit1 = tp1;
        g_last_signal_time = TimeCurrent();
        
        Print("Sell position opened at ", price, " SL: ", sl, " TP: ", tp1);
    }
}

//+------------------------------------------------------------------+
//| Calculate stop loss                                              |
//+------------------------------------------------------------------+
double CalculateStopLoss(ENUM_ORDER_TYPE order_type, double entry_price)
{
    double atr_value = g_atr[0];
    double sl_distance;
    
    if(InpUsePercSL)
    {
        sl_distance = entry_price * (InpPercTrailingSL / 100.0);
    }
    else
    {
        // Use wider SL like indicator (3x ATR instead of 2.2x)
        sl_distance = atr_value * 3.0;
        
        // Also consider recent swing low/high
        if(order_type == ORDER_TYPE_BUY)
        {
            double swing_low = iLow(NULL, InpTimeframe, iLowest(NULL, InpTimeframe, MODE_LOW, 5, 1));
            double swing_sl = swing_low - (g_atr[0] * 0.5);
            if(swing_sl < entry_price && (entry_price - swing_sl) < sl_distance * 1.5)
                sl_distance = entry_price - swing_sl;
        }
        else
        {
            double swing_high = iHigh(NULL, InpTimeframe, iHighest(NULL, InpTimeframe, MODE_HIGH, 5, 1));
            double swing_sl = swing_high + (g_atr[0] * 0.5);
            if(swing_sl > entry_price && (swing_sl - entry_price) < sl_distance * 1.5)
                sl_distance = swing_sl - entry_price;
        }
    }
    
    if(order_type == ORDER_TYPE_BUY)
        return(entry_price - sl_distance);
    else
        return(entry_price + sl_distance);
}

//+------------------------------------------------------------------+
//| Calculate take profit                                            |
//+------------------------------------------------------------------+
double CalculateTakeProfit(ENUM_ORDER_TYPE order_type, double entry_price, double stop_loss, double multiplier)
{
    double sl_distance = MathAbs(entry_price - stop_loss);
    double tp_distance = sl_distance * multiplier;
    
    if(order_type == ORDER_TYPE_BUY)
        return(entry_price + tp_distance);
    else
        return(entry_price - tp_distance);
}

//+------------------------------------------------------------------+
//| Manage open positions                                            |
//+------------------------------------------------------------------+
void ManagePositions()
{
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(m_position.SelectByIndex(i))
        {
            if(m_position.Magic() == InpMagicNumber)
            {
                //--- Implement trailing stop
                if(InpShowTrailingSL)
                {
                    UpdateTrailingStop();
                }
                
                //--- Check for additional take profit levels
                CheckAdditionalTakeProfits();
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Update trailing stop                                             |
//+------------------------------------------------------------------+
void UpdateTrailingStop()
{
    // Position is already selected in ManagePositions()
    string sym = m_position.Symbol();
    
    double current_price;
    if(m_position.PositionType() == POSITION_TYPE_BUY)
        current_price = SymbolInfoDouble(sym, SYMBOL_BID);
    else
        current_price = SymbolInfoDouble(sym, SYMBOL_ASK);
    
    double new_sl = CalculateTrailingStop(m_position.PositionType(), current_price);
    
    if(ShouldUpdateStopLoss(new_sl))
    {
        trade.PositionModify(sym, new_sl, m_position.TakeProfit());
    }
}

//+------------------------------------------------------------------+
//| Calculate trailing stop level                                   |
//+------------------------------------------------------------------+
double CalculateTrailingStop(ENUM_POSITION_TYPE pos_type, double current_price)
{
    double atr_value = g_atr[0];
    double trail_distance;
    
    if(InpUsePercSL)
        trail_distance = current_price * (InpPercTrailingSL / 100.0);
    else
        trail_distance = atr_value * 2.2;
    
    if(pos_type == POSITION_TYPE_BUY)
        return(current_price - trail_distance);
    else
        return(current_price + trail_distance);
}

//+------------------------------------------------------------------+
//| Check if stop loss should be updated                            |
//+------------------------------------------------------------------+
bool ShouldUpdateStopLoss(double new_sl)
{
    double current_sl = m_position.StopLoss();
    
    if(m_position.PositionType() == POSITION_TYPE_BUY)
        return(new_sl > current_sl && new_sl < m_position.PriceOpen());
    else
        return(new_sl < current_sl && new_sl > m_position.PriceOpen());
}

//+------------------------------------------------------------------+
//| Check for additional take profit levels                         |
//+------------------------------------------------------------------+
void CheckAdditionalTakeProfits()
{
    //--- Check RSI levels for TP signals (simplified from Pine Script)
    if(m_position.PositionType() == POSITION_TYPE_BUY)
    {
        if(InpUseTP2 && g_rsi[0] > 75.0 && g_rsi[1] <= 75.0)
        {
            Print("TP2 signal detected - RSI crossed above 75");
        }
        if(InpUseTP3 && g_rsi[0] > 80.0 && g_rsi[1] <= 80.0)
        {
            Print("TP3 signal detected - RSI crossed above 80");
        }
    }
    else if(m_position.PositionType() == POSITION_TYPE_SELL)
    {
        if(InpUseTP2 && g_rsi[0] < 25.0 && g_rsi[1] >= 25.0)
        {
            Print("TP2 signal detected - RSI crossed below 25");
        }
        if(InpUseTP3 && g_rsi[0] < 20.0 && g_rsi[1] >= 20.0)
        {
            Print("TP3 signal detected - RSI crossed below 20");
        }
    }
}

//+------------------------------------------------------------------+
//| Update dashboard display                                         |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
    string trend_text = (g_ema150[0] > g_ema250[0]) ? "Bullish" : "Bearish";
    string signal_text = g_buy_signal ? "BUY" : g_sell_signal ? "SELL" : "No Signal";
    string strength_text = g_strong_buy ? "Strong Buy" : g_strong_sell ? "Strong Sell" : "Normal";
    
    g_dashboard_text = StringFormat("Trend: %s | Signal: %s | Strength: %s | RSI: %.1f", 
                                   trend_text, signal_text, strength_text, g_rsi[0]);
    
    //--- Create or update dashboard object
    ObjectCreate(0, "AI_DASHBOARD", OBJ_LABEL, 0, 0, 0);
    ObjectSetInteger(0, "AI_DASHBOARD", OBJPROP_XDISTANCE, InpDashboardX);
    ObjectSetInteger(0, "AI_DASHBOARD", OBJPROP_YDISTANCE, InpDashboardY);
    ObjectSetInteger(0, "AI_DASHBOARD", OBJPROP_COLOR, clrWhite);
    ObjectSetInteger(0, "AI_DASHBOARD", OBJPROP_FONTSIZE, 10);
    ObjectSetString(0, "AI_DASHBOARD", OBJPROP_TEXT, g_dashboard_text);
    ObjectSetString(0, "AI_DASHBOARD", OBJPROP_FONT, "Arial");
}

//+------------------------------------------------------------------+
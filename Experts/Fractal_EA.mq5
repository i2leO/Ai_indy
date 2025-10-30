//+------------------------------------------------------------------+
//|                                                   Fractal_EA.mq5 |
//|                                  Copyright 2025, Your Company Ltd |
//|                                               https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Your Company Ltd"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property strict

//--- Input parameters
input double   LotSize = 0.01;        // Base lot size
input double   Multiplier = 1.2;      // Hedge multiplier (reduced for safety)
input int      MaxHedge = 5;          // Maximum hedge levels (reduced)
input int      MagicNumber = 123456;  // Magic number
input string   TradeComment = "Fractal Hedge EA"; // Trade comment
input double   ProfitTarget = 5.0;    // Target profit in account currency
input double   MaxDrawdown = -50.0;   // Maximum allowed drawdown
input int      MinPipsForHedge = 20;  // Minimum pips movement before hedging
input bool     UseBalancedHedge = true; // Use balanced hedge strategy
input int      ZoneChangePips = 50;   // Pips for zone change detection
input bool     UseZoneCorrection = true; // Enable zone correction
input double   MaxSwapLoss = -5.0;    // Maximum swap loss before correction
input int      MaxPositionAge = 24;   // Maximum position age in hours

//--- Global variables
int            fractal_handle;
double         fractal_upper[];
double         fractal_lower[];
datetime       last_bar_time;
datetime       last_upper_fractal_time = 0;
datetime       last_lower_fractal_time = 0;
double         total_buy_lots = 0;
double         total_sell_lots = 0;
double         avg_buy_price = 0;
double         avg_sell_price = 0;
int            current_hedge_level = 0;
double         initial_balance = 0;
double         max_dd_reached = 0;
bool           emergency_mode = false;
double         last_hedge_price = 0;
double         zone_center_price = 0;
datetime       oldest_position_time = 0;
double         total_swap_loss = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Get fractal indicator handle
    fractal_handle = iFractals(_Symbol, _Period);
    if(fractal_handle == INVALID_HANDLE)
    {
        Print("Error creating Fractal indicator handle: ", GetLastError());
        return(INIT_FAILED);
    }
    
    //--- Set array as series
    ArraySetAsSeries(fractal_upper, true);
    ArraySetAsSeries(fractal_lower, true);
    
    //--- Initialize last bar time
    last_bar_time = iTime(_Symbol, _Period, 0);
    
    //--- Initialize balance tracking
    initial_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    max_dd_reached = 0;
    emergency_mode = false;
    
    Print("Fractal EA initialized successfully. Initial Balance: ", initial_balance);
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Release indicator handle
    if(fractal_handle != INVALID_HANDLE)
        IndicatorRelease(fractal_handle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    //--- Check for new bar
    datetime current_bar_time = iTime(_Symbol, _Period, 0);
    if(current_bar_time == last_bar_time)
        return;
    
    last_bar_time = current_bar_time;
    
    //--- Get fractal values
    if(!GetFractalValues())
        return;
    
    //--- Check for signals and manage trades
    CheckSignals();
    ManageTrades();
    
    //--- Check zone correction
    if(UseZoneCorrection)
        CheckZoneCorrection();
}

//+------------------------------------------------------------------+
//| Get Fractal values                                              |
//+------------------------------------------------------------------+
bool GetFractalValues()
{
    //--- Copy fractal values
    if(CopyBuffer(fractal_handle, 0, 0, 10, fractal_upper) < 0 ||
       CopyBuffer(fractal_handle, 1, 0, 10, fractal_lower) < 0)
    {
        Print("Error copying fractal values: ", GetLastError());
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Check for trading signals                                        |
//+------------------------------------------------------------------+
void CheckSignals()
{
    //--- Check for upper fractal (sell signal)
    bool upper_fractal_found = false;
    datetime upper_fractal_time = 0;
    for(int i = 1; i < 10; i++)
    {
        if(fractal_upper[i] != EMPTY_VALUE && fractal_upper[i] > 0)
        {
            upper_fractal_found = true;
            upper_fractal_time = iTime(_Symbol, _Period, i);
            break;
        }
    }
    
    //--- Check for lower fractal (buy signal)
    bool lower_fractal_found = false;
    datetime lower_fractal_time = 0;
    for(int i = 1; i < 10; i++)
    {
        if(fractal_lower[i] != EMPTY_VALUE && fractal_lower[i] > 0)
        {
            lower_fractal_found = true;
            lower_fractal_time = iTime(_Symbol, _Period, i);
            break;
        }
    }
    
    //--- Process signals with hedge strategy
    if(upper_fractal_found && upper_fractal_time != last_upper_fractal_time)
    {
        last_upper_fractal_time = upper_fractal_time;
        ProcessHedgeSignal(POSITION_TYPE_SELL);
    }
    
    if(lower_fractal_found && lower_fractal_time != last_lower_fractal_time)
    {
        last_lower_fractal_time = lower_fractal_time;
        ProcessHedgeSignal(POSITION_TYPE_BUY);
    }
}

//+------------------------------------------------------------------+
//| Process Hedge Signal                                             |
//+------------------------------------------------------------------+
void ProcessHedgeSignal(ENUM_POSITION_TYPE signal_type)
{
    // Check if emergency mode is active
    if(emergency_mode)
    {
        Print("Emergency mode active - no new positions");
        return;
    }
    
    // If no positions exist, start with initial positions
    if(CountPositions(POSITION_TYPE_BUY) == 0 && CountPositions(POSITION_TYPE_SELL) == 0)
    {
        current_hedge_level = 0;
        emergency_mode = false;
        max_dd_reached = 0;
        
        if(signal_type == POSITION_TYPE_BUY)
        {
            OpenBuyPosition();
            last_hedge_price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            zone_center_price = last_hedge_price;
        }
        else
        {
            OpenSellPosition();
            last_hedge_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            zone_center_price = last_hedge_price;
        }
        return;
    }
    
    // Check if enough price movement for hedging
    if(!IsEnoughMovementForHedge(signal_type))
        return;
    
    // Smart hedging with balanced approach
    if(UseBalancedHedge)
    {
        ProcessBalancedHedge(signal_type);
    }
    else
    {
        // Traditional hedge approach
        if(signal_type == POSITION_TYPE_BUY && CountPositions(POSITION_TYPE_SELL) > CountPositions(POSITION_TYPE_BUY))
        {
            HedgePositions(POSITION_TYPE_BUY);
        }
        else if(signal_type == POSITION_TYPE_SELL && CountPositions(POSITION_TYPE_BUY) > CountPositions(POSITION_TYPE_SELL))
        {
            HedgePositions(POSITION_TYPE_SELL);
        }
    }
}

//+------------------------------------------------------------------+
//| Hedge Positions                                                  |
//+------------------------------------------------------------------+
void HedgePositions(ENUM_POSITION_TYPE hedge_type)
{
    if(current_hedge_level >= MaxHedge)
        return;
    
    // Calculate required lot size to balance positions
    UpdatePositionData();
    
    double lot_difference = 0;
    if(hedge_type == POSITION_TYPE_BUY)
    {
        lot_difference = total_sell_lots - total_buy_lots;
        if(lot_difference > 0)
        {
            // Add buy positions to balance
            double hedge_lot = lot_difference * Multiplier;
            OpenHedgePosition(POSITION_TYPE_BUY, hedge_lot);
        }
    }
    else
    {
        lot_difference = total_buy_lots - total_sell_lots;
        if(lot_difference > 0)
        {
            // Add sell positions to balance
            double hedge_lot = lot_difference * Multiplier;
            OpenHedgePosition(POSITION_TYPE_SELL, hedge_lot);
        }
    }
}

//+------------------------------------------------------------------+
//| Manage existing trades                                           |
//+------------------------------------------------------------------+
void ManageTrades()
{
    // Update position data
    UpdatePositionData();
    
    // Check drawdown protection
    CheckDrawdownProtection();
    
    // Check if we can close all positions with profit
    double floating_profit = CalculateFloatingProfit();
    
    if(floating_profit >= ProfitTarget)
    {
        CloseAllPositions();
        ResetEAState();
        Print("All positions closed with profit: ", floating_profit);
        return;
    }
    
    // Check for emergency close on small profit if DD is high
    if(emergency_mode && floating_profit > 0)
    {
        CloseAllPositions();
        ResetEAState();
        Print("Emergency close with small profit: ", floating_profit);
        return;
    }
    
    // Check for swap management
    CheckSwapManagement();
    
    // Check position age management
    CheckPositionAge();
    
    // Smart position balancing (only if not in emergency mode)
    if(!emergency_mode && total_buy_lots > 0 && total_sell_lots > 0)
    {
        SmartBalancePositions();
    }
}

//+------------------------------------------------------------------+
//| Open Buy Position                                                |
//+------------------------------------------------------------------+
void OpenBuyPosition()
{
    double lot = LotSize;
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    //--- Set trade parameters
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = NormalizeLot(lot);
    request.type = ORDER_TYPE_BUY;
    request.price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = TradeComment + " BUY L" + IntegerToString(current_hedge_level);
    request.type_filling = ORDER_FILLING_FOK;
    
    //--- Send order
    if(!OrderSend(request, result))
    {
        Print("Error opening BUY position: ", GetLastError());
        Print("Result retcode: ", result.retcode);
    }
    else
    {
        Print("BUY position opened successfully. Ticket: ", result.order, " Level: ", current_hedge_level);
    }
}

//+------------------------------------------------------------------+
//| Open Sell Position                                               |
//+------------------------------------------------------------------+
void OpenSellPosition()
{
    double lot = LotSize;
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    //--- Set trade parameters
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = NormalizeLot(lot);
    request.type = ORDER_TYPE_SELL;
    request.price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = TradeComment + " SELL L" + IntegerToString(current_hedge_level);
    request.type_filling = ORDER_FILLING_FOK;
    
    //--- Send order
    if(!OrderSend(request, result))
    {
        Print("Error opening SELL position: ", GetLastError());
        Print("Result retcode: ", result.retcode);
    }
    else
    {
        Print("SELL position opened successfully. Ticket: ", result.order, " Level: ", current_hedge_level);
    }
}

//+------------------------------------------------------------------+
//| Open Hedge Position                                              |
//+------------------------------------------------------------------+
void OpenHedgePosition(ENUM_POSITION_TYPE position_type, double lot_size)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    //--- Set trade parameters
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = NormalizeLot(lot_size);
    request.type = (position_type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    request.price = (position_type == POSITION_TYPE_BUY) ? 
                   SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                   SymbolInfoDouble(_Symbol, SYMBOL_BID);
    request.deviation = 10;
    request.magic = MagicNumber;
    request.comment = TradeComment + " HEDGE " + 
                     ((position_type == POSITION_TYPE_BUY) ? "BUY" : "SELL") + 
                     " L" + IntegerToString(current_hedge_level);
    request.type_filling = ORDER_FILLING_FOK;
    
    //--- Send order
    if(!OrderSend(request, result))
    {
        Print("Error opening HEDGE position: ", GetLastError());
        Print("Result retcode: ", result.retcode);
    }
    else
    {
        Print("HEDGE position opened successfully. Ticket: ", result.order, 
              " Type: ", (position_type == POSITION_TYPE_BUY) ? "BUY" : "SELL",
              " Lot: ", lot_size, " Level: ", current_hedge_level);
        current_hedge_level++;
    }
}

//+------------------------------------------------------------------+
//| Close all positions                                              |
//+------------------------------------------------------------------+
void CloseAllPositions()
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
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
            request.comment = TradeComment + " CLOSE PROFIT";
            request.type_filling = ORDER_FILLING_FOK;
            
            if(!OrderSend(request, result))
            {
                Print("Error closing position ", ticket, ": ", GetLastError());
            }
            else
            {
                Print("Position ", ticket, " closed successfully (Profit Target)");
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Count positions by type                                          |
//+------------------------------------------------------------------+
int CountPositions(ENUM_POSITION_TYPE position_type)
{
    int count = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
           PositionGetInteger(POSITION_TYPE) == position_type)
        {
            count++;
        }
    }
    
    return count;
}

//+------------------------------------------------------------------+
//| Get minimum lot size                                             |
//+------------------------------------------------------------------+
double GetMinLot()
{
    return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
}

//+------------------------------------------------------------------+
//| Get maximum lot size                                             |
//+------------------------------------------------------------------+
double GetMaxLot()
{
    return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
}

//+------------------------------------------------------------------+
//| Normalize lot size                                               |
//+------------------------------------------------------------------+
double NormalizeLot(double lot)
{
    double min_lot = GetMinLot();
    double max_lot = GetMaxLot();
    double lot_step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    
    if(lot < min_lot) lot = min_lot;
    if(lot > max_lot) lot = max_lot;
    
    lot = MathRound(lot / lot_step) * lot_step;
    
    return lot;
}

//+------------------------------------------------------------------+
//| Update Position Data                                             |
//+------------------------------------------------------------------+
void UpdatePositionData()
{
    total_buy_lots = 0;
    total_sell_lots = 0;
    double buy_weighted_price = 0;
    double sell_weighted_price = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            double volume = PositionGetDouble(POSITION_VOLUME);
            double price = PositionGetDouble(POSITION_PRICE_OPEN);
            
            if(pos_type == POSITION_TYPE_BUY)
            {
                total_buy_lots += volume;
                buy_weighted_price += (price * volume);
            }
            else
            {
                total_sell_lots += volume;
                sell_weighted_price += (price * volume);
            }
        }
    }
    
    // Calculate average prices
    if(total_buy_lots > 0)
        avg_buy_price = buy_weighted_price / total_buy_lots;
    else
        avg_buy_price = 0;
        
    if(total_sell_lots > 0)
        avg_sell_price = sell_weighted_price / total_sell_lots;
    else
        avg_sell_price = 0;
}

//+------------------------------------------------------------------+
//| Calculate Floating Profit                                       |
//+------------------------------------------------------------------+
double CalculateFloatingProfit()
{
    double total_profit = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            total_profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
        }
    }
    
    return total_profit;
}

//+------------------------------------------------------------------+
//| Smart Balance Positions                                         |
//+------------------------------------------------------------------+
void SmartBalancePositions()
{
    if(current_hedge_level >= MaxHedge || emergency_mode)
        return;
        
    double lot_difference = total_buy_lots - total_sell_lots;
    double max_safe_lot = LotSize * MathPow(Multiplier, current_hedge_level);
    
    if(MathAbs(lot_difference) > LotSize * 0.5)
    {
        if(lot_difference > 0) // More buys than sells
        {
            double hedge_lot = MathMin(lot_difference * 0.8, max_safe_lot); // Reduced aggressive hedging
            if(hedge_lot >= GetMinLot())
                OpenHedgePosition(POSITION_TYPE_SELL, hedge_lot);
        }
        else // More sells than buys
        {
            double hedge_lot = MathMin(MathAbs(lot_difference) * 0.8, max_safe_lot);
            if(hedge_lot >= GetMinLot())
                OpenHedgePosition(POSITION_TYPE_BUY, hedge_lot);
        }
    }
}

//+------------------------------------------------------------------+
//| Check Drawdown Protection                                       |
//+------------------------------------------------------------------+
void CheckDrawdownProtection()
{
    double current_equity = AccountInfoDouble(ACCOUNT_EQUITY);
    double current_dd = current_equity - initial_balance;
    
    // Update maximum drawdown reached
    if(current_dd < max_dd_reached)
        max_dd_reached = current_dd;
    
    // Check if maximum allowed drawdown is reached
    if(current_dd <= MaxDrawdown && !emergency_mode)
    {
        emergency_mode = true;
        Print("WARNING: Maximum drawdown reached! DD: ", current_dd, " Emergency mode activated");
    }
    
    // Print DD status every 10 ticks for monitoring
    static int tick_counter = 0;
    tick_counter++;
    if(tick_counter >= 10)
    {
        tick_counter = 0;
        Print("Current DD: ", current_dd, " | Max DD: ", max_dd_reached, " | Emergency: ", emergency_mode);
    }
}

//+------------------------------------------------------------------+
//| Check if enough price movement for hedge                        |
//+------------------------------------------------------------------+
bool IsEnoughMovementForHedge(ENUM_POSITION_TYPE signal_type)
{
    if(last_hedge_price == 0)
        return true;
    
    double current_price = (signal_type == POSITION_TYPE_BUY) ? 
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                          SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    double price_diff_points = MathAbs(current_price - last_hedge_price) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
    
    return (price_diff_points >= MinPipsForHedge * 10); // Convert pips to points
}

//+------------------------------------------------------------------+
//| Process Balanced Hedge                                          |
//+------------------------------------------------------------------+
void ProcessBalancedHedge(ENUM_POSITION_TYPE signal_type)
{
    UpdatePositionData();
    
    // Calculate safe lot size based on current exposure
    double total_exposure = total_buy_lots + total_sell_lots;
    double max_safe_exposure = LotSize * 10; // Limit total exposure
    
    if(total_exposure >= max_safe_exposure)
    {
        Print("Maximum exposure reached. No more hedging allowed.");
        emergency_mode = true;
        return;
    }
    
    // Use smaller lot size for balanced approach
    double hedge_lot = LotSize * (1 + current_hedge_level * 0.3); // Gentler progression
    
    if(signal_type == POSITION_TYPE_BUY && total_sell_lots >= total_buy_lots)
    {
        OpenHedgePosition(POSITION_TYPE_BUY, hedge_lot);
        last_hedge_price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    }
    else if(signal_type == POSITION_TYPE_SELL && total_buy_lots >= total_sell_lots)
    {
        OpenHedgePosition(POSITION_TYPE_SELL, hedge_lot);
        last_hedge_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    }
}

//+------------------------------------------------------------------+
//| Reset EA State                                                  |
//+------------------------------------------------------------------+
void ResetEAState()
{
    current_hedge_level = 0;
    emergency_mode = false;
    max_dd_reached = 0;
    last_hedge_price = 0;
    initial_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    
    Print("EA state reset. New balance: ", initial_balance);
}

//+------------------------------------------------------------------+
//| Check Zone Correction                                           |
//+------------------------------------------------------------------+
void CheckZoneCorrection()
{
    if(CountPositions(POSITION_TYPE_BUY) == 0 && CountPositions(POSITION_TYPE_SELL) == 0)
        return;
    
    if(zone_center_price == 0)
        return;
    
    double current_price = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) + SymbolInfoDouble(_Symbol, SYMBOL_BID)) / 2;
    double zone_change_points = ZoneChangePips * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10;
    
    // Check if price moved significantly from zone center
    if(MathAbs(current_price - zone_center_price) >= zone_change_points)
    {
        Print("Zone change detected! Price moved ", MathAbs(current_price - zone_center_price) / (SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10), " pips from center");
        
        // Check if we can correct positions with minimal loss
        double floating_profit = CalculateFloatingProfit();
        
        if(floating_profit > -ProfitTarget) // Close to break even
        {
            CloseAllPositions();
            ResetEAState();
            Print("Zone correction: Positions closed due to zone change");
        }
        else
        {
            // Try to rebalance for better position
            RebalanceForZoneChange();
        }
    }
}

//+------------------------------------------------------------------+
//| Check Swap Management                                           |
//+------------------------------------------------------------------+
void CheckSwapManagement()
{
    UpdatePositionData();
    CalculateTotalSwap();
    
    if(total_swap_loss <= MaxSwapLoss)
    {
        Print("WARNING: High swap loss detected: ", total_swap_loss);
        
        // Try to close positions with minimal loss
        double floating_profit = CalculateFloatingProfit();
        
        if(floating_profit > MaxSwapLoss * 2) // If profit can cover swap loss
        {
            CloseAllPositions();
            ResetEAState();
            Print("Swap management: Positions closed due to high swap cost");
        }
        else
        {
            // Try to optimize positions to reduce swap
            OptimizeForSwap();
        }
    }
}

//+------------------------------------------------------------------+
//| Check Position Age                                              |
//+------------------------------------------------------------------+
void CheckPositionAge()
{
    FindOldestPosition();
    
    if(oldest_position_time > 0)
    {
        datetime current_time = TimeCurrent();
        int age_hours = (int)((current_time - oldest_position_time) / 3600);
        
        if(age_hours >= MaxPositionAge)
        {
            Print("WARNING: Positions are ", age_hours, " hours old");
            
            double floating_profit = CalculateFloatingProfit();
            
            // Force close if positions are too old and close to break even
            if(floating_profit > -ProfitTarget * 2)
            {
                CloseAllPositions();
                ResetEAState();
                Print("Age management: Old positions closed after ", age_hours, " hours");
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Rebalance for Zone Change                                       |
//+------------------------------------------------------------------+
void RebalanceForZoneChange()
{
    UpdatePositionData();
    
    double current_price = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) + SymbolInfoDouble(_Symbol, SYMBOL_BID)) / 2;
    
    // Close positions that are far from current price
    CloseDistantPositions(current_price);
    
    // Update zone center
    zone_center_price = current_price;
    
    Print("Zone rebalanced. New center price: ", zone_center_price);
}

//+------------------------------------------------------------------+
//| Optimize for Swap                                              |
//+------------------------------------------------------------------+
void OptimizeForSwap()
{
    // Close positions with negative swap first
    CloseNegativeSwapPositions();
    
    // Rebalance if needed
    UpdatePositionData();
    if(total_buy_lots > 0 || total_sell_lots > 0)
    {
        Print("Swap optimization: Rebalancing positions");
    }
}

//+------------------------------------------------------------------+
//| Calculate Total Swap                                            |
//+------------------------------------------------------------------+
void CalculateTotalSwap()
{
    total_swap_loss = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            total_swap_loss += PositionGetDouble(POSITION_SWAP);
        }
    }
}

//+------------------------------------------------------------------+
//| Find Oldest Position                                            |
//+------------------------------------------------------------------+
void FindOldestPosition()
{
    oldest_position_time = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            datetime pos_time = (datetime)PositionGetInteger(POSITION_TIME);
            
            if(oldest_position_time == 0 || pos_time < oldest_position_time)
                oldest_position_time = pos_time;
        }
    }
}

//+------------------------------------------------------------------+
//| Close Distant Positions                                         |
//+------------------------------------------------------------------+
void CloseDistantPositions(double reference_price)
{
    double max_distance = ZoneChangePips * SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10 * 1.5;
    
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            double pos_price = PositionGetDouble(POSITION_PRICE_OPEN);
            
            if(MathAbs(pos_price - reference_price) > max_distance)
            {
                ClosePosition(ticket);
                Print("Closed distant position: ", ticket, " Distance: ", 
                      MathAbs(pos_price - reference_price) / (SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10), " pips");
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Close Negative Swap Positions                                   |
//+------------------------------------------------------------------+
void CloseNegativeSwapPositions()
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) continue;
        
        if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            double pos_swap = PositionGetDouble(POSITION_SWAP);
            
            if(pos_swap < -1.0) // If swap loss > 1 USD
            {
                ClosePosition(ticket);
                Print("Closed negative swap position: ", ticket, " Swap: ", pos_swap);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Close Single Position                                           |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket)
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
    request.comment = TradeComment + " ZONE CLOSE";
    request.type_filling = ORDER_FILLING_FOK;
    
    if(!OrderSend(request, result))
    {
        Print("Error closing position ", ticket, ": ", GetLastError());
    }
}
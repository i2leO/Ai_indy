//+------------------------------------------------------------------+
//|                                        FiboCircle_Library.mqh    |
//|                        Helper Functions for Fibonacci Circle EA  |
//+------------------------------------------------------------------+
#property copyright "Fibonacci Circle Library"
#property link      ""
#property version   "1.00"
#property strict

//+------------------------------------------------------------------+
//| Fibonacci Circle Calculator Class                                |
//+------------------------------------------------------------------+
class CFibonacciCircle
{
private:
   double   m_high;
   double   m_low;
   double   m_center;
   double   m_range;
   string   m_symbol;
   
   // Fibo levels array
   double   m_fiboLevels[10];
   double   m_fiboPrices[10];
   
public:
   // Constructor
   CFibonacciCircle(string symbol = NULL)
   {
      m_symbol = (symbol == NULL) ? _Symbol : symbol;
      m_high = 0;
      m_low = 0;
      m_center = 0;
      m_range = 0;
      
      // Initialize standard Fibonacci levels
      m_fiboLevels[0] = 0.236;
      m_fiboLevels[1] = 0.382;
      m_fiboLevels[2] = 0.500;
      m_fiboLevels[3] = 0.618;
      m_fiboLevels[4] = 0.786;
      m_fiboLevels[5] = 1.000;
      m_fiboLevels[6] = 1.272;
      m_fiboLevels[7] = 1.618;
      m_fiboLevels[8] = 2.000;
      m_fiboLevels[9] = 2.618;
   }
   
   // Calculate Fibonacci based on lookback period
   bool Calculate(int lookbackBars, ENUM_TIMEFRAMES timeframe = PERIOD_CURRENT)
   {
      if(lookbackBars < 10)
      {
         Print("Lookback bars too small!");
         return false;
      }
      
      int availableBars = iBars(m_symbol, timeframe);
      if(availableBars < lookbackBars)
      {
         Print("Not enough bars available!");
         return false;
      }
      
      // Find highest high and lowest low
      int highestBar = iHighest(m_symbol, timeframe, MODE_HIGH, lookbackBars, 1);
      int lowestBar = iLowest(m_symbol, timeframe, MODE_LOW, lookbackBars, 1);
      
      m_high = iHigh(m_symbol, timeframe, highestBar);
      m_low = iLow(m_symbol, timeframe, lowestBar);
      m_range = m_high - m_low;
      m_center = (m_high + m_low) / 2.0;
      
      if(m_range <= 0)
      {
         Print("Invalid range!");
         return false;
      }
      
      // Calculate prices for each Fibonacci level
      for(int i = 0; i < 10; i++)
      {
         m_fiboPrices[i] = m_low + m_range * m_fiboLevels[i];
      }
      
      return true;
   }
   
   // Get price at specific Fibonacci level
   double GetPriceAtLevel(double fiboLevel)
   {
      return m_low + m_range * fiboLevel;
   }
   
   // Get entry price for BUY (below low)
   double GetBuyEntryPrice(double extensionLevel = 1.272)
   {
      return m_low - m_range * (extensionLevel - 1.0);
   }
   
   // Get entry price for SELL (above high)
   double GetSellEntryPrice(double extensionLevel = 1.272)
   {
      return m_high + m_range * (extensionLevel - 1.0);
   }
   
   // Get TP price for BUY
   double GetBuyTPPrice(double retracementLevel = 0.618)
   {
      return m_low + m_range * retracementLevel;
   }
   
   // Get TP price for SELL
   double GetSellTPPrice(double retracementLevel = 0.618)
   {
      return m_high - m_range * (1.0 - retracementLevel);
   }
   
   // Get SL price for BUY
   double GetBuySLPrice(double extensionLevel = 1.618)
   {
      return m_low - m_range * (extensionLevel - 1.0);
   }
   
   // Get SL price for SELL
   double GetSellSLPrice(double extensionLevel = 1.618)
   {
      return m_high + m_range * (extensionLevel - 1.0);
   }
   
   // Check if price is near a Fibonacci level
   bool IsPriceNearLevel(double price, double fiboLevel, int tolerancePoints)
   {
      double fiboPrice = GetPriceAtLevel(fiboLevel);
      double tolerance = tolerancePoints * SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      
      return (MathAbs(price - fiboPrice) <= tolerance);
   }
   
   // Getters
   double GetHigh() { return m_high; }
   double GetLow() { return m_low; }
   double GetRange() { return m_range; }
   double GetCenter() { return m_center; }
   
   // Get Fibo level price by index
   double GetFiboPrice(int index)
   {
      if(index >= 0 && index < 10)
         return m_fiboPrices[index];
      return 0;
   }
   
   double GetFiboLevel(int index)
   {
      if(index >= 0 && index < 10)
         return m_fiboLevels[index];
      return 0;
   }
};

//+------------------------------------------------------------------+
//| Position Manager Class                                            |
//+------------------------------------------------------------------+
class CPositionManager
{
private:
   string   m_symbol;
   int      m_magicNumber;
   
public:
   CPositionManager(string symbol, int magicNumber)
   {
      m_symbol = symbol;
      m_magicNumber = magicNumber;
   }
   
   // Count positions by type
   int CountPositions(ENUM_POSITION_TYPE posType = -1)
   {
      int count = 0;
      
      for(int i = 0; i < PositionsTotal(); i++)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;
         
         if(posType == -1 || PositionGetInteger(POSITION_TYPE) == posType)
            count++;
      }
      
      return count;
   }
   
   // Get total profit/loss
   double GetTotalProfit()
   {
      double totalProfit = 0;
      
      for(int i = 0; i < PositionsTotal(); i++)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;
         
         totalProfit += PositionGetDouble(POSITION_PROFIT);
      }
      
      return totalProfit;
   }
   
   // Check if position exists
   bool HasPosition(ENUM_POSITION_TYPE posType)
   {
      return (CountPositions(posType) > 0);
   }
   
   // Get average entry price
   double GetAverageEntryPrice(ENUM_POSITION_TYPE posType)
   {
      double totalPrice = 0;
      double totalVolume = 0;
      
      for(int i = 0; i < PositionsTotal(); i++)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;
         if(PositionGetInteger(POSITION_TYPE) != posType) continue;
         
         double price = PositionGetDouble(POSITION_PRICE_OPEN);
         double volume = PositionGetDouble(POSITION_VOLUME);
         
         totalPrice += price * volume;
         totalVolume += volume;
      }
      
      if(totalVolume > 0)
         return totalPrice / totalVolume;
      
      return 0;
   }
   
   // Close all positions
   bool CloseAll()
   {
      bool success = true;
      CTrade trade;
      
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;
         
         if(!trade.PositionClose(ticket))
            success = false;
      }
      
      return success;
   }
   
   // Close positions by type
   bool CloseByType(ENUM_POSITION_TYPE posType)
   {
      bool success = true;
      CTrade trade;
      
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;
         if(PositionGetInteger(POSITION_TYPE) != posType) continue;
         
         if(!trade.PositionClose(ticket))
            success = false;
      }
      
      return success;
   }
};

//+------------------------------------------------------------------+
//| Risk Manager Class                                                |
//+------------------------------------------------------------------+
class CRiskManager
{
public:
   // Calculate lot size based on risk percentage
   static double CalculateLotByRisk(string symbol, double riskPercent, double entryPrice, double slPrice)
   {
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = accountBalance * riskPercent / 100.0;
      
      double slDistance = MathAbs(entryPrice - slPrice);
      if(slDistance <= 0) return 0;
      
      double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      
      if(tickSize <= 0 || tickValue <= 0) return 0;
      
      double lotSize = riskAmount / (slDistance / tickSize * tickValue);
      
      return NormalizeLot(symbol, lotSize);
   }
   
   // Normalize lot size
   static double NormalizeLot(string symbol, double lot)
   {
      double minLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double maxLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
      double lotStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      
      lot = MathMax(lot, minLot);
      lot = MathMin(lot, maxLot);
      lot = MathFloor(lot / lotStep) * lotStep;
      
      return lot;
   }
   
   // Calculate position size based on account equity
   static double CalculateLotByEquity(string symbol, double lotPerEquity = 0.01)
   {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double lot = equity * lotPerEquity / 1000.0; // 0.01 lot per $1000
      
      return NormalizeLot(symbol, lot);
   }
   
   // Check if trade is allowed based on risk rules
   static bool IsTradeAllowed(double riskPercent, double maxDailyRisk)
   {
      // Check daily risk limit
      double dailyProfit = GetDailyProfit();
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double dailyRiskPercent = (dailyProfit / accountBalance) * 100.0;
      
      if(dailyRiskPercent <= -maxDailyRisk)
      {
         Print("Daily risk limit reached: ", dailyRiskPercent, "%");
         return false;
      }
      
      return true;
   }
   
   // Get today's profit/loss
   static double GetDailyProfit()
   {
      double profit = 0;
      datetime today = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
      
      HistorySelect(today, TimeCurrent());
      
      for(int i = 0; i < HistoryDealsTotal(); i++)
      {
         ulong ticket = HistoryDealGetTicket(i);
         if(ticket <= 0) continue;
         
         profit += HistoryDealGetDouble(ticket, DEAL_PROFIT);
      }
      
      return profit;
   }
};

//+------------------------------------------------------------------+
//| Technical Indicators Helper                                       |
//+------------------------------------------------------------------+
class CIndicatorHelper
{
public:
   // Get RSI value
   static double GetRSI(string symbol, ENUM_TIMEFRAMES timeframe, int period, int shift = 0)
   {
      int handle = iRSI(symbol, timeframe, period, PRICE_CLOSE);
      if(handle == INVALID_HANDLE) return -1;
      
      double rsi[];
      ArraySetAsSeries(rsi, true);
      
      if(CopyBuffer(handle, 0, shift, 1, rsi) <= 0)
      {
         IndicatorRelease(handle);
         return -1;
      }
      
      IndicatorRelease(handle);
      return rsi[0];
   }
   
   // Check if RSI is in trend
   static bool IsRSIUptrend(string symbol, ENUM_TIMEFRAMES timeframe, int period, double level = 50)
   {
      double rsi = GetRSI(symbol, timeframe, period, 0);
      return (rsi > level);
   }
   
   static bool IsRSIDowntrend(string symbol, ENUM_TIMEFRAMES timeframe, int period, double level = 50)
   {
      double rsi = GetRSI(symbol, timeframe, period, 0);
      return (rsi < level);
   }
   
   // Check RSI divergence
   static bool IsRSIBullishDivergence(string symbol, ENUM_TIMEFRAMES timeframe, int period, int lookback = 10)
   {
      double rsi[];
      double close[];
      ArraySetAsSeries(rsi, true);
      ArraySetAsSeries(close, true);
      
      int handle = iRSI(symbol, timeframe, period, PRICE_CLOSE);
      if(handle == INVALID_HANDLE) return false;
      
      if(CopyBuffer(handle, 0, 0, lookback, rsi) <= 0)
      {
         IndicatorRelease(handle);
         return false;
      }
      
      if(CopyClose(symbol, timeframe, 0, lookback, close) <= 0)
      {
         IndicatorRelease(handle);
         return false;
      }
      
      // Simple divergence check: price makes lower low, RSI makes higher low
      bool priceLowerLow = close[0] < close[lookback-1];
      bool rsiHigherLow = rsi[0] > rsi[lookback-1];
      
      IndicatorRelease(handle);
      return (priceLowerLow && rsiHigherLow);
   }
};

//+------------------------------------------------------------------+
//| Price Action Helper                                               |
//+------------------------------------------------------------------+
class CPriceAction
{
public:
   // Check for bullish engulfing pattern
   static bool IsBullishEngulfing(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 1)
   {
      double open0 = iOpen(symbol, timeframe, shift);
      double close0 = iClose(symbol, timeframe, shift);
      double open1 = iOpen(symbol, timeframe, shift + 1);
      double close1 = iClose(symbol, timeframe, shift + 1);
      
      // Previous candle bearish, current candle bullish and engulfs previous
      return (close1 < open1 && close0 > open0 && 
              close0 > open1 && open0 < close1);
   }
   
   // Check for bearish engulfing pattern
   static bool IsBearishEngulfing(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 1)
   {
      double open0 = iOpen(symbol, timeframe, shift);
      double close0 = iClose(symbol, timeframe, shift);
      double open1 = iOpen(symbol, timeframe, shift + 1);
      double close1 = iClose(symbol, timeframe, shift + 1);
      
      // Previous candle bullish, current candle bearish and engulfs previous
      return (close1 > open1 && close0 < open0 && 
              close0 < open1 && open0 > close1);
   }
   
   // Check for hammer pattern
   static bool IsHammer(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 1)
   {
      double open = iOpen(symbol, timeframe, shift);
      double high = iHigh(symbol, timeframe, shift);
      double low = iLow(symbol, timeframe, shift);
      double close = iClose(symbol, timeframe, shift);
      
      double body = MathAbs(close - open);
      double upperShadow = high - MathMax(open, close);
      double lowerShadow = MathMin(open, close) - low;
      double totalRange = high - low;
      
      if(totalRange <= 0) return false;
      
      // Hammer: small body, long lower shadow, small upper shadow
      return (body / totalRange < 0.3 && 
              lowerShadow > body * 2 && 
              upperShadow < body * 0.5);
   }
   
   // Check for shooting star pattern
   static bool IsShootingStar(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 1)
   {
      double open = iOpen(symbol, timeframe, shift);
      double high = iHigh(symbol, timeframe, shift);
      double low = iLow(symbol, timeframe, shift);
      double close = iClose(symbol, timeframe, shift);
      
      double body = MathAbs(close - open);
      double upperShadow = high - MathMax(open, close);
      double lowerShadow = MathMin(open, close) - low;
      double totalRange = high - low;
      
      if(totalRange <= 0) return false;
      
      // Shooting star: small body, long upper shadow, small lower shadow
      return (body / totalRange < 0.3 && 
              upperShadow > body * 2 && 
              lowerShadow < body * 0.5);
   }
   
   // Check if candle is bullish
   static bool IsBullishCandle(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 1)
   {
      double open = iOpen(symbol, timeframe, shift);
      double close = iClose(symbol, timeframe, shift);
      return (close > open);
   }
   
   // Check if candle is bearish
   static bool IsBearishCandle(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 1)
   {
      double open = iOpen(symbol, timeframe, shift);
      double close = iClose(symbol, timeframe, shift);
      return (close < open);
   }
};

//+------------------------------------------------------------------+
//| Time Filter Helper                                                |
//+------------------------------------------------------------------+
class CTimeFilter
{
public:
   // Check if current time is within trading hours
   static bool IsTradingTime(int startHour, int endHour)
   {
      MqlDateTime dt;
      TimeCurrent(dt);
      
      if(startHour < endHour)
         return (dt.hour >= startHour && dt.hour < endHour);
      else
         return (dt.hour >= startHour || dt.hour < endHour);
   }
   
   // Check if current day is tradeable
   static bool IsTradingDay(bool monday = true, bool tuesday = true, bool wednesday = true,
                           bool thursday = true, bool friday = true)
   {
      MqlDateTime dt;
      TimeCurrent(dt);
      
      switch(dt.day_of_week)
      {
         case 1: return monday;
         case 2: return tuesday;
         case 3: return wednesday;
         case 4: return thursday;
         case 5: return friday;
         default: return false;
      }
   }
   
   // Check if it's a new bar
   static bool IsNewBar(string symbol, ENUM_TIMEFRAMES timeframe, datetime &lastBarTime)
   {
      datetime currentBarTime = iTime(symbol, timeframe, 0);
      
      if(currentBarTime != lastBarTime)
      {
         lastBarTime = currentBarTime;
         return true;
      }
      
      return false;
   }
};

//+------------------------------------------------------------------+

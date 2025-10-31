//+------------------------------------------------------------------+
//|                                               PatternPilotEA.mq5 |
//|                                       Senior MQL5 Quant Engineer |
//|                                      Production-Grade Pattern EA |
//+------------------------------------------------------------------+
#property copyright "PatternPilot"
#property link      ""
#property version   "1.00"
#property description "Classic chart pattern scanner with strict risk management"
#property strict

//+------------------------------------------------------------------+
//| Input Parameters - Symbol & Timeframe                             |
//+------------------------------------------------------------------+
input group "=== Symbol & Timeframe ==="
input string InpSymbol = "";                      // Symbol (empty=current)
input ENUM_TIMEFRAMES TF_Exec = PERIOD_M15;      // Execution Timeframe
input ENUM_TIMEFRAMES TF_HTF  = PERIOD_H1;       // Higher Timeframe for Bias

//+------------------------------------------------------------------+
//| Input Parameters - Pivot & Detection                              |
//+------------------------------------------------------------------+
input group "=== Pivot / Detection ==="
input int pivotLeft = 3;                          // Pivot Left Window (BALANCED)
input int pivotRight = 3;                         // Pivot Right Window (เพิ่ม = ยืนยันมากขึ้น)
input int minSpanBars = 12;                       // Minimum Span Between Pivots (BALANCED)
input int lookaheadBars = 8;                      // Lookahead Bars for Breakout (BALANCED)
input double levelTolerance = 0.007;              // Level Tolerance (0.7% - STRICT)
input double shoulderTolerance = 0.018;           // Shoulder Tolerance (1.8% - STRICT)
input int triMinTouches = 3;                      // Triangle Min Touches Per Side (เข้มงวด)
input int triWindowBars = 55;                     // Triangle Window Bars
input bool useAggressiveEntry = false;            // Use Conservative Entry (close breakout)

//+------------------------------------------------------------------+
//| Input Parameters - Filters                                        |
//+------------------------------------------------------------------+
input group "=== Filters ==="
input bool useHTFBias = true;                     // Use HTF Bias Filter (เปิด - CRITICAL!)
input bool useATRFilter = true;                   // Use ATR Regime Filter (เปิด - CRITICAL!)
input int atrPeriod = 14;                         // ATR Period
input double atrMin = 150.0;                      // ATR Min (points) - MUST > 0 for Gold!
input double atrMax = 100000.0;                   // ATR Max (points)
input bool enableSessionFilter = false;           // Enable Session Filter
input int sessionStart = 700;                     // Session Start (HHMM)
input int sessionEnd   = 2200;                    // Session End (HHMM)
input bool requireOBFVG = false;                  // Require OB/FVG Proximity
input int obFvgMaxDistancePoints = 300;           // OB/FVG Max Distance (points)

//+------------------------------------------------------------------+
//| Input Parameters - Risk & Trade Management                        |
//+------------------------------------------------------------------+
input group "=== Risk / Trade ==="
input double riskPercent = 1.0;                   // Risk Percent Per Trade (MAX 2%!)
input int minSLpoints = 350;                      // Minimum SL (points) - 350-400 optimal
input double rrTarget = 2.0;                      // Risk/Reward Target (2.0-2.5 realistic)
input double partialTP1RR = 1.0;                  // Partial TP1 RR Level (lock profit early!)
input double partialTP1ClosePercent = 50.0;       // Partial TP1 Close % (50/50)
input bool enableTrailing = true;                 // Enable ATR Trailing (เปิด!)
input double atrMult = 2.0;                       // ATR Multiplier for Trailing (2.0-3.0 optimal)

//+------------------------------------------------------------------+
//| Input Parameters - Miscellaneous                                  |
//+------------------------------------------------------------------+
input group "=== Misc ==="
input long Magic = 770031;                        // Magic Number
input bool EnableBuy = true;                      // Enable Buy Orders
input bool EnableSell = true;                     // Enable Sell Orders
input bool Debug = true;                          // Debug Mode

//+------------------------------------------------------------------+
//| Pattern Signal Structure                                           |
//+------------------------------------------------------------------+
struct PatternSignal
{
   int leftIdx;                // Left shoulder/first pivot index
   int headIdx;                // Head/middle pivot index
   int rightIdx;               // Right shoulder/second pivot index
   int breakIdx;               // Breakout candle index
   double level1;              // First level (left shoulder/first peak)
   double level2;              // Second level (head/second peak)
   double neckline;            // Neckline or breakout level
   string type;                // Pattern type name
   string direction;           // "BUY" or "SELL"
   double confidence;          // Confidence 0.0-1.0
   
   PatternSignal() : leftIdx(0), headIdx(0), rightIdx(0), breakIdx(0),
                     level1(0.0), level2(0.0), neckline(0.0),
                     type(""), direction(""), confidence(0.0) {}
};

//+------------------------------------------------------------------+
//| Pivot Point Structure                                             |
//+------------------------------------------------------------------+
struct PivotPoint
{
   int index;
   double price;
   bool isHigh;
   
   PivotPoint() : index(0), price(0.0), isHigh(false) {}
   PivotPoint(int idx, double prc, bool high) : index(idx), price(prc), isHigh(high) {}
};

//+------------------------------------------------------------------+
//| Global Variables                                                   |
//+------------------------------------------------------------------+
string g_symbol;
int g_lastPatternBreakIndex = -1;
datetime g_lastBarTime = 0;
datetime g_lastTradeTime = 0;               // Track last trade time
int g_tradeCooldownBars = 8;                // Minimum bars between trades (BALANCED = 2 ชม.)
bool g_partialTaken = false;
bool g_beMoveDone = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   // Set symbol
   g_symbol = (InpSymbol == "" || InpSymbol == "0") ? _Symbol : InpSymbol;
   
   // Validate inputs
   if(pivotLeft < 1 || pivotRight < 1)
   {
      Print("ERROR: Pivot windows must be >= 1");
      return INIT_PARAMETERS_INCORRECT;
   }
   
   if(riskPercent <= 0.0 || riskPercent > 10.0)
   {
      Print("ERROR: Risk percent must be between 0 and 10");
      return INIT_PARAMETERS_INCORRECT;
   }
   
   if(rrTarget <= 0.0)
   {
      Print("ERROR: RR Target must be positive");
      return INIT_PARAMETERS_INCORRECT;
   }
   
   if(Debug)
   {
      Print("=== PatternPilotEA Initialized ===");
      Print("Symbol: ", g_symbol);
      Print("Execution TF: ", EnumToString(TF_Exec));
      Print("HTF: ", EnumToString(TF_HTF));
      Print("Risk: ", riskPercent, "%");
   }
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up chart objects
   CleanupChartObjects();
   
   if(Debug)
      Print("PatternPilotEA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                               |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar (ALWAYS wait for new bar to prevent slowdown)
   datetime currentBarTime = iTime(g_symbol, TF_Exec, 0);
   if(currentBarTime == g_lastBarTime)
      return;
   
   g_lastBarTime = currentBarTime;
   
   // Update dashboard
   UpdateDashboard();
   
   // Manage existing positions
   ManageOpenPositions();
   
   // Check if we can open new positions
   if(CountOpenPositions() > 0)
      return;
   
   // Scan for patterns
   PatternSignal signal;
   
   if(FindHeadAndShoulders(signal))
   {
      if(Debug) Print("Head & Shoulders detected: ", signal.type);
      ProcessSignal(signal);
      return;
   }
   
   if(FindInverseHeadAndShoulders(signal))
   {
      if(Debug) Print("Inverse H&S detected: ", signal.type);
      ProcessSignal(signal);
      return;
   }
   
   if(FindDoubleTopBottom(signal, true))  // Double Top
   {
      if(Debug) Print("Double Top detected");
      ProcessSignal(signal);
      return;
   }
   
   if(FindDoubleTopBottom(signal, false)) // Double Bottom
   {
      if(Debug) Print("Double Bottom detected");
      ProcessSignal(signal);
      return;
   }
   
   string triType;
   if(FindTriangle(signal, triType))
   {
      if(Debug) Print("Triangle detected: ", triType);
      ProcessSignal(signal);
      return;
   }
}

//+------------------------------------------------------------------+
//| Process detected pattern signal                                   |
//+------------------------------------------------------------------+
void ProcessSignal(PatternSignal &sig)
{
   // Check for duplicate pattern index
   if(sig.breakIdx == g_lastPatternBreakIndex)
   {
      if(Debug) Print("Duplicate signal prevented (same breakIdx)");
      return;
   }
   
   // Check cooldown period - prevent trading too frequently
   datetime currentTime = iTime(g_symbol, TF_Exec, 0);
   int barsSinceLastTrade = 0;
   
   if(g_lastTradeTime > 0)
   {
      barsSinceLastTrade = Bars(g_symbol, TF_Exec, g_lastTradeTime, currentTime);
      
      if(barsSinceLastTrade < g_tradeCooldownBars)
      {
         if(Debug) Print("Trade cooldown active: ", barsSinceLastTrade, "/", g_tradeCooldownBars, " bars");
         return;
      }
   }
   
   // Apply filters
   if(!PassFilters(sig.direction))
   {
      if(Debug) Print("Signal rejected by filters");
      return;
   }
   
   // Place trade
   if(PlaceTrade(sig))
   {
      g_lastPatternBreakIndex = sig.breakIdx;
      g_lastTradeTime = currentTime;
      g_partialTaken = false;
      g_beMoveDone = false;
      
      // Draw pattern on chart
      DrawPattern(sig);
      
      if(Debug) Print("Trade opened successfully at ", TimeToString(currentTime));
   }
}

//+------------------------------------------------------------------+
//| Find Head & Shoulders pattern (bearish)                           |
//+------------------------------------------------------------------+
bool FindHeadAndShoulders(PatternSignal &out)
{
   if(!EnableSell) return false;
   
   // Get pivot highs
   PivotPoint pivots[];
   if(!GetPivotHighs(pivots)) return false;
   
   int size = ArraySize(pivots);
   if(size < 3) return false;
   
   // Search for H&S pattern in recent pivots (most recent first)
   for(int i = size - 3; i >= MathMax(0, size - 20); i--)
   {
      int lsIdx = pivots[i].index;
      int hIdx = pivots[i+1].index;
      int rsIdx = pivots[i+2].index;
      
      double lsPrice = pivots[i].price;
      double hPrice = pivots[i+1].price;
      double rsPrice = pivots[i+2].price;
      
      // Check span constraints
      int span1 = hIdx - lsIdx;
      int span2 = rsIdx - hIdx;
      int totalSpan = rsIdx - lsIdx;
      
      if(span1 < minSpanBars || span2 < minSpanBars) continue;
      if(totalSpan > triWindowBars * 4) continue;
      
      // Skip if pattern is too old (prevent detecting old patterns)
      int currentBarIndex = Bars(g_symbol, TF_Exec) - 1;
      if(currentBarIndex - rsIdx > lookaheadBars + 5) continue;
      
      // Head must be highest
      if(hPrice <= lsPrice || hPrice <= rsPrice) continue;
      
      // Shoulders must be similar
      double shoulderDiff = MathAbs(lsPrice - rsPrice) / lsPrice;
      if(shoulderDiff > shoulderTolerance) continue;
      
      // Find neckline from pivot lows between shoulders
      double neckline = FindNeckline(lsIdx, rsIdx, false);
      if(neckline == 0.0) continue;
      
      // Check for breakout (aggressive: use low instead of close)
      int breakIdx = -1;
      for(int j = rsIdx + 1; j <= rsIdx + lookaheadBars; j++)
      {
         if(j >= Bars(g_symbol, TF_Exec)) break;
         
         int shift = Bars(g_symbol, TF_Exec) - j - 1;
         double close = iClose(g_symbol, TF_Exec, shift);
         double low = iLow(g_symbol, TF_Exec, shift);
         
         // Aggressive: wick touch = breakout
         if(useAggressiveEntry && low < neckline)
         {
            breakIdx = j;
            break;
         }
         // Conservative: close below
         else if(!useAggressiveEntry && close < neckline)
         {
            breakIdx = j;
            break;
         }
      }
      
      if(breakIdx == -1) continue;
      
      // Calculate confidence
      double symmetry = 1.0 - shoulderDiff;
      double height = hPrice - neckline;
      double conf = MathMin(1.0, symmetry * 0.7 + (height / hPrice) * 0.3);
      
      // Fill signal
      out.leftIdx = lsIdx;
      out.headIdx = hIdx;
      out.rightIdx = rsIdx;
      out.breakIdx = breakIdx;
      out.level1 = lsPrice;
      out.level2 = hPrice;
      out.neckline = neckline;
      out.type = "Head & Shoulders";
      out.direction = "SELL";
      out.confidence = conf;
      
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Find Inverse Head & Shoulders pattern (bullish)                   |
//+------------------------------------------------------------------+
bool FindInverseHeadAndShoulders(PatternSignal &out)
{
   if(!EnableBuy) return false;
   
   // Get pivot lows
   PivotPoint pivots[];
   if(!GetPivotLows(pivots)) return false;
   
   int size = ArraySize(pivots);
   if(size < 3) return false;
   
   // Search for inverse H&S pattern (most recent first)
   for(int i = size - 3; i >= MathMax(0, size - 20); i--)
   {
      int lsIdx = pivots[i].index;
      int hIdx = pivots[i+1].index;
      int rsIdx = pivots[i+2].index;
      
      double lsPrice = pivots[i].price;
      double hPrice = pivots[i+1].price;
      double rsPrice = pivots[i+2].price;
      
      // Check span constraints
      int span1 = hIdx - lsIdx;
      int span2 = rsIdx - hIdx;
      int totalSpan = rsIdx - lsIdx;
      
      if(span1 < minSpanBars || span2 < minSpanBars) continue;
      if(totalSpan > triWindowBars * 4) continue;
      
      // Skip if pattern is too old (prevent detecting old patterns)
      int currentBarIndex = Bars(g_symbol, TF_Exec) - 1;
      if(currentBarIndex - rsIdx > lookaheadBars + 5) continue;
      
      // Head must be lowest
      if(hPrice >= lsPrice || hPrice >= rsPrice) continue;
      
      // Shoulders must be similar
      double shoulderDiff = MathAbs(lsPrice - rsPrice) / lsPrice;
      if(shoulderDiff > shoulderTolerance) continue;
      
      // Find neckline from pivot highs between shoulders
      double neckline = FindNeckline(lsIdx, rsIdx, true);
      if(neckline == 0.0) continue;
      
      // Check for breakout (aggressive: use high instead of close)
      int breakIdx = -1;
      for(int j = rsIdx + 1; j <= rsIdx + lookaheadBars; j++)
      {
         if(j >= Bars(g_symbol, TF_Exec)) break;
         
         int shift = Bars(g_symbol, TF_Exec) - j - 1;
         double close = iClose(g_symbol, TF_Exec, shift);
         double high = iHigh(g_symbol, TF_Exec, shift);
         
         // Aggressive: wick touch = breakout
         if(useAggressiveEntry && high > neckline)
         {
            breakIdx = j;
            break;
         }
         // Conservative: close above
         else if(!useAggressiveEntry && close > neckline)
         {
            breakIdx = j;
            break;
         }
      }
      
      if(breakIdx == -1) continue;
      
      // Calculate confidence
      double symmetry = 1.0 - shoulderDiff;
      double height = neckline - hPrice;
      double conf = MathMin(1.0, symmetry * 0.7 + (height / hPrice) * 0.3);
      
      // Fill signal
      out.leftIdx = lsIdx;
      out.headIdx = hIdx;
      out.rightIdx = rsIdx;
      out.breakIdx = breakIdx;
      out.level1 = lsPrice;
      out.level2 = hPrice;
      out.neckline = neckline;
      out.type = "Inverse H&S";
      out.direction = "BUY";
      out.confidence = conf;
      
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Find Double Top or Double Bottom                                  |
//+------------------------------------------------------------------+
bool FindDoubleTopBottom(PatternSignal &out, bool isTop)
{
   if(isTop && !EnableSell) return false;
   if(!isTop && !EnableBuy) return false;
   
   PivotPoint pivots[];
   bool found = isTop ? GetPivotHighs(pivots) : GetPivotLows(pivots);
   if(!found) return false;
   
   int size = ArraySize(pivots);
   if(size < 2) return false;
   
   // Search for double pattern (most recent first)
   for(int i = size - 2; i >= MathMax(0, size - 15); i--)
   {
      int idx1 = pivots[i].index;
      int idx2 = pivots[i+1].index;
      
      double price1 = pivots[i].price;
      double price2 = pivots[i+1].price;
      
      // Check span
      int span = idx2 - idx1;
      if(span < minSpanBars || span > triWindowBars * 2) continue;
      
      // Skip if pattern is too old
      int currentBarIndex = Bars(g_symbol, TF_Exec) - 1;
      if(currentBarIndex - idx2 > lookaheadBars + 5) continue;
      
      // Check level similarity
      double priceDiff = MathAbs(price1 - price2) / price1;
      if(priceDiff > levelTolerance) continue;
      
      // Find neckline between the two pivots
      double neckline = 0.0;
      if(isTop)
      {
         // Find lowest low between peaks
         neckline = DBL_MAX;
         for(int k = idx1; k <= idx2; k++)
         {
            double low = iLow(g_symbol, TF_Exec, Bars(g_symbol, TF_Exec) - k - 1);
            if(low < neckline) neckline = low;
         }
      }
      else
      {
         // Find highest high between troughs
         neckline = 0.0;
         for(int k = idx1; k <= idx2; k++)
         {
            double high = iHigh(g_symbol, TF_Exec, Bars(g_symbol, TF_Exec) - k - 1);
            if(high > neckline) neckline = high;
         }
      }
      
      if(neckline == 0.0 || neckline == DBL_MAX) continue;
      
      // Check for breakout (aggressive mode)
      int breakIdx = -1;
      for(int j = idx2 + 1; j <= idx2 + lookaheadBars; j++)
      {
         if(j >= Bars(g_symbol, TF_Exec)) break;
         
         int shift = Bars(g_symbol, TF_Exec) - j - 1;
         double close = iClose(g_symbol, TF_Exec, shift);
         double low = iLow(g_symbol, TF_Exec, shift);
         double high = iHigh(g_symbol, TF_Exec, shift);
         
         if(isTop)
         {
            // Aggressive: wick touch
            if(useAggressiveEntry && low < neckline)
            {
               breakIdx = j;
               break;
            }
            // Conservative: close below
            else if(!useAggressiveEntry && close < neckline)
            {
               breakIdx = j;
               break;
            }
         }
         else
         {
            // Aggressive: wick touch
            if(useAggressiveEntry && high > neckline)
            {
               breakIdx = j;
               break;
            }
            // Conservative: close above
            else if(!useAggressiveEntry && close > neckline)
            {
               breakIdx = j;
               break;
            }
         }
      }
      
      if(breakIdx == -1) continue;
      
      // Calculate confidence
      double levelSimilarity = 1.0 - priceDiff;
      double conf = MathMin(1.0, levelSimilarity * 0.8 + 0.2);
      
      // Fill signal
      out.leftIdx = idx1;
      out.headIdx = idx2;
      out.rightIdx = idx2;
      out.breakIdx = breakIdx;
      out.level1 = price1;
      out.level2 = price2;
      out.neckline = neckline;
      out.type = isTop ? "Double Top" : "Double Bottom";
      out.direction = isTop ? "SELL" : "BUY";
      out.confidence = conf;
      
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Find Triangle pattern                                             |
//+------------------------------------------------------------------+
bool FindTriangle(PatternSignal &out, string &triType)
{
   PivotPoint highs[], lows[];
   if(!GetPivotHighs(highs)) return false;
   if(!GetPivotLows(lows)) return false;
   
   int hSize = ArraySize(highs);
   int lSize = ArraySize(lows);
   
   if(hSize < triMinTouches || lSize < triMinTouches) return false;
   
   // Get recent pivots within window
   PivotPoint recentHighs[], recentLows[];
   int latestBar = 0;
   
   if(hSize > 0) latestBar = MathMax(latestBar, highs[hSize-1].index);
   if(lSize > 0) latestBar = MathMax(latestBar, lows[lSize-1].index);
   
   int windowStart = MathMax(0, latestBar - triWindowBars);
   
   // Filter pivots in window
   ArrayResize(recentHighs, 0);
   ArrayResize(recentLows, 0);
   
   for(int i = 0; i < hSize; i++)
   {
      if(highs[i].index >= windowStart && highs[i].index <= latestBar)
      {
         int newSize = ArraySize(recentHighs);
         ArrayResize(recentHighs, newSize + 1);
         recentHighs[newSize] = highs[i];
      }
   }
   
   for(int i = 0; i < lSize; i++)
   {
      if(lows[i].index >= windowStart && lows[i].index <= latestBar)
      {
         int newSize = ArraySize(recentLows);
         ArrayResize(recentLows, newSize + 1);
         recentLows[newSize] = lows[i];
      }
   }
   
   int rhSize = ArraySize(recentHighs);
   int rlSize = ArraySize(recentLows);
   
   if(rhSize < triMinTouches || rlSize < triMinTouches) return false;
   
   // Fit resistance line (highs)
   double resSlope, resIntercept;
   if(!FitLine(recentHighs, resSlope, resIntercept)) return false;
   
   // Fit support line (lows)
   double supSlope, supIntercept;
   if(!FitLine(recentLows, supSlope, supIntercept)) return false;
   
   // Check if lines are converging
   int startIdx = MathMin(recentHighs[0].index, recentLows[0].index);
   int endIdx = MathMax(recentHighs[rhSize-1].index, recentLows[rlSize-1].index);
   
   double resStart = resSlope * startIdx + resIntercept;
   double resEnd = resSlope * endIdx + resIntercept;
   double supStart = supSlope * startIdx + supIntercept;
   double supEnd = supSlope * endIdx + supIntercept;
   
   double gapStart = resStart - supStart;
   double gapEnd = resEnd - supEnd;
   
   if(gapEnd <= 0.0 || gapEnd >= gapStart) return false; // Not converging
   
   // Classify triangle type
   double slopeThreshold = 0.00001;
   string triangleType = "";
   string dir = "";
   
   if(MathAbs(resSlope) < slopeThreshold && supSlope > slopeThreshold)
   {
      triangleType = "Ascending Triangle";
      dir = "BUY";
      if(!EnableBuy) return false;
   }
   else if(resSlope < -slopeThreshold && MathAbs(supSlope) < slopeThreshold)
   {
      triangleType = "Descending Triangle";
      dir = "SELL";
      if(!EnableSell) return false;
   }
   else if(resSlope < -slopeThreshold && supSlope > slopeThreshold)
   {
      triangleType = "Symmetrical Triangle";
      // Determine bias from breakout direction
      dir = ""; // Will be determined by breakout
   }
   else
   {
      return false; // Invalid pattern
   }
   
   // Check for breakout
   int breakIdx = -1;
   string breakDir = "";
   
   for(int j = endIdx + 1; j <= endIdx + lookaheadBars; j++)
   {
      if(j >= Bars(g_symbol, TF_Exec)) break;
      
      double close = iClose(g_symbol, TF_Exec, Bars(g_symbol, TF_Exec) - j - 1);
      double resLevel = resSlope * j + resIntercept;
      double supLevel = supSlope * j + supIntercept;
      
      if(close > resLevel)
      {
         breakIdx = j;
         breakDir = "BUY";
         break;
      }
      else if(close < supLevel)
      {
         breakIdx = j;
         breakDir = "SELL";
         break;
      }
   }
   
   if(breakIdx == -1) return false;
   
   // For symmetrical triangle, use breakout direction
   if(triangleType == "Symmetrical Triangle")
   {
      dir = breakDir;
      if(dir == "BUY" && !EnableBuy) return false;
      if(dir == "SELL" && !EnableSell) return false;
   }
   
   // Fill signal
   out.leftIdx = startIdx;
   out.headIdx = endIdx;
   out.rightIdx = endIdx;
   out.breakIdx = breakIdx;
   out.level1 = resEnd;
   out.level2 = supEnd;
   out.neckline = (dir == "BUY") ? resEnd : supEnd;
   out.type = triangleType;
   out.direction = dir;
   out.confidence = MathMin(1.0, (double)MathMin(rhSize, rlSize) / (triMinTouches * 2));
   
   triType = triangleType;
   return true;
}

//+------------------------------------------------------------------+
//| Check if signal passes all active filters                         |
//+------------------------------------------------------------------+
bool PassFilters(string direction)
{
   // HTF Bias filter
   if(useHTFBias)
   {
      string htfBias = GetHTFBias();
      if(htfBias != "" && htfBias != direction)
      {
         if(Debug) Print("HTF Bias filter failed: ", htfBias, " vs ", direction);
         return false;
      }
   }
   
   // ATR filter
   if(useATRFilter)
   {
      double atr = GetATR(atrPeriod);
      double atrPoints = atr / _Point;
      
      if(atrPoints < atrMin || atrPoints > atrMax)
      {
         if(Debug) Print("ATR filter failed: ", atrPoints, " points");
         return false;
      }
   }
   
   // Session filter
   if(enableSessionFilter)
   {
      if(!IsInSession())
      {
         if(Debug) Print("Session filter failed");
         return false;
      }
   }
   
   // OB/FVG proximity filter
   if(requireOBFVG)
   {
      if(!IsNearOBFVG())
      {
         if(Debug) Print("OB/FVG filter failed");
         return false;
      }
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Place trade based on signal                                       |
//+------------------------------------------------------------------+
bool PlaceTrade(const PatternSignal &sig)
{
   // Determine direction
   ENUM_ORDER_TYPE orderType = (sig.direction == "BUY") ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   
   // Get current price
   double price = (sig.direction == "BUY") ? SymbolInfoDouble(g_symbol, SYMBOL_ASK) : 
                                              SymbolInfoDouble(g_symbol, SYMBOL_BID);
   
   // Calculate SL
   double sl = CalculateSL(sig, price);
   double slDistance = MathAbs(price - sl);
   double slPoints = slDistance / _Point;
   
   // Ensure minimum SL distance
   double minStopLevel = SymbolInfoInteger(g_symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double requiredDistance = MathMax(minSLpoints * _Point, minStopLevel * 1.5);
   
   if(slDistance < requiredDistance)
   {
      slDistance = requiredDistance;
      sl = (sig.direction == "BUY") ? price - slDistance : price + slDistance;
      slPoints = slDistance / _Point;
   }
   
   // Calculate TP with minimum distance check
   double tpDistance = slDistance * rrTarget;
   if(tpDistance < requiredDistance)
      tpDistance = requiredDistance * 1.2;
      
   double tp = (sig.direction == "BUY") ? price + tpDistance : price - tpDistance;
   
   // Calculate lot size
   double lots = CalculateLotSize(slDistance);
   if(lots <= 0.0)
   {
      if(Debug) Print("Invalid lot size calculated");
      return false;
   }
   
   // Normalize prices with proper tick alignment
   double tickSize = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
   price = NormalizeDouble(price, _Digits);
   sl = NormalizeDouble(MathRound(sl / tickSize) * tickSize, _Digits);
   tp = NormalizeDouble(MathRound(tp / tickSize) * tickSize, _Digits);
   
   // Final validation - ensure SL/TP distances meet broker requirements
   double finalSLdist = MathAbs(price - sl);
   double finalTPdist = MathAbs(tp - price);
   
   if(finalSLdist < minStopLevel || finalTPdist < minStopLevel)
   {
      if(Debug) Print("SL/TP too close to price. SL dist: ", finalSLdist/_Point, " TP dist: ", finalTPdist/_Point, " Min: ", minStopLevel/_Point);
      return false;
   }
   
   // Prepare trade request
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = g_symbol;
   request.volume = lots;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 10;
   request.magic = Magic;
   request.comment = sig.type + " " + TimeToString(TimeCurrent());
   request.type_filling = GetFillingMode();
   
   // Send order
   if(!OrderSend(request, result))
   {
      if(Debug) Print("OrderSend failed: ", result.retcode, " - ", result.comment);
      return false;
   }
   
   if(result.retcode != TRADE_RETCODE_DONE && result.retcode != TRADE_RETCODE_PLACED)
   {
      if(Debug) Print("Trade rejected: ", result.retcode, " - ", result.comment);
      return false;
   }
   
   if(Debug)
   {
      Print("=== Trade Opened ===");
      Print("Pattern: ", sig.type);
      Print("Direction: ", sig.direction);
      Print("Price: ", price);
      Print("SL: ", sl, " (", slPoints, " points)");
      Print("TP: ", tp);
      Print("Lots: ", lots);
      Print("Confidence: ", DoubleToString(sig.confidence * 100, 1), "%");
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Calculate stop loss based on pattern structure                    |
//+------------------------------------------------------------------+
double CalculateSL(const PatternSignal &sig, double entryPrice)
{
   double sl = 0.0;
   double atr = GetATR(atrPeriod);
   double buffer = MathMax(50 * _Point, atr * 0.3); // Dynamic buffer based on ATR
   
   if(sig.direction == "BUY")
   {
      // Place SL below neckline or support with sufficient distance
      sl = MathMin(sig.neckline - buffer, entryPrice - minSLpoints * _Point);
   }
   else // SELL
   {
      // Place SL above neckline or resistance with sufficient distance
      sl = MathMax(sig.neckline + buffer, entryPrice + minSLpoints * _Point);
   }
   
   return sl;
}

//+------------------------------------------------------------------+
//| Calculate position size based on risk                             |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistance)
{
   double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = accountBalance * riskPercent / 100.0;
   
   double tickValue = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
   
   if(tickValue == 0.0 || tickSize == 0.0)
   {
      if(Debug) Print("Invalid tick value or size");
      return 0.0;
   }
   
   double ticks = slDistance / tickSize;
   double lots = riskMoney / (ticks * tickValue);
   
   // Normalize lot size
   double minLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_STEP);
   
   lots = MathFloor(lots / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   
   return lots;
}

//+------------------------------------------------------------------+
//| Get pivot highs                                                    |
//+------------------------------------------------------------------+
bool GetPivotHighs(PivotPoint &pivots[])
{
   ArrayResize(pivots, 0);
   
   int bars = Bars(g_symbol, TF_Exec);
   if(bars < pivotLeft + pivotRight + 100) return false;
   
   int startBar = pivotRight;
   int endBar = bars - pivotLeft - 1;
   
   for(int i = startBar; i < endBar; i++)
   {
      int shift = bars - i - 1;
      double high = iHigh(g_symbol, TF_Exec, shift);
      
      bool isPivot = true;
      
      // Check left window
      for(int j = 1; j <= pivotLeft; j++)
      {
         if(iHigh(g_symbol, TF_Exec, shift - j) >= high)
         {
            isPivot = false;
            break;
         }
      }
      
      if(!isPivot) continue;
      
      // Check right window
      for(int j = 1; j <= pivotRight; j++)
      {
         if(iHigh(g_symbol, TF_Exec, shift + j) >= high)
         {
            isPivot = false;
            break;
         }
      }
      
      if(isPivot)
      {
         int size = ArraySize(pivots);
         ArrayResize(pivots, size + 1);
         pivots[size].index = i;
         pivots[size].price = high;
         pivots[size].isHigh = true;
      }
   }
   
   return ArraySize(pivots) > 0;
}

//+------------------------------------------------------------------+
//| Get pivot lows                                                     |
//+------------------------------------------------------------------+
bool GetPivotLows(PivotPoint &pivots[])
{
   ArrayResize(pivots, 0);
   
   int bars = Bars(g_symbol, TF_Exec);
   if(bars < pivotLeft + pivotRight + 100) return false;
   
   int startBar = pivotRight;
   int endBar = bars - pivotLeft - 1;
   
   for(int i = startBar; i < endBar; i++)
   {
      int shift = bars - i - 1;
      double low = iLow(g_symbol, TF_Exec, shift);
      
      bool isPivot = true;
      
      // Check left window
      for(int j = 1; j <= pivotLeft; j++)
      {
         if(iLow(g_symbol, TF_Exec, shift - j) <= low)
         {
            isPivot = false;
            break;
         }
      }
      
      if(!isPivot) continue;
      
      // Check right window
      for(int j = 1; j <= pivotRight; j++)
      {
         if(iLow(g_symbol, TF_Exec, shift + j) <= low)
         {
            isPivot = false;
            break;
         }
      }
      
      if(isPivot)
      {
         int size = ArraySize(pivots);
         ArrayResize(pivots, size + 1);
         pivots[size].index = i;
         pivots[size].price = low;
         pivots[size].isHigh = false;
      }
   }
   
   return ArraySize(pivots) > 0;
}

//+------------------------------------------------------------------+
//| Find neckline between two indices                                 |
//+------------------------------------------------------------------+
double FindNeckline(int startIdx, int endIdx, bool useHighs)
{
   double extremePrice = useHighs ? 0.0 : DBL_MAX;
   
   for(int i = startIdx; i <= endIdx; i++)
   {
      if(i >= Bars(g_symbol, TF_Exec)) break;
      
      int shift = Bars(g_symbol, TF_Exec) - i - 1;
      
      if(useHighs)
      {
         double high = iHigh(g_symbol, TF_Exec, shift);
         if(high > extremePrice) extremePrice = high;
      }
      else
      {
         double low = iLow(g_symbol, TF_Exec, shift);
         if(low < extremePrice) extremePrice = low;
      }
   }
   
   return (extremePrice == DBL_MAX || extremePrice == 0.0) ? 0.0 : extremePrice;
}

//+------------------------------------------------------------------+
//| Fit line using OLS (simple linear regression)                     |
//+------------------------------------------------------------------+
bool FitLine(const PivotPoint &points[], double &slope, double &intercept)
{
   int n = ArraySize(points);
   if(n < 2) return false;
   
   double sumX = 0.0, sumY = 0.0, sumXY = 0.0, sumX2 = 0.0;
   
   for(int i = 0; i < n; i++)
   {
      double x = (double)points[i].index;
      double y = points[i].price;
      
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumX2 += x * x;
   }
   
   double denominator = n * sumX2 - sumX * sumX;
   if(MathAbs(denominator) < 0.000001) return false;
   
   slope = (n * sumXY - sumX * sumY) / denominator;
   intercept = (sumY - slope * sumX) / n;
   
   return true;
}

//+------------------------------------------------------------------+
//| Get HTF bias using EMA(200)                                        |
//+------------------------------------------------------------------+
string GetHTFBias()
{
   double close = iClose(g_symbol, TF_HTF, 1);
   double ema = GetEMA(200, TF_HTF, 1);
   
   if(ema == 0.0) return "";
   
   return (close > ema) ? "BUY" : "SELL";
}

//+------------------------------------------------------------------+
//| Calculate EMA                                                      |
//+------------------------------------------------------------------+
double GetEMA(int period, ENUM_TIMEFRAMES tf, int shift)
{
   int handle = iMA(g_symbol, tf, period, 0, MODE_EMA, PRICE_CLOSE);
   if(handle == INVALID_HANDLE) return 0.0;
   
   double buffer[];
   ArraySetAsSeries(buffer, true);
   
   if(CopyBuffer(handle, 0, shift, 1, buffer) <= 0)
   {
      IndicatorRelease(handle);
      return 0.0;
   }
   
   double value = buffer[0];
   IndicatorRelease(handle);
   
   return value;
}

//+------------------------------------------------------------------+
//| Calculate ATR                                                      |
//+------------------------------------------------------------------+
double GetATR(int period)
{
   int handle = iATR(g_symbol, TF_Exec, period);
   if(handle == INVALID_HANDLE) return 0.0;
   
   double buffer[];
   ArraySetAsSeries(buffer, true);
   
   if(CopyBuffer(handle, 0, 1, 1, buffer) <= 0)
   {
      IndicatorRelease(handle);
      return 0.0;
   }
   
   double value = buffer[0];
   IndicatorRelease(handle);
   
   return value;
}

//+------------------------------------------------------------------+
//| Check if current time is within session                           |
//+------------------------------------------------------------------+
bool IsInSession()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   
   int currentTime = dt.hour * 100 + dt.min;
   
   if(sessionStart < sessionEnd)
   {
      return (currentTime >= sessionStart && currentTime <= sessionEnd);
   }
   else // Crosses midnight
   {
      return (currentTime >= sessionStart || currentTime <= sessionEnd);
   }
}

//+------------------------------------------------------------------+
//| Check proximity to OB/FVG zone (stub - TODO)                      |
//+------------------------------------------------------------------+
bool IsNearOBFVG()
{
   // TODO: Implement actual OB/FVG detection logic
   // For now, return true to allow trades
   return true;
}

//+------------------------------------------------------------------+
//| Count open positions with our magic number                        |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      
      count++;
   }
   
   return count;
}

//+------------------------------------------------------------------+
//| Manage open positions (partial TP, BE, trailing)                  |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      double currentProfit = PositionGetDouble(POSITION_PROFIT);
      
      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool isBuy = (posType == POSITION_TYPE_BUY);
      
      double currentPrice = isBuy ? SymbolInfoDouble(g_symbol, SYMBOL_BID) : 
                                     SymbolInfoDouble(g_symbol, SYMBOL_ASK);
      
      double slDistance = MathAbs(openPrice - currentSL);
      double currentDistance = isBuy ? (currentPrice - openPrice) : (openPrice - currentPrice);
      double rrCurrent = slDistance > 0 ? currentDistance / slDistance : 0.0;
      
      // Handle partial TP at partialTP1RR
      if(!g_partialTaken && rrCurrent >= partialTP1RR)
      {
         ClosePartialPosition(ticket, partialTP1ClosePercent);
         g_partialTaken = true;
         
         // Move to breakeven IMMEDIATELY after partial
         if(!g_beMoveDone)
         {
            MoveToBreakeven(ticket);
            g_beMoveDone = true;
         }
      }
      
      // ATR trailing stop - START AFTER BREAKEVEN
      if(enableTrailing && g_beMoveDone && rrCurrent >= 1.0)  // Trail หลัง BE และกำไร 1.0R
      {
         TrailStopATR(ticket);
      }
   }
}

//+------------------------------------------------------------------+
//| Close partial position                                            |
//+------------------------------------------------------------------+
void ClosePartialPosition(ulong ticket, double percent)
{
   if(!PositionSelectByTicket(ticket)) return;
   
   double volume = PositionGetDouble(POSITION_VOLUME);
   double closeVolume = NormalizeLot(volume * percent / 100.0);
   
   if(closeVolume < SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN))
      return;
   
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = g_symbol;
   request.volume = closeVolume;
   request.type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 
                   ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   request.price = (request.type == ORDER_TYPE_SELL) ? 
                    SymbolInfoDouble(g_symbol, SYMBOL_BID) : 
                    SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   request.deviation = 10;
   request.magic = Magic;
   request.comment = "Partial TP";
   request.type_filling = GetFillingMode();
   
   if(!OrderSend(request, result))
   {
      if(Debug) Print("Partial close failed: ", result.retcode);
      return;
   }
   
   if(Debug && result.retcode == TRADE_RETCODE_DONE)
      Print("Partial close executed: ", percent, "%");
}

//+------------------------------------------------------------------+
//| Move stop loss to breakeven                                       |
//+------------------------------------------------------------------+
void MoveToBreakeven(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return;
   
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentSL = PositionGetDouble(POSITION_SL);
   
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   bool isBuy = (posType == POSITION_TYPE_BUY);
   
   // Check if already at BE or better
   if(isBuy && currentSL >= openPrice) return;
   if(!isBuy && currentSL <= openPrice) return;
   
   // Move to BE + 20 points (รับประกันกำไรขั้นต่ำ)
   double buffer = 20 * _Point;
   double newSL = isBuy ? openPrice + buffer : openPrice - buffer;
   ModifyPosition(ticket, newSL, PositionGetDouble(POSITION_TP));
   
   if(Debug)
      Print("Moved to breakeven+20pts for ticket: ", ticket);
}

//+------------------------------------------------------------------+
//| Trail stop using ATR                                              |
//+------------------------------------------------------------------+
void TrailStopATR(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return;
   
   double atr = GetATR(atrPeriod);
   if(atr == 0.0) return;
   
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   bool isBuy = (posType == POSITION_TYPE_BUY);
   
   double currentPrice = isBuy ? SymbolInfoDouble(g_symbol, SYMBOL_BID) : 
                                  SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double currentSL = PositionGetDouble(POSITION_SL);
   
   double trailDistance = atr * atrMult;
   double newSL = isBuy ? (currentPrice - trailDistance) : (currentPrice + trailDistance);
   
   // Only move SL in favorable direction
   if(isBuy && newSL > currentSL)
   {
      ModifyPosition(ticket, newSL, PositionGetDouble(POSITION_TP));
   }
   else if(!isBuy && (currentSL == 0.0 || newSL < currentSL))
   {
      ModifyPosition(ticket, newSL, PositionGetDouble(POSITION_TP));
   }
}

//+------------------------------------------------------------------+
//| Modify position SL/TP                                             |
//+------------------------------------------------------------------+
void ModifyPosition(ulong ticket, double sl, double tp)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_SLTP;
   request.position = ticket;
   request.symbol = g_symbol;
   request.sl = NormalizeDouble(sl, _Digits);
   request.tp = NormalizeDouble(tp, _Digits);
   request.magic = Magic;
   request.deviation = 10;
   
   if(!OrderSend(request, result))
   {
      if(Debug) Print("Modify position failed: ", result.retcode, " - ", result.comment);
   }
}

//+------------------------------------------------------------------+
//| Normalize lot size                                                |
//+------------------------------------------------------------------+
double NormalizeLot(double lot)
{
   double minLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_STEP);
   
   lot = MathFloor(lot / lotStep) * lotStep;
   lot = MathMax(minLot, MathMin(maxLot, lot));
   
   return lot;
}

//+------------------------------------------------------------------+
//| Get filling mode for orders                                       |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingMode()
{
   uint filling = (uint)SymbolInfoInteger(g_symbol, SYMBOL_FILLING_MODE);
   
   if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return ORDER_FILLING_FOK;
   else if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return ORDER_FILLING_IOC;
   
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| Draw pattern on chart                                             |
//+------------------------------------------------------------------+
void DrawPattern(const PatternSignal &sig)
{
   string prefix = "PP_" + IntegerToString(sig.breakIdx) + "_";
   
   // Draw neckline
   int bars = Bars(g_symbol, TF_Exec);
   datetime time1 = iTime(g_symbol, TF_Exec, bars - sig.leftIdx - 1);
   datetime time2 = iTime(g_symbol, TF_Exec, bars - sig.breakIdx - 1);
   
   ObjectCreate(0, prefix + "Neckline", OBJ_TREND, 0, time1, sig.neckline, time2, sig.neckline);
   ObjectSetInteger(0, prefix + "Neckline", OBJPROP_COLOR, clrYellow);
   ObjectSetInteger(0, prefix + "Neckline", OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, prefix + "Neckline", OBJPROP_STYLE, STYLE_DASH);
   
   // Draw breakout arrow
   datetime breakTime = iTime(g_symbol, TF_Exec, bars - sig.breakIdx - 1);
   double breakPrice = iClose(g_symbol, TF_Exec, bars - sig.breakIdx - 1);
   
   string arrowName = prefix + "Arrow";
   int arrowCode = (sig.direction == "BUY") ? 233 : 234;
   color arrowColor = (sig.direction == "BUY") ? clrLime : clrRed;
   
   ObjectCreate(0, arrowName, OBJ_ARROW, 0, breakTime, breakPrice);
   ObjectSetInteger(0, arrowName, OBJPROP_ARROWCODE, arrowCode);
   ObjectSetInteger(0, arrowName, OBJPROP_COLOR, arrowColor);
   ObjectSetInteger(0, arrowName, OBJPROP_WIDTH, 3);
   
   // Draw pattern label
   string labelName = prefix + "Label";
   ObjectCreate(0, labelName, OBJ_TEXT, 0, breakTime, breakPrice);
   ObjectSetString(0, labelName, OBJPROP_TEXT, sig.type + " (" + 
                   DoubleToString(sig.confidence * 100, 0) + "%)");
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 8);
}

//+------------------------------------------------------------------+
//| Clean up chart objects                                            |
//+------------------------------------------------------------------+
void CleanupChartObjects()
{
   int total = ObjectsTotal(0, 0, -1);
   
   for(int i = total - 1; i >= 0; i--)
   {
      string name = ObjectName(0, i, 0, -1);
      if(StringFind(name, "PP_") == 0)
         ObjectDelete(0, name);
   }
}

//+------------------------------------------------------------------+
//| Update dashboard comment                                          |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   double spread = SymbolInfoInteger(g_symbol, SYMBOL_SPREAD) * _Point;
   double atr = GetATR(atrPeriod);
   string htfBias = useHTFBias ? GetHTFBias() : "OFF";
   int positions = CountOpenPositions();
   
   string dashboard = "\n=== PatternPilotEA Dashboard ===\n";
   dashboard += "Symbol: " + g_symbol + "\n";
   dashboard += "Spread: " + DoubleToString(spread / _Point, 0) + " pts\n";
   dashboard += "ATR: " + DoubleToString(atr / _Point, 0) + " pts\n";
   dashboard += "HTF Bias: " + htfBias + "\n";
   dashboard += "Open Positions: " + IntegerToString(positions) + "\n";
   dashboard += "Risk: " + DoubleToString(riskPercent, 1) + "%\n";
   dashboard += "RR Target: " + DoubleToString(rrTarget, 1) + "\n";
   
   if(positions > 0)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
         
         double profit = PositionGetDouble(POSITION_PROFIT);
         string comment = PositionGetString(POSITION_COMMENT);
         
         dashboard += "\nTicket: " + IntegerToString(ticket) + "\n";
         dashboard += "Pattern: " + comment + "\n";
         dashboard += "P/L: " + DoubleToString(profit, 2) + " " + 
                      AccountInfoString(ACCOUNT_CURRENCY) + "\n";
      }
   }
   
   Comment(dashboard);
}

//+------------------------------------------------------------------+

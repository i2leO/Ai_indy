# Ai_Indy EA - MQL5 Expert Advisor

This project converts the Pine Script "Mutanabby_AI | Fresh Algo V24" indicator into a comprehensive MQL5 Expert Advisor for MetaTrader 5.

## 📁 Project Structure

```
Ai_Indy/
├── .github/
│   └── copilot-instructions.md    # Development guidelines
├── Experts/
│   └── Ai_Indy_EA.mq5            # Main Expert Advisor
├── Include/
│   └── Common.mqh                # Common functions and utilities
├── Indicators/
│   └── Ai_Indy_Indicator.mq5     # Custom indicator
├── Libraries/                     # Custom libraries (future use)
├── Scripts/                       # Utility scripts (future use)
└── README.md                     # This file
```

## 🚀 Features

### Trading Signals
- **Supertrend-based entries**: Uses dynamic Supertrend calculations with configurable sensitivity
- **Multi-timeframe trend analysis**: EMA 150/250 trend confirmation
- **MACD momentum confirmation**: Additional momentum filter
- **Strong vs Normal signals**: Different signal strengths based on price position relative to trend

### Risk Management
- **Multiple Take Profit levels**: TP1, TP2, TP3 with configurable multipliers
- **Trailing Stop Loss**: Dynamic stop loss adjustment
- **Position sizing**: Risk-based position calculation
- **Percentage or ATR-based stops**: Flexible stop loss calculation methods

### Reversal Detection
- **Wavetrend reversal dots**: Early reversal signal detection
- **RSI-based TP signals**: Additional take profit triggers at overbought/oversold levels

### Dashboard Display
- **Real-time trend information**: Current market trend status
- **Signal strength indicators**: Buy/Sell signal strength
- **Session information**: Current trading session display
- **Volatility metrics**: Market volatility percentage

## ⚙️ Configuration Parameters

### Signal Settings
- `InpShowSignals`: Enable/disable signal generation
- `InpSensitivity`: Supertrend sensitivity (default: 2.4)
- `InpSTuner`: Signal tuner for fine-tuning (1-25, default: 10)

### Trading Settings
- `InpLotSize`: Fixed lot size for trades (default: 0.01)
- `InpMagicNumber`: Unique identifier for EA trades (default: 12345)
- `InpSlippage`: Maximum allowed slippage in points (default: 3)

### Risk Management
- `InpUsePercSL`: Use percentage-based stop loss
- `InpPercTrailingSL`: Trailing stop percentage (default: 1.0%)
- `InpMultTP1`: Take Profit 1 multiplier (default: 1.0)
- `InpMultTP2`: Take Profit 2 multiplier (default: 2.0)
- `InpMultTP3`: Take Profit 3 multiplier (default: 3.0)

### Display Settings
- `InpShowDashboard`: Enable/disable dashboard display
- `InpDashboardX/Y`: Dashboard position on chart

## 🔧 Installation

1. **Copy Files**: Place the MQL5 files in your MetaTrader 5 data folder:
   - `Ai_Indy_EA.mq5` → `MQL5/Experts/`
   - `Common.mqh` → `MQL5/Include/`
   - `Ai_Indy_Indicator.mq5` → `MQL5/Indicators/`

2. **Compile**: Open MetaEditor and compile all files
   - Press F7 or use Build menu
   - Fix any compilation errors

3. **Attach to Chart**: 
   - Open desired chart in MetaTrader 5
   - Drag `Ai_Indy_EA` from Navigator to chart
   - Configure parameters as needed
   - Enable algorithmic trading

## 📊 Original Pine Script Features Implemented

### ✅ Completed Features
- [x] Basic signal generation (Supertrend crossovers)
- [x] EMA trend filters (150/250)
- [x] MACD momentum confirmation
- [x] Multiple take profit levels
- [x] Trailing stop functionality
- [x] Dashboard display
- [x] Risk management basics

### 🚧 Partially Implemented
- [x] Reversal dots (simplified Wavetrend)
- [x] Session detection
- [x] Volatility calculation
- [x] Multi-timeframe analysis (basic)

### 📋 To Be Enhanced
- [ ] Complete Wavetrend algorithm
- [ ] Advanced signal filtering
- [ ] Volume analysis
- [ ] Complete multi-timeframe alignment
- [ ] Advanced dashboard features
- [ ] Alert system
- [ ] Divergence detection

## 🎯 Trading Logic

### Entry Conditions

**Buy Signal:**
- Price crosses above Supertrend
- MACD > 0 and rising
- EMA 150 > EMA 250 (bullish trend)

**Sell Signal:**
- Price crosses below Supertrend
- MACD < 0 and falling
- EMA 150 < EMA 250 (bearish trend)

### Exit Conditions

**Stop Loss:**
- ATR-based or percentage-based
- Trailing stop adjustment

**Take Profits:**
- TP1: 1x risk distance (default)
- TP2: 2x risk distance (default)  
- TP3: 3x risk distance (default)
- Additional RSI-based TP signals

## 🔍 Key Functions

### Main EA Functions
- `CheckSignals()`: Analyzes market for entry signals
- `ManagePositions()`: Handles open position management
- `UpdateTrailingStop()`: Adjusts trailing stops
- `CalculateSupertrend()`: Custom Supertrend implementation

### Utility Functions (Common.mqh)
- `CalculatePositionSize()`: Risk-based position sizing
- `NormalizePrice()`: Price normalization
- `GetCurrentSession()`: Trading session detection
- `CalculateVolatilityPercent()`: Market volatility analysis

## 📈 Performance Optimization

- Efficient indicator handle management
- Minimal redundant calculations
- Proper array handling with `ArraySetAsSeries()`
- Memory-conscious buffer management

## ⚠️ Important Notes

1. **Backtesting**: Test thoroughly in Strategy Tester before live trading
2. **Risk Management**: Always use appropriate position sizing
3. **Market Conditions**: EA performance may vary in different market conditions
4. **Monitoring**: Monitor EA performance and adjust parameters as needed

## 🛠️ Development

### Adding New Features
1. Modify relevant `.mq5` files
2. Update parameter inputs if needed
3. Test in Strategy Tester
4. Document changes

### Debugging
- Use `Print()` statements for debugging
- Check Expert Advisor logs in MetaTrader 5
- Use MetaEditor debugger for complex issues

## 📝 Version History

- **v1.00**: Initial conversion from Pine Script
  - Basic signal generation
  - Risk management implementation
  - Dashboard functionality

## 🤝 Contributing

To enhance this EA:
1. Fork the project
2. Create feature branch
3. Test thoroughly
4. Submit pull request with documentation

## ⚖️ License

This project is for educational and research purposes. Use at your own risk in live trading.

---

*Based on the original Pine Script "Mutanabby_AI | Fresh Algo V24" indicator*
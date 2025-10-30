# MQL5 EA Development Instructions

This workspace is set up for developing MQL5 Expert Advisors (EAs) for MetaTrader 5.

## Project Structure
- `/Experts/` - Expert Advisors (.mq5 files)
- `/Include/` - Header files (.mqh)
- `/Libraries/` - Library files
- `/Scripts/` - Utility scripts
- `/Indicators/` - Custom indicators

## Development Guidelines
- Use MQL5 syntax and conventions
- Follow MetaQuotes coding standards
- Implement proper error handling
- Use appropriate risk management
- Test thoroughly in Strategy Tester

## Current Project: Ai_Indy EA
Converting Pine Script "Mutanabby_AI | Fresh Algo V24" indicator to MQL5 EA with:
- Signal generation based on multiple technical indicators
- Multi-timeframe trend analysis
- Risk management with multiple take profits
- Trailing stop functionality
- Dashboard display

## Checklist Progress
- [x] Verify copilot-instructions.md file created
- [x] Clarify Project Requirements  
- [x] Scaffold the Project - Created MQL5 project structure with Experts, Include, Indicators folders
- [x] Customize the Project - Converted Pine Script to MQL5 EA with signal generation, risk management, and dashboard
- [x] Install Required Extensions - No additional extensions needed for MQL5 development
- [x] Compile the Project - MQL5 files ready for compilation in MetaEditor
- [x] Create and Run Task - Not applicable for MQL5 projects
- [x] Launch the Project - EA ready to attach to MetaTrader 5 charts
- [x] Ensure Documentation is Complete - README.md and project documentation completed

## Next Steps for Usage

1. **Open MetaEditor**: Launch MetaEditor from MetaTrader 5
2. **Open Files**: Load the created .mq5 files
3. **Compile**: Press F7 to compile each file
4. **Test**: Use Strategy Tester for backtesting
5. **Deploy**: Attach EA to chart in MetaTrader 5

## Files Created

### Main Expert Advisor
- `Experts/Ai_Indy_EA.mq5` - Main EA with trading logic

### Support Files  
- `Include/Common.mqh` - Common functions and utilities
- `Indicators/Ai_Indy_Indicator.mq5` - Custom indicator for visualization

### Documentation
- `README.md` - Comprehensive project documentation
# EMA50 Fibonacci Circle EA

Expert Advisor ที่ใช้ EMA50 เป็นตัวกำหนดสัญญาณเข้าออเดอร์ และใช้ Fibonacci Circle ในการกำหนดจุด Take Profit และ Trailing Stop

## 📋 คุณสมบัติหลัก

### 1. กลยุทธ์การเทรด (Trading Strategy)

#### สัญญาณ BUY
- **เงื่อนไข 1**: ราคาตัดขึ้นผ่าน EMA50
- **เงื่อนไข 2**: ราคาอยู่เหนือจุดกึ่งกลาง Fibo Circle (แนวโน้มขาขึ้น)
- **เงื่อนไข 3**: ระยะห่างจาก EMA ต้องมากกว่าค่าที่กำหนด
- **หรือ**: ราคา Bounce จาก EMA50 (Support)

#### สัญญาณ SELL
- **เงื่อนไข 1**: ราคาตัดลงผ่าน EMA50
- **เงื่อนไข 2**: ราคาอยู่ใต้จุดกึ่งกลาง Fibo Circle (แนวโน้มขาลง)
- **เงื่อนไข 3**: ระยะห่างจาก EMA ต้องมากกว่าค่าที่กำหนด
- **หรือ**: ราคา Bounce จาก EMA50 (Resistance)

### 2. การจัดการความเสี่ยง (Risk Management)

#### Stop Loss
- คำนวณจาก ATR (Average True Range)
- ปรับระดับ SL = ATR × Multiplier
- ค่าเริ่มต้น: 2.0 × ATR

#### Take Profit
- ใช้ระดับ Fibonacci Circle
- ค่าเริ่มต้น: 61.8% (0.618)
- สำหรับ BUY: มุ่งหน้าไปยังระดับ Fibo ด้านบน
- สำหรับ SELL: มุ่งหน้าไปยังระดับ Fibo ด้านล่าง

#### Trailing Stop
- ใช้ระดับ Fibonacci Circle ในการเลื่อน Stop Loss
- ค่าเริ่มต้น: 38.2% (0.382)
- อัพเดทอัตโนมัติเมื่อราคาเคลื่อนที่ตามทิศทาง
- BUY: เลื่อน SL ขึ้นตามระดับ Fibo
- SELL: เลื่อน SL ลงตามระดับ Fibo

### 3. Fibonacci Circle

#### การคำนวณ
- ใช้ Lookback Period (ค่าเริ่มต้น 100 แท่งเทียน)
- คำนวณ High และ Low ในช่วงเวลาที่กำหนด
- สร้างระดับ Fibonacci จาก Low ไป High

#### ระดับ Fibonacci ที่ใช้
- **23.6%** - Support/Resistance แรก
- **38.2%** - Trailing Stop Level
- **50.0%** - Center Line (กำหนดแนวโน้ม)
- **61.8%** - Take Profit Level
- **78.6%** - Extension Level
- **100%** - Extreme Level

### 4. การจัดการขนาด Lot

#### Fixed Lot Size (ค่าเริ่มต้น)
- ใช้ขนาด Lot คงที่: 0.01

#### Risk-Based Lot Size
- คำนวณจากเปอร์เซ็นต์ความเสี่ยง
- ค่าเริ่มต้น: 2% ของเงินในบัญชี
- ปรับขนาดอัตโนมัติตามระยะ Stop Loss

## ⚙️ พารามิเตอร์การตั้งค่า

### EMA Settings
```
InpEMAPeriod = 50          // EMA Period (ช่วงเวลา EMA)
InpEMAPrice = PRICE_CLOSE  // ราคาที่ใช้คำนวณ EMA
```

### Fibonacci Circle Settings
```
InpFiboLookback = 100      // จำนวนแท่งเทียนย้อนหลังสำหรับ Fibo Circle
InpFiboTPLevel = 0.618     // ระดับ Fibo สำหรับ Take Profit (61.8%)
InpFiboExtension = 1.272   // ระดับ Extension (127.2%)
```

### Trade Settings
```
InpLotSize = 0.01          // ขนาด Lot
InpMagicNumber = 123456    // Magic Number
InpSlippage = 30           // Slippage (points)
InpRiskPercent = 2.0       // เปอร์เซ็นต์ความเสี่ยงต่อเทรด
InpUseFixedLot = true      // ใช้ขนาด Lot คงที่
```

### Risk Management
```
InpStopLossATR = 2.0            // Stop Loss ATR Multiplier
InpATRPeriod = 14               // ATR Period
InpUseTrailingStop = true       // เปิดใช้งาน Trailing Stop
InpTrailingStopFibo = 0.382     // ระดับ Fibo สำหรับ Trailing Stop
```

### Trade Filters
```
InpMinBarsSinceEntry = 5        // จำนวนแท่งเทียนขั้นต่ำระหว่างการเข้าออเดอร์
InpMinEMADistance = 20          // ระยะห่างขั้นต่ำจาก EMA (points)
InpOnlyTradeWithTrend = true    // เทรดตามแนวโน้มเท่านั้น
```

### Dashboard Settings
```
InpShowDashboard = true    // แสดง Dashboard
InpDashboardX = 20         // ตำแหน่ง X
InpDashboardY = 30         // ตำแหน่ง Y
```

## 📊 Dashboard แสดงข้อมูล

Dashboard จะแสดงข้อมูลต่อไปนี้:
- **EMA50**: ค่า EMA ปัจจุบัน
- **Fibo High**: ระดับสูงสุดของ Fibo Circle
- **Fibo Low**: ระดับต่ำสุดของ Fibo Circle
- **Fibo Center**: จุดกึ่งกลางของ Fibo Circle
- **Positions**: จำนวนออเดอร์ที่เปิดอยู่ (BUY/SELL)
- **Profit**: กำไร/ขาดทุนรวม
- **Trades**: สถิติการเทรด (ทั้งหมด/ชนะ/แพ้)
- **Spread**: Spread ปัจจุบัน

## 🚀 วิธีการติดตั้งและใช้งาน

### 1. คัดลอกไฟล์
```
Experts/EMA50_FiboCircle_EA.mq5  → MQL5/Experts/
Include/FiboCircle_Library.mqh   → MQL5/Include/
```

### 2. Compile EA
- เปิด MetaEditor
- เปิดไฟล์ `EMA50_FiboCircle_EA.mq5`
- กด F7 เพื่อ Compile
- ตรวจสอบว่าไม่มี Error

### 3. Attach EA to Chart
- เปิด MetaTrader 5
- เปิดชาร์ตคู่เงินที่ต้องการ
- ลาก EA จาก Navigator ไปยังชาร์ต
- ตั้งค่าพารามิเตอร์ตามต้องการ
- เปิด Auto Trading

### 4. การทดสอบ (Backtesting)
- เปิด Strategy Tester (Ctrl+R)
- เลือก EA: `EMA50_FiboCircle_EA`
- เลือกคู่เงินและช่วงเวลา
- กด Start เพื่อทดสอบ

## 📈 คำแนะนำการใช้งาน

### Time Frames แนะนำ
- **H1 (1 Hour)**: เหมาะสำหรับ Swing Trading
- **H4 (4 Hours)**: สำหรับแนวโน้มระยะกลาง
- **D1 (Daily)**: สำหรับแนวโน้มระยะยาว

### Currency Pairs แนะนำ
- **Major Pairs**: EUR/USD, GBP/USD, USD/JPY
- **Cross Pairs**: EUR/GBP, EUR/JPY
- ควรเลือกคู่เงินที่มี Spread ต่ำและมี Trend ชัดเจน

### การตั้งค่าแนะนำสำหรับผู้เริ่มต้น
```
InpLotSize = 0.01
InpRiskPercent = 1.0
InpUseFixedLot = true
InpUseTrailingStop = true
InpOnlyTradeWithTrend = true
```

### การตั้งค่าแนะนำสำหรับผู้มีประสบการณ์
```
InpLotSize = 0.1
InpRiskPercent = 2.0
InpUseFixedLot = false
InpStopLossATR = 1.5
InpTrailingStopFibo = 0.5
```

## ⚠️ ข้อควรระวัง

1. **ทดสอบก่อนใช้งานจริง**: ควรทดสอบใน Demo Account ก่อน
2. **ตรวจสอบ Spread**: หลีกเลี่ยงการเทรดในช่วง Spread สูง
3. **ข่าวเศรษฐกิจ**: ปิด EA ในช่วงมีข่าวสำคัญ
4. **การจัดการเงิน**: ไม่ควรเสี่ยงเกิน 2% ต่อเทรด
5. **VPS แนะนำ**: สำหรับการเทรดต่อเนื่อง

## 🔧 Troubleshooting

### EA ไม่เปิดออเดอร์
- ตรวจสอบว่า Auto Trading เปิดอยู่
- ตรวจสอบว่ามี Margin เพียงพอ
- ตรวจสอบ MinEMADistance อาจตั้งค่าสูงเกินไป
- ตรวจสอบว่าเปิด Expert Advisors ใน Tools → Options

### Trailing Stop ไม่ทำงาน
- ตรวจสอบว่า `InpUseTrailingStop = true`
- ตรวจสอบว่าออเดอร์กำไรแล้ว
- Trailing Stop จะเริ่มทำงานเมื่อราคาเคลื่อนที่เข้าสู่ profit zone

### Dashboard ไม่แสดง
- ตรวจสอบว่า `InpShowDashboard = true`
- ลอง Refresh ชาร์ต (F5)
- ตรวจสอบพื้นหลังชาร์ตว่าเป็นสีเข้มเกินไป

## 📝 Version History

### Version 1.00 (2025-11-23)
- เวอร์ชันแรก
- ใช้ EMA50 เป็นสัญญาณหลัก
- ใช้ Fibonacci Circle สำหรับ TP และ Trailing Stop
- Dashboard แสดงข้อมูลแบบเรียลไทม์
- Risk Management ด้วย ATR
- Trailing Stop ด้วย Fibo Levels

## 📧 Support

หากมีคำถามหรือพบปัญหา:
1. ตรวจสอบ Expert Log ใน MetaTrader 5
2. ทดสอบใน Strategy Tester ก่อน
3. ตรวจสอบการตั้งค่าพารามิเตอร์

## ⚖️ Disclaimer

EA นี้สร้างขึ้นเพื่อการศึกษาและใช้งานส่วนบุคคล ผู้ใช้ควร:
- ทดสอบอย่างละเอียดก่อนใช้งานจริง
- เข้าใจความเสี่ยงของการเทรด Forex
- ใช้การจัดการเงินที่เหมาะสม
- ไม่ลงทุนเกินความสามารถที่จะรับความเสี่ยงได้

**Past performance is not indicative of future results.**

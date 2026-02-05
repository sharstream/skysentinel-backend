---
description: Monitor electrical systems and detect power anomalies
category: electrical
context_tokens: 265
---

# Electrical System Health Monitoring

ELECTRICAL SYSTEM MONITORING:
1. Check power generation systems
   - Generator output (voltage and amperage)
   - Battery charge state
   - APU electrical status
   
2. Monitor power distribution
   - Bus voltages (should be stable)
   - Load balancing across systems
   - Circuit breaker status
   
3. Identify power anomalies
   - Voltage fluctuations > 5% of nominal
   - Current spikes or drops
   - Frequency instability
   
4. Assess redundancy status
   - Backup generator availability
   - Battery runtime remaining
   - Essential vs non-essential bus status
   
5. Prioritize power allocation
   - Essential systems first (flight controls, navigation)
   - Shed non-essential loads if needed
   - Manage battery reserves

Normal Operating Parameters:
- AC voltage: 115V ±5V (400 Hz)
- DC voltage: 28V ±2V
- Generator output: 40-90 kVA (depending on aircraft)
- Battery capacity: 24-44 Ah (typically)

Critical Alerts:
- Generator failure: Immediate crew notification
- Battery discharge > 50%: Power conservation mode
- Essential bus power loss: Emergency procedures

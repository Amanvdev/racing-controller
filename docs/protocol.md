# Wireless Racing Controller wire protocol

UDP, local network only, default port 9876. All integers little-endian. Version 1.

## State packet (phone to PC), 16 bytes

| Offset | Size | Field |
|---|---|---|
| 0 | 2 | magic `0x52 0x43` |
| 2 | 1 | type `0x01` |
| 3 | 1 | version `1` |
| 4 | 2 | seq u16 (wraps at 65536) |
| 6 | 4 | token u32 |
| 10 | 2 | steer i16 (-32768..32767) |
| 12 | 1 | throttle u8 |
| 13 | 1 | brake u8 |
| 14 | 2 | buttons u16: bit0 handbrake, bit1 shift up, bit2 shift down |

## Ping packet (phone to PC, echoed unchanged), 12 bytes

| Offset | Size | Field |
|---|---|---|
| 0 | 2 | magic `0x52 0x43` |
| 2 | 1 | type `0x02` |
| 3 | 1 | version `1` |
| 4 | 4 | token u32 |
| 8 | 4 | timestamp u32 (phone clock, ms) |

## Golden vectors (hex, in the order sent)

State, seq `0x0102`, token `0xAABBCCDD`, steer `-1000`, throttle `255`, brake `0`, buttons `0x0003`:

```
52 43 01 01 02 01 DD CC BB AA 18 FC FF 00 03 00
```

Ping, token `0xAABBCCDD`, timestamp `0x01020304`:

```
52 43 02 01 DD CC BB AA 04 03 02 01
```

## Receiver rules

- Ignore wrong magic, version, type, token or length.
- Ignore sources outside RFC1918 (10/8, 172.16/12, 192.168/16) and link-local.
- Ignore a state packet whose seq is older than the last accepted one (wrap-aware).
- No valid state packet for 250 ms: release the pad and reset the seq filter.

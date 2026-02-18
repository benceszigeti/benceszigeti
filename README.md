## Signing Keys

### Personal
Fingerprint: `SHA256:Nu9ljkrG33+4pN08DFmB7VbmEb7VwvSj0tCwMK6S288`

### Genesys
Fingerprint: `SHA256:iR1t6UzGcErvNBcfec7XJH3RoPMvmS1vXnHyPZS33t0`

(Commits signed with this identity are property of Genesys Cloud Services, Inc.)

---

## Zig Bluetooth Hello World (No Pairing)

This repository now includes a Zig example that sends and receives `"hello world"` over Bluetooth **L2CAP** without pairing.

### What it does

- `server` mode:
  - Opens an L2CAP socket
  - Sets `BT_SECURITY_LOW` (no authentication/encryption requirement)
  - Waits for one client, receives a message, replies with `"hello world"`
- `client` mode:
  - Connects to a remote Bluetooth address and PSM
  - Sets `BT_SECURITY_LOW`
  - Sends `"hello world"` and prints the response

### Files

- `build.zig`
- `src/main.zig`

### Build

```bash
zig build
```

### Run

Use two terminals on Linux systems with Bluetooth adapters enabled.

#### Terminal 1 (server)

```bash
zig build run -- server 0x1001
```

#### Terminal 2 (client)

Replace `AA:BB:CC:DD:EE:FF` with the server adapter's Bluetooth MAC address:

```bash
zig build run -- client AA:BB:CC:DD:EE:FF 0x1001
```

### Notes

- This is a low-security demo for local testing.
- `BT_SECURITY_LOW` requests an unpaired plaintext link. The remote stack/device policy can still reject unsecured connections.
- PSM must be odd (for example `0x1001`).

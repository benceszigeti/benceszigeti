# Zig Bluetooth Hello World (No Pairing)

Send and receive a "Hello World" message over Bluetooth **without pairing**, using
Linux RFCOMM sockets with `BT_SECURITY_LOW` from pure Zig.

## Prerequisites

| Requirement | Notes |
|---|---|
| **Linux** | Uses `AF_BLUETOOTH` / RFCOMM kernel sockets |
| **Bluetooth adapter** | Built-in or USB dongle, powered on |
| **Kernel modules** | `bluetooth`, `rfcomm` loaded (`modprobe rfcomm`) |
| **Zig ≥ 0.13** | No external C dependencies |

Make the adapter discoverable (on the **receiver** machine):

```bash
sudo hciconfig hci0 up
sudo hciconfig hci0 piscan   # page-scan + inquiry-scan → discoverable
```

## Build

```bash
zig build
```

Produces two binaries in `zig-out/bin/`:

* **bt-receiver** — listens on RFCOMM channel 1
* **bt-sender** — connects to a remote address and sends a message

## Usage

### 1. Start the receiver

On Machine A (the listener):

```bash
./zig-out/bin/bt-receiver
```

It will bind to RFCOMM channel 1 on all local adapters and wait for a connection.

### 2. Find the receiver's Bluetooth address

On Machine B, scan for nearby devices:

```bash
hcitool scan
```

You'll see something like `AA:BB:CC:DD:EE:FF  MachineA`.

### 3. Send the message

On Machine B:

```bash
./zig-out/bin/bt-sender AA:BB:CC:DD:EE:FF
```

### Expected output

**Receiver (Machine A):**
```
  Bluetooth RFCOMM Receiver (no pairing)
  ───────────────────────────────────────
  Listening on RFCOMM channel 1 ...

  Waiting for a connection ...
  Connected! Reading data ...

  ← received 51 bytes: "Hello, World! (sent over Bluetooth without pairing)"

  Connection closed.
```

**Sender (Machine B):**
```
  Bluetooth RFCOMM Sender (no pairing)
  ────────────────────────────────────
  Target : AA:BB:CC:DD:EE:FF
  Channel: 1
  Message: "Hello, World! (sent over Bluetooth without pairing)"

  Connecting ...
  Connected! Sending message ...
  → sent 51 bytes: "Hello, World! (sent over Bluetooth without pairing)"

  Done.
```

## How it works

1. Both sides create an `AF_BLUETOOTH` / `SOCK_STREAM` / `BTPROTO_RFCOMM` socket.
2. `setsockopt(BT_SECURITY, BT_SECURITY_LOW)` tells the kernel to **skip pairing** — no
   PIN prompt, no Secure Simple Pairing. Traffic is unencrypted.
3. The receiver binds to `BDADDR_ANY` on RFCOMM channel 1 and listens.
4. The sender connects to the receiver's Bluetooth address + channel and writes the message.
5. The receiver reads the message, prints it, and exits when the sender closes the socket.

## Project structure

```
├── build.zig          Zig build script (two executables)
├── build.zig.zon      Package manifest
└── src/
    ├── bluetooth.zig  RFCOMM socket abstraction + address helpers
    ├── receiver.zig   Server: listen → accept → read → print
    └── sender.zig     Client: connect → write "Hello World"
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `errno=97` (EAFNOSUPPORT) | Load kernel modules: `sudo modprobe bluetooth rfcomm` |
| `errno=13` (EACCES) | Run as root or add your user to the `bluetooth` group |
| `errno=111` (ECONNREFUSED) | Receiver not running, wrong channel, or adapter not discoverable |
| `errno=112` (EHOSTDOWN) | Remote device not reachable — check `hcitool scan` |
